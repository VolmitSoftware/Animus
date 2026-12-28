import 'dart:async';

import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:animus_editor/services/server/request_pacer.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/server_proof.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:test/test.dart';

import 'support/fake_transport.dart';

void main() {
  late FakeNetwork network;
  late Waits waits;
  late ServerConnection connection;
  late List<ConnectionPhase> phases;
  late DateTime clock;

  ServerConnection make({ServerProfile serverProfile = profile, ServerToken? withToken, TransportFactory? open, bool Function()? visible}) {
    final ServerConnection made = ServerConnection(
      profile: serverProfile,
      token: withToken ?? token,
      open: open ?? network.open,
      delay: waits.call,
      handshakeTimeout: handshakeBudget,
      visible: visible ?? () => true,
      chance: () => 0,
      now: () => clock,
    );
    made.statuses.listen((ConnectionStatus status) => phases.add(status.phase));
    return made;
  }

  /// Lets the pause after a loss pass.
  Future<void> afterPause() async {
    await settle();
    expect(waits.release(shortestPause), 1);
    await settle();
  }

  setUp(() {
    network = FakeNetwork(serverHandler());
    waits = Waits();
    phases = <ConnectionPhase>[];
    clock = DateTime.utc(2026, 11, 4, 12);
    connection = make();
  });

  tearDown(() async => connection.dispose());

  test('should go online over the direct path when both answer', () async {
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.online);
    expect(connection.status.path, ConnectionPath.direct);
    expect(connection.hello?['platform'], 'paper');
    expect(network.streams.single.$1, ConnectionPath.direct);
  });

  test('should fail over to the relay when the direct path is unreachable', () async {
    network.down.add(ConnectionPath.direct);
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.online);
    expect(connection.status.path, ConnectionPath.relay);
  });

  test('should forward server events while online, and keep the open frame of a stream to itself', () async {
    final List<Map<String, Object?>> events = <Map<String, Object?>>[];
    connection.events.listen(events.add);
    await connection.connect();
    expect(events, isEmpty);
    network.lastStream.emit(<String, Object?>{'type': 'catalog', 'documents': <Object?>[]});
    expect(events.single['type'], 'catalog');
  });

  test('should reconnect on the other path after a short pause when the event stream drops', () async {
    await connection.connect();
    network.down.add(ConnectionPath.direct);
    await network.lastStream.end();
    await afterPause();
    expect(connection.status.phase, ConnectionPhase.online);
    expect(connection.status.path, ConnectionPath.relay);
    expect(phases, containsAllInOrder(<ConnectionPhase>[ConnectionPhase.online, ConnectionPhase.reconnecting, ConnectionPhase.connecting, ConnectionPhase.online]));
  });

  test('should reconnect over the relay and open a new stream when the server closes a slow stream at its limit', () async {
    network.down.add(ConnectionPath.direct);
    await connection.connect();
    expect(connection.status.path, ConnectionPath.relay);
    final List<String?> messages = <String?>[];
    connection.statuses.listen((ConnectionStatus status) => messages.add(status.message));
    final FakeSubscription slow = network.lastStream;
    slow.emit(<String, Object?>{'type': 'closing', 'reason': 'limit'});
    await slow.end('limit');
    await afterPause();
    expect(messages, contains(contains('Fell behind on server events.')));
    expect(connection.status.phase, ConnectionPhase.online, reason: 'a limit close is not a pairing problem');
    expect(connection.status.path, ConnectionPath.relay);
    expect(network.streams, hasLength(2));
    expect(network.lastStream.isOpen, isTrue);
  });

  test('should back off instead of reopening at once when the server refuses an event stream it opened', () async {
    await connection.connect();
    expect(connection.status.path, ConnectionPath.direct);
    await network.lastStream.end('rate-limited');
    await settle();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.attempt, 1);
    expect(waits.durations, <Duration>[const Duration(seconds: 1)]);
    expect(network.streams, hasLength(1), reason: 'no new stream before the wait');
    waits.releaseAll();
    await settle();
    expect(connection.status.phase, ConnectionPhase.online);
    await network.lastStream.end('rate-limited');
    await settle();
    expect(connection.status.attempt, 2, reason: 'a refusal right after going online does not reset the backoff');
    expect(network.streams, hasLength(2));
  });

  test('should wait out the server hint when the relay refuses the event stream', () async {
    network.down.add(ConnectionPath.direct);
    network.refuseStreamWith = const StreamRefused(429, 'rate-limited', retryAfter: Duration(seconds: 60));
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(waits.durations, <Duration>[const Duration(seconds: 60)]);
  });

  test('should keep at most $maxRequestsInFlight requests in flight and send the rest as answers arrive', () async {
    network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
    await connection.connect();
    final List<Completer<void>> held = <Completer<void>>[];
    network.gate = (ConnectionPath path, ApiRequest request) {
      if (request.path != '/v1/catalog') return Future<void>.value();
      final Completer<void> answer = Completer<void>();
      held.add(answer);
      return answer.future;
    };
    final List<Future<ApiResponse>> answers = <Future<ApiResponse>>[
      for (int index = 0; index < maxRequestsInFlight + 4; index++) connection.request(const ApiRequest('GET', '/v1/catalog')),
    ];
    await settle();
    expect(held, hasLength(maxRequestsInFlight));
    held.first.complete();
    await settle();
    expect(held, hasLength(maxRequestsInFlight + 1));
    while (held.any((Completer<void> answer) => !answer.isCompleted)) {
      for (final Completer<void> answer in held.toList()) {
        if (!answer.isCompleted) answer.complete();
      }
      await settle();
    }
    expect((await Future.wait(answers)).every((ApiResponse answer) => answer.ok), isTrue);
    expect(held, hasLength(maxRequestsInFlight + 4));
  });

  test('should back off and retry when both paths are down', () async {
    network.down.addAll(ConnectionPath.values);
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.attempt, 1);
    expect(waits.pending.single.$1, const Duration(seconds: 1));
    waits.releaseAll();
    await settle();
    expect(connection.status.attempt, 2);
    expect(waits.pending.single.$1, const Duration(seconds: 1));
    waits.releaseAll();
    await settle();
    expect(waits.pending.single.$1, const Duration(seconds: 2));
    network.down.clear();
    connection.retryNow();
    await settle();
    expect(connection.status.phase, ConnectionPhase.online);
  });

  test('should say the server did not answer when both paths are down', () async {
    network.down.addAll(ConnectionPath.values);
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.message, startsWith('Server did not answer on either path.'));
    expect(connection.status.message, isNot(contains('Relay')));
  });

  test('should name the path when a server paired with one path does not answer', () async {
    connection = make(serverProfile: relayOnly);
    network.down.add(ConnectionPath.relay);
    await connection.connect();
    expect(connection.status.message, isNot(contains('either path')), reason: 'one path names its own failure');
  });

  test('should refuse a path that answers with another fingerprint and stop trying', () async {
    network.handler = serverHandler(fingerprint: 'sha256:${'0' * 64}');
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.refused);
    expect(connection.status.message, contains('A different server answered'));
    expect(network.sent.where((( ConnectionPath, ApiRequest) sent) => sent.$2.path != '/v1/hello'), isEmpty);
    expect(waits.pending, isEmpty);
  });

  group('relay server proof', () {
    setUp(() => connection = make(serverProfile: relayOnly));

    Future<void> expectRefused(FakeHandler relay) async {
      network.handler = relay;
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.refused);
      expect(connection.status.message, contains('A different server answered'));
      expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path != '/v1/hello'), isEmpty);
      expect(network.streams, isEmpty);
    }

    test('should refuse a relay hello without a proof and send no token', () => expectRefused(serverHandler(prove: false)));

    test('should refuse a relay proof from a key that is not the pinned one', () => expectRefused(serverHandler(seed: otherSeed)));

    test('should refuse a relay proof whose signature does not verify', () => expectRefused(tamperedProof(serverHandler())));

    test('should refuse a relay proof signed over the relay registration prefix',
        () => expectRefused(serverHandler(prefix: 'animus-relay/1 ')));

    test('should go online over the relay with a valid proof of a fresh challenge', () async {
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.relay);
      await network.lastStream.end();
      await afterPause();
      final List<String?> challenges = <String?>[
        for (final (ConnectionPath path, ApiRequest request) in network.sent)
          if (path == ConnectionPath.relay && request.path == '/v1/hello') request.headers[challengeHeader],
      ];
      expect(challenges, hasLength(2));
      expect(challenges.every((String? challenge) => challenge != null && challenge.length == 43), isTrue);
      expect(challenges.first, isNot(challenges.last));
    });
  });

  test('should go online directly only with a proof of a fresh challenge', () async {
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.online);
    expect(connection.status.path, ConnectionPath.direct);
    expect(network.sent.first.$2.headers[challengeHeader], hasLength(43));
  });

  test('should refuse a direct hello without a proof and send no token', () async {
    network.handler = serverHandler(prove: false);
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.refused);
    expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path != '/v1/hello'), isEmpty);
  });

  test('should ask to pair again when the server refuses the token', () async {
    connection = make(withToken: ServerToken(token: 'anm_old.secret', tokenId: 'old', scopes: const <String>['read'], expiresAt: DateTime.utc(2030)));
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.needsPairing);
    expect(connection.token, isNull);
  });

  test('should ask to pair again when the stream closes because the token was revoked', () async {
    await connection.connect();
    await network.lastStream.end('token-revoked');
    await settle();
    expect(connection.status.phase, ConnectionPhase.needsPairing);
  });

  test('should send the bearer token and a strictly increasing counter on mutating requests', () async {
    network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
    await connection.connect();
    await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}));
    await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}));
    await connection.request(const ApiRequest('GET', '/v1/catalog'));
    final List<ApiRequest> posts = <ApiRequest>[for (final (ConnectionPath _, ApiRequest request) in network.sent) if (request.method == 'POST') request];
    final int first = int.parse(posts[0].headers['X-Animus-Counter']!);
    final int second = int.parse(posts[1].headers['X-Animus-Counter']!);
    expect(second, greaterThan(first));
    expect(posts.every((ApiRequest request) => request.headers['Authorization'] == 'Bearer anm_tok.secret'), isTrue);
    final ApiRequest get = network.sent.last.$2;
    expect(get.headers.containsKey('X-Animus-Counter'), isFalse);
  });

  test('should refuse requests while offline and reconnect when a request fails on the path', () async {
    await expectLater(connection.request(const ApiRequest('GET', '/v1/catalog')), throwsA(isA<NotConnected>()));
    await connection.connect();
    network.down.add(ConnectionPath.direct);
    await expectLater(connection.request(const ApiRequest('GET', '/v1/catalog')), throwsA(isA<TransportFailure>()));
    await afterPause();
    expect(connection.status.path, ConnectionPath.relay);
    expect(connection.status.phase, ConnectionPhase.online);
  });

  test('should go offline and stop retrying on disconnect', () async {
    await connection.connect();
    await connection.disconnect();
    expect(connection.status.phase, ConnectionPhase.offline);
    await settle();
    expect(connection.status.phase, ConnectionPhase.offline);
  });

  group('direct recovery while on the relay', () {
    const Duration overlap = Duration(seconds: 2);

    Future<void> onRelay() async {
      network.down.add(ConnectionPath.direct);
      await connection.connect();
      expect(connection.status.path, ConnectionPath.relay);
    }

    /// Lets the next probe run against a reachable direct path.
    Future<void> probeRecovers() async {
      network.down.remove(ConnectionPath.direct);
      expect(waits.release(const Duration(seconds: 15)), 1);
      await settle();
    }

    Iterable<FakeSubscription> directStreams() => <FakeSubscription>[
          for (final (ConnectionPath path, FakeSubscription stream) in network.streams)
            if (path == ConnectionPath.direct) stream,
        ];

    test('should probe the direct path with backoff while online over the relay', () async {
      await onRelay();
      expect(waits.durations, <Duration>[const Duration(seconds: 15)]);
      final FakeSubscription relayStream = network.streamOn(ConnectionPath.relay);
      for (final Duration wait in <Duration>[const Duration(seconds: 15), const Duration(seconds: 30), const Duration(seconds: 60)]) {
        expect(waits.release(wait), 1);
        await settle();
      }
      expect(waits.durations, <Duration>[const Duration(seconds: 60)]);
      expect(network.opened.where((ConnectionPath path) => path == ConnectionPath.direct).length, 4);
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.relay);
      expect(relayStream.isOpen, isTrue);
    });

    test('should not probe while online over the direct path', () async {
      await connection.connect();
      expect(connection.status.path, ConnectionPath.direct);
      expect(waits.pending, isEmpty);
    });

    test('should probe at once when asked', () async {
      await onRelay();
      network.down.remove(ConnectionPath.direct);
      connection.probeNow();
      await settle();
      expect(directStreams(), hasLength(1));
      expect(waits.durations, contains(overlap));
    });

    test('should switch back to direct once the direct stream outlived the overlap', () async {
      await onRelay();
      final FakeSubscription relayStream = network.streamOn(ConnectionPath.relay);
      await probeRecovers();
      expect(network.streamOn(ConnectionPath.direct).isOpen, isTrue);
      expect(connection.status.path, ConnectionPath.relay, reason: 'not committed before the overlap');
      expect(relayStream.isOpen, isTrue);
      phases.clear();
      waits.release(overlap);
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.direct);
      expect(phases, <ConnectionPhase>[ConnectionPhase.online], reason: 'the switch never leaves online');
      expect(relayStream.isOpen, isFalse);
      network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
      await connection.request(const ApiRequest('GET', '/v1/catalog'));
      expect(network.sent.last.$1, ConnectionPath.direct);
    });

    test('should finish a request sent over the relay after the switch commits', () async {
      network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{'applied': true}));
      await onRelay();
      final FakeTransport relay = network.transports.lastWhere((FakeTransport transport) => transport.path == ConnectionPath.relay);
      final Completer<void> held = Completer<void>();
      network.gate = (ConnectionPath path, ApiRequest request) async {
        if (path == ConnectionPath.relay && request.path == '/v1/changes') await held.future;
      };
      final Future<ApiResponse> inFlight = connection.request(const ApiRequest('POST', '/v1/changes', body: <String, Object?>{}));
      await probeRecovers();
      waits.release(overlap);
      await settle();
      expect(connection.status.path, ConnectionPath.direct);
      expect(relay.closed, isFalse, reason: 'kept open for the request in flight');
      held.complete();
      final ApiResponse response = await inFlight;
      expect(response.ok, isTrue);
      expect(response.body, <String, Object?>{'applied': true});
      await settle();
      expect(relay.closed, isTrue);
      expect(connection.status.path, ConnectionPath.direct);
    });

    test('should deliver every event once across the overlap', () async {
      await onRelay();
      final List<String> seen = <String>[];
      connection.events.listen((Map<String, Object?> event) => seen.add(event['previewId']! as String));
      Map<String, Object?> event(String id) => <String, Object?>{'type': 'preview', 'previewId': id, 'state': 'running'};
      final FakeSubscription relayStream = network.streamOn(ConnectionPath.relay);
      relayStream.emit(event('before'));
      await probeRecovers();
      final FakeSubscription directStream = network.streamOn(ConnectionPath.direct);
      relayStream.emit(event('relay-only'));
      directStream.emit(event('direct-first'));
      relayStream.emit(event('direct-first'));
      relayStream.emit(event('relay-first'));
      directStream.emit(event('relay-first'));
      relayStream.emit(event('relay-ahead'));
      waits.release(overlap);
      await settle();
      expect(connection.status.path, ConnectionPath.direct);
      directStream.emit(event('relay-ahead'));
      directStream.emit(event('after'));
      expect(seen, <String>['before', 'relay-only', 'direct-first', 'relay-first', 'relay-ahead', 'after']);
    });

    test('should stay on the relay when the direct path answers with another fingerprint', () async {
      await onRelay();
      final FakeSubscription relayStream = network.streamOn(ConnectionPath.relay);
      network.pathHandlers[ConnectionPath.direct] = serverHandler(fingerprint: 'sha256:${'0' * 64}');
      final int sentBefore = network.sent.length;
      await probeRecovers();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.relay);
      expect(relayStream.isOpen, isTrue);
      final List<(ConnectionPath, ApiRequest)> probed = network.sent.sublist(sentBefore);
      expect(probed.where(((ConnectionPath, ApiRequest) sent) => sent.$1 == ConnectionPath.direct && sent.$2.path != '/v1/hello'), isEmpty);
      expect(directStreams(), isEmpty);
      expect(waits.durations, <Duration>[const Duration(seconds: 30)]);
    });

    test('should send no token to a direct path that cannot prove the pinned key', () async {
      await onRelay();
      network.pathHandlers[ConnectionPath.direct] = serverHandler(prove: false);
      final int sentBefore = network.sent.length;
      await probeRecovers();
      expect(connection.status.path, ConnectionPath.relay);
      final List<(ConnectionPath, ApiRequest)> probed = network.sent.sublist(sentBefore);
      expect(probed.where(((ConnectionPath, ApiRequest) sent) => sent.$1 == ConnectionPath.direct && sent.$2.path != '/v1/hello'), isEmpty);
      expect(directStreams(), isEmpty);
    });

    test('should stay on the relay when the direct stream closes during the overlap', () async {
      await onRelay();
      final FakeSubscription relayStream = network.streamOn(ConnectionPath.relay);
      await probeRecovers();
      await network.streamOn(ConnectionPath.direct).end('unauthorized');
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.relay);
      expect(relayStream.isOpen, isTrue);
      expect(connection.token, isNotNull);
      expect(waits.durations, contains(const Duration(seconds: 30)));
    });

    test('should keep X-Animus-Counter strictly increasing across the switch', () async {
      network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
      await onRelay();
      await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}));
      await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}));
      await probeRecovers();
      waits.release(overlap);
      await settle();
      expect(connection.status.path, ConnectionPath.direct);
      await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}));
      final List<(ConnectionPath, int)> counters = <(ConnectionPath, int)>[
        for (final (ConnectionPath path, ApiRequest request) in network.sent)
          if (request.headers['X-Animus-Counter'] != null) (path, int.parse(request.headers['X-Animus-Counter']!)),
      ];
      expect(<ConnectionPath>[for (final (ConnectionPath path, int _) in counters) path],
          <ConnectionPath>[ConnectionPath.relay, ConnectionPath.relay, ConnectionPath.direct]);
      for (int index = 1; index < counters.length; index++) {
        expect(counters[index].$2, greaterThan(counters[index - 1].$2));
      }
    });

    test('should fail over to the relay again when the recovered direct path drops', () async {
      await onRelay();
      await probeRecovers();
      waits.release(overlap);
      await settle();
      network.down.add(ConnectionPath.direct);
      await network.streamOn(ConnectionPath.direct).end();
      await afterPause();
      expect(connection.status.path, ConnectionPath.relay);
      expect(waits.durations, contains(const Duration(seconds: 15)));
    });
  });

  test('should retry within 1 to 5 seconds for the first minute, then back off to 30 seconds', () {
    expect(<int>[for (int attempt = 1; attempt <= 12; attempt++) reconnectDelay(attempt, away: const Duration(seconds: 20)).inSeconds],
        <int>[1, 1, 2, 2, 3, 3, 4, 5, 5, 5, 5, 5]);
    expect(<int>[for (final int seconds in <int>[61, 95, 125, 300]) reconnectDelay(20, away: Duration(seconds: seconds)).inSeconds], <int>[10, 20, 30, 30]);
  });

  test('should stay subscribed on the relay while the server restarts and reconnect the moment it is back', () async {
    network.down.add(ConnectionPath.direct);
    await connection.connect();
    expect(connection.status.path, ConnectionPath.relay);
    final int relays = network.opened.where((ConnectionPath path) => path == ConnectionPath.relay).length;
    await network.serverLeaves();
    await settle();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.message, 'Server restarting. Reconnecting.');
    expect(network.transports.where((FakeTransport transport) => transport.path == ConnectionPath.relay && !transport.closed), hasLength(1),
        reason: 'the relay socket stays open');
    waits.releaseAll();
    await settle();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(network.opened.where((ConnectionPath path) => path == ConnectionPath.relay).length, relays, reason: 'no new relay socket per retry');
    network.serverReturns();
    await settle();
    expect(connection.status.phase, ConnectionPhase.online, reason: 'online without waiting out the backoff');
    expect(network.lastStream.isOpen, isTrue);
  });

  test('should say the connection was lost, not a restart, when both paths go quiet without a stop notice', () async {
    await connection.connect();
    network.down.addAll(ConnectionPath.values);
    await network.lastStream.end();
    await afterPause();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.message, 'Lost the connection to the server. Reconnecting.');
  });

  test('should keep saying the server is restarting while it is quiet after it said it stops', () async {
    await connection.connect();
    network.down.addAll(ConnectionPath.values);
    network.lastStream.emit(<String, Object?>{'type': 'closing', 'reason': 'server-stopping'});
    await network.lastStream.end('server-stopping');
    await settle();
    expect(connection.status.phase, ConnectionPhase.reconnecting);
    expect(connection.status.message, 'Server restarting. Reconnecting.');
    waits.releaseAll();
    await settle();
    expect(connection.status.message, 'Server restarting. Reconnecting.', reason: 'the retries that find nothing keep the known cause');
  });

  test('should send no counter on a read-only batch read', () async {
    network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
    await connection.connect();
    await connection.request(const ApiRequest('POST', '/v1/documents/read', body: <String, Object?>{'refs': <Object?>[]}, counted: false));
    final ApiRequest read = network.sent.last.$2;
    expect(read.headers['Authorization'], 'Bearer anm_tok.secret');
    expect(read.headers.containsKey('X-Animus-Counter'), isFalse);
  });

  test('should retry a rate-limited read after the server hint, at most five times, and return the last answer', () async {
    int refusals = 3;
    network.handler = serverHandler(rest: (ApiRequest request) {
      if (refusals-- > 0) {
        return const ApiResponse(429, <String, Object?>{'error': <String, Object?>{'code': 'rate-limited', 'message': 'slow', 'retryAfterMillis': 50}});
      }
      return const ApiResponse(200, <String, Object?>{'documents': <Object?>[]});
    });
    // Retry waits pass at once; the handshake budget never runs out.
    connection = ServerConnection(
      profile: profile,
      token: token,
      open: network.open,
      delay: (Duration wait) => wait == handshakeBudget ? Completer<void>().future : Future<void>.value(),
      handshakeTimeout: handshakeBudget,
    );
    await connection.connect();
    final ApiResponse answer = await connection.requestRetrying(const ApiRequest('GET', '/v1/catalog'));
    expect(answer.ok, isTrue);
    refusals = 100;
    final ApiResponse refused = await connection.requestRetrying(const ApiRequest('GET', '/v1/catalog'));
    expect(refused.errorCode, 'rate-limited');
    expect(refused.retryAfter, const Duration(milliseconds: 50));
    expect(network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/catalog'), hasLength(4 + 6));
  });

  test('should let a burst of 38 requests go at once, pace the rest under 20 a second and wait out a refusal', () async {
    final RequestPacer pacer = RequestPacer();
    final Stopwatch watch = Stopwatch()..start();
    for (int index = 0; index < 38; index++) {
      await pacer.take();
    }
    expect(watch.elapsedMilliseconds, lessThan(40));
    await pacer.take();
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(40), reason: 'the 39th waits for a token');
    pacer.hold(const Duration(milliseconds: 150));
    final int held = watch.elapsedMilliseconds;
    await pacer.take();
    expect(watch.elapsedMilliseconds - held, greaterThanOrEqualTo(140));
  });

  test('should give background requests the full rate while nothing else waits, never the last 12 tokens', () async {
    final RequestPacer pacer = RequestPacer();
    final Stopwatch watch = Stopwatch()..start();
    for (int index = 0; index < 26; index++) {
      await pacer.take(background: true);
    }
    expect(watch.elapsedMilliseconds, lessThan(40), reason: 'the burst less the reserve goes at once');
    int taken = 0;
    final Stopwatch more = Stopwatch()..start();
    while (more.elapsedMilliseconds < 500) {
      await pacer.take(background: true);
      taken++;
    }
    expect(taken, inInclusiveRange(7, 12), reason: 'then the full 18 a second');
    final Stopwatch rest = Stopwatch()..start();
    for (int index = 0; index < 12; index++) {
      await pacer.take();
    }
    expect(rest.elapsedMilliseconds, lessThan(40), reason: 'the reserve: a burst of reads or an Apply goes at once');
  });

  test('should send waiting requests first and keep background requests to half the rate meanwhile', () async {
    final RequestPacer pacer = RequestPacer();
    for (int index = 0; index < 26; index++) {
      await pacer.take(background: true);
    }
    int background = 0;
    bool loading = true;
    final Future<void> load = () async {
      while (loading) {
        await pacer.take(background: true);
        background++;
      }
    }();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final Stopwatch watch = Stopwatch()..start();
    final List<Future<void>> rest = <Future<void>>[for (int index = 0; index < 25; index++) pacer.take()];
    await Future.wait(rest.take(12));
    expect(watch.elapsedMilliseconds, lessThan(60), reason: 'the first twelve go from the reserve');
    final int before = background;
    await Future.wait(rest);
    final double seconds = watch.elapsedMilliseconds / 1000;
    loading = false;
    await load;
    expect(seconds, lessThan(2.2), reason: 'the other 13 get at least half the rate');
    expect(background - before, inInclusiveRange(1, (seconds * 9).ceil() + 2), reason: 'background keeps going at half the rate, no more');
  });

  test('should keep background requests to 4 in flight, so a request of the rest goes past them', () async {
    network.handler = serverHandler(rest: (ApiRequest request) => const ApiResponse(200, <String, Object?>{}));
    await connection.connect();
    final List<Completer<void>> held = <Completer<void>>[];
    network.gate = (ConnectionPath path, ApiRequest request) {
      if (!request.background) return Future<void>.value();
      final Completer<void> answer = Completer<void>();
      held.add(answer);
      return answer.future;
    };
    final List<Future<ApiResponse>> loads = <Future<ApiResponse>>[
      for (int index = 0; index < 10; index++) connection.request(ApiRequest('GET', '/v1/terrain/blocks?cx=$index', background: true)),
    ];
    await settle();
    expect(held, hasLength(4));
    expect((await connection.request(const ApiRequest('GET', '/v1/catalog')).timeout(const Duration(seconds: 1))).ok, isTrue);
    while (held.any((Completer<void> answer) => !answer.isCompleted)) {
      for (final Completer<void> answer in held.toList()) {
        if (!answer.isCompleted) answer.complete();
      }
      await settle();
    }
    expect((await Future.wait(loads)).every((ApiResponse answer) => answer.ok), isTrue);
  });

  group('handshake budget', () {
    test('should give up on a server whose hello never answers and blame the server', () async {
      connection = make(serverProfile: relayOnly);
      network.gate = (ConnectionPath path, ApiRequest request) => request.path == '/v1/hello' ? Completer<void>().future : Future<void>.value();
      final Future<void> firstRound = connection.connect();
      await settle();
      expect(connection.status.phase, ConnectionPhase.connecting);
      waits.expireBudgets();
      await firstRound;
      expect(connection.status.message, transportCopy('timeout').text);
      expect(network.transports.single.closed, isTrue);
    });

    test('should give up on a stream that never sends its open frame', () async {
      network.withholdOpen = true;
      final Future<void> firstRound = connection.connect();
      await settle();
      expect(connection.status.phase, ConnectionPhase.connecting);
      waits.expireBudgets();
      await settle();
      waits.expireBudgets();
      await firstRound;
      expect(connection.status.phase, ConnectionPhase.reconnecting);
      expect(network.streams.every(((ConnectionPath, FakeSubscription) stream) => !stream.$2.isOpen), isTrue);
      expect(network.transports.every((FakeTransport transport) => transport.closed), isTrue);
    });

    test('should close a path that opens after its budget ran out and blame the relay', () async {
      final Completer<ServerTransport> opening = Completer<ServerTransport>();
      connection = make(serverProfile: relayOnly, open: (ConnectionPath path, String url) => opening.future);
      await Future.wait(<Future<void>>[connection.connect(), settle().then((void _) => waits.expireBudgets())]);
      expect(connection.status.phase, ConnectionPhase.reconnecting);
      expect(connection.status.message, transportCopy('relay-unreachable').text);
      final FakeTransport late = FakeRelayTransport(network);
      opening.complete(late);
      await settle();
      expect(late.closed, isTrue);
      expect(network.streams, isEmpty);
      expect(connection.status.phase, ConnectionPhase.reconnecting);
    });

    test('should not cut a path that finished its handshake inside the budget', () async {
      await connection.connect();
      waits.expireBudgets();
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(network.lastStream.isOpen, isTrue);
    });

    test('should not go online when the handshake finishes after a disconnect', () async {
      final Completer<void> held = Completer<void>();
      network.gate = (ConnectionPath path, ApiRequest request) => request.path == '/v1/capabilities' ? held.future : Future<void>.value();
      unawaited(connection.connect());
      await settle();
      await connection.disconnect();
      held.complete();
      await settle();
      expect(connection.status.phase, ConnectionPhase.offline);
      expect(network.streams, isEmpty);
      expect(network.transports.every((FakeTransport transport) => transport.closed), isTrue);
    });

    test('should keep a parked relay open when the budget runs out after the server left it', () async {
      connection = make(serverProfile: relayOnly);
      network.serverOnRelay = false;
      await connection.connect();
      expect(connection.status.message, transportCopy('server-offline').text);
      waits.expireBudgets();
      await settle();
      expect(network.transports.single.closed, isFalse, reason: 'the parked relay hears the server come back');
    });
  });

  group('backoff while the page is visible', () {
    test('should cap the late backoff at 5 seconds while visible and keep 30 seconds while hidden', () {
      expect(<int>[for (final int seconds in <int>[61, 95, 125, 300]) reconnectDelay(20, away: Duration(seconds: seconds), visible: true).inSeconds], <int>[5, 5, 5, 5]);
      expect(reconnectDelay(3, away: const Duration(seconds: 20), visible: true), const Duration(seconds: 2), reason: 'the first minute is unchanged');
    });

    test('should read the page each time it waits', () async {
      bool visible = true;
      connection = make(visible: () => visible);
      network.down.addAll(ConnectionPath.values);
      await connection.connect();
      clock = clock.add(const Duration(minutes: 2));
      waits.releaseAll();
      await settle();
      expect(waits.durations, <Duration>[const Duration(seconds: 5)]);
      visible = false;
      waits.releaseAll();
      await settle();
      expect(waits.durations, <Duration>[const Duration(seconds: 30)]);
    });
  });

  group('the open frame', () {
    test('should move the end and the scopes of the token and say so', () async {
      network.openExpiresAt = DateTime.utc(2030, 2, 3);
      network.openScopes = <String>['read', 'spawn'];
      final List<ServerToken> moved = <ServerToken>[];
      connection.tokenChanges.listen(moved.add);
      await connection.connect();
      expect(connection.token!.expiresAt, DateTime.utc(2030, 2, 3));
      expect(connection.token!.scopes, <String>['read', 'spawn']);
      expect(moved.single.token, token.token);
      expect(moved.single.expiresAt, DateTime.utc(2030, 2, 3));
    });

    test('should end the pairing when the stream closes for the token before it', () async {
      network.closeBeforeOpen.addAll(<ConnectionPath, String>{ConnectionPath.direct: 'token-revoked', ConnectionPath.relay: 'token-revoked'});
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.needsPairing);
      expect(connection.status.message, serverCopy('token-revoked').text);
      expect(connection.endedToken, 'tok');
    });

    test('should leave it out of the overlap of two streams', () async {
      network.down.add(ConnectionPath.direct);
      final List<Object?> heard = <Object?>[];
      connection.events.listen((Map<String, Object?> event) => heard.add(event['type']));
      await connection.connect();
      network.down.clear();
      waits.release(const Duration(seconds: 15));
      await settle();
      expect(network.streamOn(ConnectionPath.direct).isOpen, isTrue);
      waits.release(connection.overlap);
      await settle();
      expect(connection.status.path, ConnectionPath.direct);
      expect(heard, isEmpty);
    });
  });

  test('should let the server judge an expiry that this clock says is past', () async {
    clock = DateTime.utc(2031);
    await connection.connect();
    expect(connection.status.phase, ConnectionPhase.online);
  });

  test('should take the counter of a server that refused one as replayed and send once more', () async {
    int refusals = 1;
    int counterOf(ApiRequest request) => int.parse(request.headers['X-Animus-Counter']!);
    network.handler = serverHandler(
      rest: (ApiRequest request) => refusals-- > 0
          ? ApiResponse(409, <String, Object?>{
              'error': <String, Object?>{'code': 'counter-replayed', 'message': 'counter', 'counter': counterOf(request) + 500}
            })
          : const ApiResponse(200, <String, Object?>{}),
    );
    await connection.connect();
    expect((await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}))).ok, isTrue);
    final List<(ConnectionPath, ApiRequest)> sent = network.sentTo('/v1/validate');
    expect(counterOf(sent.last.$2), greaterThan(counterOf(sent.first.$2) + 500));
    refusals = 5;
    expect((await connection.request(const ApiRequest('POST', '/v1/validate', body: <String, Object?>{}))).errorCode, 'counter-replayed');
    expect(network.sentTo('/v1/validate'), hasLength(4));
  });

  test('should not repeat a request that the browser itself sent twice', () async {
    network.handler = serverHandler(
      rest: (ApiRequest request) => ApiResponse(409, <String, Object?>{
        'error': <String, Object?>{'code': 'counter-replayed', 'message': 'counter', 'counter': int.parse(request.headers['X-Animus-Counter']!)}
      }),
    );
    await connection.connect();
    expect((await connection.request(const ApiRequest('POST', '/v1/npcs/guard/spawn'))).errorCode, 'counter-replayed');
    expect(network.sentTo('/v1/npcs/guard/spawn'), hasLength(1));
  });

  group('pairing again', () {
    test('should open the next session at once with the new token', () async {
      network.handler = (ApiRequest request) => request.path == '/v1/capabilities' ? const ApiResponse(200, <String, Object?>{}) : serverHandler()(request);
      await connection.connect();
      connection.token = ServerToken(token: 'anm_new.secret', tokenId: 'new', scopes: const <String>['read'], expiresAt: DateTime.utc(2030));
      phases.clear();
      unawaited(connection.reconnect());
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(phases, isNot(contains(ConnectionPhase.offline)));
      expect(network.sentTo('/v1/capabilities').last.$2.headers['Authorization'], 'Bearer anm_new.secret');
      expect(waits.durations, isEmpty);
    });
  });

  group('ending the pairing', () {
    ApiResponse ends(ApiRequest request) {
      if (request.method != 'DELETE' || request.path != '/v1/token') return const ApiResponse(404, <String, Object?>{});
      // The server ends the event stream of the token it just revoked.
      network.lastStream.emit(<String, Object?>{'type': 'closing', 'reason': 'token-revoked'});
      unawaited(network.lastStream.end('token-revoked'));
      return const ApiResponse(204, null);
    }

    test('should send one uncounted DELETE /v1/token before it returns', () async {
      network.handler = serverHandler(rest: ends);
      await connection.connect();
      final Future<bool> ending = connection.endPairing();
      final ApiRequest sent = network.sentTo('/v1/token').single.$2;
      expect(sent.method, 'DELETE');
      expect(sent.keepalive, isTrue);
      expect(sent.headers['Authorization'], 'Bearer anm_tok.secret');
      expect(sent.headers.containsKey('X-Animus-Counter'), isFalse);
      expect(await ending, isTrue);
    });

    test('should go ahead of requests that wait for their turn', () async {
      network.handler = serverHandler(rest: ends);
      await connection.connect();
      network.gate = (ConnectionPath path, ApiRequest request) => request.path == '/v1/catalog' ? Completer<void>().future : Future<void>.value();
      for (int index = 0; index < maxRequestsInFlight + 2; index++) {
        unawaited(connection.request(const ApiRequest('GET', '/v1/catalog')).then((ApiResponse _) {}, onError: (Object _) {}));
      }
      await settle();
      expect(await connection.endPairing(), isTrue);
    });

    test('should wait for a server that is away', () async {
      network.handler = serverHandler(rest: ends);
      network.down.addAll(ConnectionPath.values);
      await connection.connect();
      final Future<bool> ending = connection.endPairing();
      await settle();
      expect(network.sentTo('/v1/token'), isEmpty);
      network.down.clear();
      connection.retryNow();
      expect(await ending, isTrue);
    });

    test('should send it again when the first was lost on the way', () async {
      network.handler = serverHandler(rest: ends);
      await connection.connect();
      network.down.add(ConnectionPath.direct);
      final Future<bool> ending = connection.endPairing();
      await afterPause();
      expect(await ending, isTrue);
      expect(network.sentTo('/v1/token').map(((ConnectionPath, ApiRequest) sent) => sent.$1), <ConnectionPath>[ConnectionPath.direct, ConnectionPath.relay]);
    });

    test('should be done when the server knows the token no longer', () async {
      connection = make(withToken: ServerToken(token: 'anm_old.secret', tokenId: 'old', scopes: const <String>['read'], expiresAt: DateTime.utc(2030)));
      unawaited(connection.connect());
      expect(await connection.endPairing(), isTrue);
    });

    test('should give up on a server that does not come back in time', () async {
      network.down.addAll(ConnectionPath.values);
      await connection.connect();
      final Future<bool> ending = connection.endPairing();
      await settle();
      expect(waits.release(const Duration(seconds: 30)), 1);
      expect(await ending, isFalse);
    });
  });
}
