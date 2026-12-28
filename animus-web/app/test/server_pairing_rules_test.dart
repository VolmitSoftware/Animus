import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:animus_editor/services/server/local_network.dart';
import 'package:animus_editor/services/server/pairing.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_pairing.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/server_proof.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/server_hub.dart';
import 'package:test/test.dart';

import '../tool/fake_server/identity.dart';
import 'support/fake_transport.dart' hide directOnly, relayOnly;

final ApiResponse _tokenAnswer = pairAnswer(tokenId: 'tok_0001AbCd');

ApiResponse _refuse(String code) => ApiResponse(errorStatusFor(code), <String, Object?>{'error': <String, Object?>{'code': code, 'message': 'server words'}});

int errorStatusFor(String code) => switch (code) {
      'pairing-invalid' || 'pairing-used' || 'pairing-revoked' => 401,
      'origin-not-allowed' => 403,
      'pairing-expired' => 410,
      _ => 500,
    };

void main() {
  final SharedSchemas schemas = SharedSchemas.embedded;
  final PairingPayload both = fakePayload(directUrl: 'http://127.0.0.1:9797', relayUrl: 'ws://127.0.0.1:9797');

  group('pairing', () {
    test('should try the relay when the direct path refuses the pairing', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) => _tokenAnswer));
      network.pathHandlers[ConnectionPath.direct] = serverHandler(rest: (ApiRequest request) => _refuse('internal'));
      final (ServerToken paired, String? _) = await pairServer(both, network.open);
      expect(network.sentTo('/v1/pair').last.$1, ConnectionPath.relay);
      expect(paired.tokenId, 'tok_0001AbCd');
    });

    test('should try the relay when the direct hello is an error, and not call it another server', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) => _tokenAnswer));
      network.pathHandlers[ConnectionPath.direct] = (ApiRequest request) => _refuse('internal');
      await pairServer(both, network.open);
      expect(network.sentTo('/v1/pair').single.$1, ConnectionPath.relay);
      network.handler = (ApiRequest request) => _refuse('internal');
      await expectLater(
        pairServer(both, network.open),
        throwsA(isA<PairingRefused>().having((PairingRefused refused) => refused.message, 'message', serverErrorCopy['internal']!.text)),
      );
    });

    test('should report the server refusal with its next step when every path refuses', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-invalid')));
      await expectLater(
        pairServer(both, network.open),
        throwsA(isA<PairingRefused>()
            .having((PairingRefused refused) => refused.code, 'code', 'pairing-invalid')
            .having((PairingRefused refused) => refused.message, 'message', contains('Run /animus editor pair and open the new link.'))),
      );
    });

    test('should send the secret over the relay only after the server proves its key', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) => _tokenAnswer));
      network.down.add(ConnectionPath.direct);
      await pairServer(both, network.open);
      expect(network.sentTo('/v1/pair').single.$1, ConnectionPath.relay);
      final ApiRequest hello = network.sent.firstWhere(((ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/hello').$2;
      expect(hello.headers[challengeHeader], hasLength(43));
    });

    test('should not send the secret over a relay that cannot prove the pinned key', () async {
      final Map<String, FakeHandler> relays = <String, FakeHandler>{
        'no proof': serverHandler(prove: false, rest: (ApiRequest request) => _tokenAnswer),
        'another key': serverHandler(seed: otherSeed, rest: (ApiRequest request) => _tokenAnswer),
        'bad signature': tamperedProof(serverHandler(rest: (ApiRequest request) => _tokenAnswer)),
        'relay registration prefix': serverHandler(prefix: 'animus-relay/1 ', rest: (ApiRequest request) => _tokenAnswer),
      };
      for (final MapEntry<String, FakeHandler> relay in relays.entries) {
        final FakeNetwork network = FakeNetwork(relay.value);
        await expectLater(
          pairServer(fakePayload(relayUrl: 'ws://127.0.0.1:9797'), network.open),
          throwsA(isA<PairingRefused>().having((PairingRefused refused) => refused.message, 'message', transportErrorCopy['wrong-server']!.text)),
          reason: relay.key,
        );
        expect(network.sent.map(((ConnectionPath, ApiRequest) sent) => sent.$2.path), <String>['/v1/hello'], reason: relay.key);
      }
    });

    test('should not send the secret directly to an address that cannot prove the pinned key', () async {
      final Map<String, FakeHandler> answers = <String, FakeHandler>{
        'no proof': serverHandler(prove: false, rest: (ApiRequest request) => _tokenAnswer),
        'another key': serverHandler(seed: otherSeed, rest: (ApiRequest request) => _tokenAnswer),
        'bad signature': tamperedProof(serverHandler(rest: (ApiRequest request) => _tokenAnswer)),
      };
      for (final MapEntry<String, FakeHandler> answer in answers.entries) {
        final FakeNetwork network = FakeNetwork(answer.value);
        await expectLater(
          pairServer(fakePayload(directUrl: 'http://127.0.0.1:9797'), network.open),
          throwsA(isA<PairingRefused>().having((PairingRefused refused) => refused.message, 'message', transportErrorCopy['wrong-server']!.text)),
          reason: answer.key,
        );
        expect(network.sent.map(((ConnectionPath, ApiRequest) sent) => sent.$2.path), <String>['/v1/hello'], reason: answer.key);
      }
      final FakeNetwork proven = FakeNetwork(serverHandler(rest: (ApiRequest request) => _tokenAnswer));
      await pairServer(fakePayload(directUrl: 'http://127.0.0.1:9797'), proven.open);
      expect(proven.sentTo('/v1/pair').single.$1, ConnectionPath.direct);
      expect(proven.sent.first.$2.headers[challengeHeader], hasLength(43));
    });

    test('should not lose an unexpected failure on a path', () async {
      final FakeNetwork network = FakeNetwork((ApiRequest request) => throw StateError('broken answer'));
      await expectLater(
        pairServer(both, network.open),
        throwsA(isA<PairingRefused>().having((PairingRefused refused) => refused.code, 'code', 'unreachable')),
      );
    });
  });

  group('pairing failures', () {
    const String securePage = 'https://animus.volmitsoftware.com';
    const Duration cut = Duration(milliseconds: 50);
    final PairingPayload directOnly = fakePayload(directUrl: 'http://127.0.0.1:9797');
    final PairingPayload relayOnly = fakePayload(relayUrl: 'ws://127.0.0.1:9797');

    Matcher fails(PairingFailure failure) => throwsA(isA<PairingRefused>()
        .having((PairingRefused refused) => refused.failure, 'failure', failure)
        .having((PairingRefused refused) => refused.message, 'message', pairingFailureCopy(failure).text));

    FakeNetwork pairs() => FakeNetwork(serverHandler(rest: (ApiRequest request) => _tokenAnswer));

    // Holds every direct request, as a Local Network Access prompt nobody answers does.
    void holdDirect(FakeNetwork network) =>
        network.gate = (ConnectionPath path, ApiRequest request) => path == ConnectionPath.direct ? Completer<void>().future : Future<void>.value();

    TransportFactory relayFailing(FakeNetwork network, String code) => (ConnectionPath path, String url) =>
        path == ConnectionPath.relay ? Future<ServerTransport>.error(TransportFailure(path, code)) : network.open(path, url);

    test('should say the browser blocked a direct path that hangs past the pairing timeout on an https page', () async {
      final FakeNetwork network = pairs();
      holdDirect(network);
      final Stopwatch watch = Stopwatch()..start();
      await expectLater(pairServer(directOnly, network.open, pageOrigin: securePage, pathTimeout: cut), fails(PairingFailure.localNetworkBlocked));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(network.transports.single.closed, isTrue, reason: 'the held request is cut');
      expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/pair'), isEmpty);
    });

    test('should call the same hang unreachable on an http page', () async {
      final FakeNetwork network = pairs();
      holdDirect(network);
      await expectLater(
        pairServer(directOnly, network.open, pageOrigin: 'http://localhost:8791', pathTimeout: cut),
        fails(PairingFailure.unreachable),
      );
    });

    test('should say the browser blocked a direct fetch that failed before any answer on an https page', () async {
      final FakeNetwork network = pairs()..down.add(ConnectionPath.direct);
      await expectLater(pairServer(directOnly, network.open, pageOrigin: securePage), fails(PairingFailure.localNetworkBlocked));
    });

    test('should pair over the relay when the browser blocks the direct path', () async {
      final FakeNetwork network = pairs();
      holdDirect(network);
      final (ServerToken paired, String? _) = await pairServer(both, network.open, pageOrigin: securePage, pathTimeout: cut);
      expect(network.sentTo('/v1/pair').single.$1, ConnectionPath.relay);
      expect(paired.tokenId, 'tok_0001AbCd');
    });

    test('should name the blocked direct path ahead of a relay that is also down', () async {
      final FakeNetwork network = pairs()..down.add(ConnectionPath.direct);
      await expectLater(
        pairServer(both, relayFailing(network, 'relay-unreachable'), pageOrigin: securePage),
        fails(PairingFailure.localNetworkBlocked),
      );
    });

    test('should tell a relay that does not answer from one that does not let the link through', () async {
      for (final String code in <String>['capacity', 'handshake-failed']) {
        await expectLater(pairServer(relayOnly, relayFailing(pairs(), code), pageOrigin: securePage), fails(PairingFailure.relayUnavailable), reason: code);
      }
      final FakeNetwork away = pairs()..serverOnRelay = false;
      await expectLater(pairServer(relayOnly, away.open), fails(PairingFailure.relayUnavailable), reason: 'server not on the relay');
      expect(away.sent, isEmpty, reason: 'nothing is sent while the server is away');
      await expectLater(
        pairServer(relayOnly, (ConnectionPath path, String url) => Completer<ServerTransport>().future, pathTimeout: cut),
        fails(PairingFailure.relayUnreachable),
        reason: 'the relay socket never opened',
      );
      await expectLater(pairServer(relayOnly, relayFailing(pairs(), 'relay-unreachable')), fails(PairingFailure.relayUnreachable));
    });

    test('should call it unreachable when no path answers and neither the browser nor the relay is to blame', () async {
      final FakeNetwork down = pairs()
        ..down.add(ConnectionPath.direct)
        ..serverOnRelay = false;
      await expectLater(pairServer(both, down.open), fails(PairingFailure.unreachable), reason: 'neither its address nor the relay has the server');
      final FakeNetwork silent = pairs()..gate = (ConnectionPath path, ApiRequest request) => Completer<void>().future;
      await expectLater(pairServer(relayOnly, silent.open, pathTimeout: cut), fails(PairingFailure.unreachable), reason: 'the relay is up, the server silent');
    });

    test('should take the error page of a proxy for a server that did not answer', () async {
      final FakeNetwork network = FakeNetwork((ApiRequest request) => const ApiResponse(502, null));
      await expectLater(pairServer(directOnly, network.open), fails(PairingFailure.unreachable));
    });

    test('should put the server refusal ahead of a blocked direct path', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-used')))..down.add(ConnectionPath.direct);
      await expectLater(pairServer(both, network.open, pageOrigin: securePage), fails(PairingFailure.used));
    });

    test('should word a used, a revoked, an unknown and an expired link and a refused page address apart', () async {
      final FakeNetwork used = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-used')));
      await expectLater(pairServer(both, used.open), fails(PairingFailure.used));
      final FakeNetwork revoked = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-revoked')));
      await expectLater(pairServer(both, revoked.open), fails(PairingFailure.revoked));
      final FakeNetwork unknown = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-invalid')));
      await expectLater(pairServer(both, unknown.open), fails(PairingFailure.unknown));
      final FakeNetwork expired = FakeNetwork(serverHandler(rest: (ApiRequest request) => _refuse('pairing-expired')));
      await expectLater(pairServer(both, expired.open), fails(PairingFailure.expired));
      // The server checks the origin of every direct request, hello included.
      final FakeNetwork origin = FakeNetwork((ApiRequest request) => _refuse('origin-not-allowed'));
      await expectLater(pairServer(directOnly, origin.open, pageOrigin: securePage), fails(PairingFailure.originNotAllowed));
    });

    test('should pass on how long the server asks to wait', () async {
      final FakeNetwork network = FakeNetwork(serverHandler(
        rest: (ApiRequest request) => const ApiResponse(429, <String, Object?>{
          'error': <String, Object?>{'code': 'rate-limited', 'message': 'wait', 'retryAfterMillis': 42000}
        }),
      ));
      await expectLater(
        pairServer(both, network.open),
        throwsA(isA<PairingRefused>().having((PairingRefused refused) => refused.retryAfter, 'wait', const Duration(seconds: 42))),
      );
    });

    test('should give every pairing failure one sentence and a next step', () {
      for (final PairingFailure failure in PairingFailure.values) {
        final ErrorCopy copy = pairingFailureCopy(failure);
        expect(copy.cause, endsWith('.'), reason: failure.name);
        expect(copy.next, endsWith('.'), reason: failure.name);
        expect(PairingRefused.because(failure).failure, failure);
        expect(PairingRefused.because(failure).message, copy.text);
      }
      expect(PairingRefused('rate-limited', serverCopy('rate-limited')).failure, PairingFailure.other);
      expect(PairingRefused('pairing-expired', serverCopy('pairing-expired')).failure, PairingFailure.expired);
    });

    group('from the hub', () {
      String code({required DateTime expiresAt}) => pairingCode(
            directUrl: 'http://127.0.0.1:9797',
            fingerprint: fakeFingerprint,
            serverKey: fakeServerKey,
            tokenId: 'tok_0001AbCd',
            secret: 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
            expiresAt: expiresAt,
            scopes: const <String>['read'],
          );

      ServerHub hub(FakeNetwork network, {String? pageOrigin}) => ServerHub(
            profiles: ServerProfileStore(local: MemoryKeyValueStore(), session: MemoryKeyValueStore()),
            open: (ConnectionPath path, String url, String fingerprint) => network.open(path, url),
            schemas: schemas,
            pageOrigin: pageOrigin,
            now: () => DateTime.utc(2026, 11, 5),
          );

      test('should let the server judge a link that this clock says is over', () async {
        final FakeNetwork network = pairs();
        await hub(network).pair(code(expiresAt: DateTime.utc(2026, 11, 4)), remember: false);
        expect(network.sentTo('/v1/pair'), hasLength(1));
      });

      test('should judge a failed direct path by the page it runs on', () async {
        final FakeNetwork network = pairs()..down.add(ConnectionPath.direct);
        final String link = code(expiresAt: DateTime.utc(2030));
        await expectLater(hub(network, pageOrigin: securePage).pair(link, remember: false), fails(PairingFailure.localNetworkBlocked));
        await expectLater(hub(network).pair(link, remember: false), fails(PairingFailure.unreachable));
      });
    });
  });

  group('local network blocking', () {
    test('should suspect the browser only for an https page calling plain http on a local address', () {
      const List<String> local = <String>[
        'http://127.0.0.1:9797',
        'http://localhost:9797',
        'http://[::1]:9797',
        'http://10.0.0.5',
        'http://172.16.0.1',
        'http://172.31.255.255:80',
        'http://192.168.1.20:9797/',
        'http://169.254.1.1',
        'http://minecraft.local:9797',
      ];
      for (final String url in local) {
        expect(browserMayBlock('https://animus.volmitsoftware.com', url), isTrue, reason: url);
        expect(browserMayBlock('http://localhost:8791', url), isFalse, reason: url);
        expect(browserMayBlock(null, url), isFalse, reason: url);
      }
      for (final String url in <String>['https://127.0.0.1:9797', 'http://172.32.0.1', 'http://8.8.8.8', 'http://example.com', 'http://192.169.0.1', '']) {
        expect(browserMayBlock('https://animus.volmitsoftware.com', url), isFalse, reason: url);
      }
    });
  });

  group('connection', () {
    test('should turn any failure during an attempt into a retry with plain words', () async {
      bool broken = true;
      final FakeNetwork network = FakeNetwork((ApiRequest request) {
        if (broken) throw StateError('a bug');
        return serverHandler()(request);
      });
      final Waits waits = Waits();
      final ServerConnection connection = ServerConnection(profile: profile, token: token, open: network.open, delay: waits.call, handshakeTimeout: handshakeBudget);
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.reconnecting);
      expect(connection.status.message, transportErrorCopy['dropped']!.text);
      broken = false;
      waits.releaseAll();
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
      await connection.dispose();
    });
  });

  group('saved servers', () {
    const ServerProfile other = ServerProfile(fingerprint: fakeFingerprint, serverKey: fakeServerKey, name: 'Other', relayUrl: 'wss://relay');

    ServerHub hub(MemoryKeyValueStore local) => ServerHub(
          profiles: ServerProfileStore(local: local, session: MemoryKeyValueStore()),
          open: (ConnectionPath path, String url, String fingerprint) => FakeNetwork(serverHandler()).open(path, url),
          schemas: schemas,
        );

    test('should reload the list when another tab changes it', () async {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      final ServerHub servers = hub(local);
      int changes = 0;
      servers.addListener(() => changes++);
      local.writeFromOtherTab(ServerProfileStore.profilesKey, jsonEncode(<Object?>[other.toJson()]));
      expect(servers.servers.single.name, 'Other');
      expect(changes, 1);
    });

    test('should re-read the list before forgetting, keeping what another tab saved', () async {
      final String key = base64UrlNoPadding(List<int>.filled(32, 7));
      final ServerProfile second = ServerProfile(fingerprint: fingerprintOf(key), serverKey: key, name: 'Second', relayUrl: 'wss://relay');
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      ServerProfileStore(local: local, session: MemoryKeyValueStore()).save(<ServerProfile>[profile]);
      final ServerHub servers = hub(local);
      // The other tab writes, but this tab misses the event.
      local.values[ServerProfileStore.profilesKey] = jsonEncode(<Object?>[profile.toJson(), second.toJson()]);
      servers.forget(profile.id);
      expect(servers.servers.single.name, 'Second');
    });

    test('should say when the browser refused to store a token', () {
      final ServerProfileStore store = ServerProfileStore(local: MemoryKeyValueStore(refuseWrites: true), session: MemoryKeyValueStore(refuseWrites: true));
      expect(store.saveToken(profile, token), isFalse);
      expect(ServerProfileStore(local: MemoryKeyValueStore(), session: MemoryKeyValueStore()).saveToken(profile, token), isTrue);
    });
  });
}
