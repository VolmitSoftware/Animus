import 'dart:async';

import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/page_activity.dart';
import 'package:animus_editor/services/server/server_pairing.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/server_hub.dart';
import 'package:test/test.dart';

import '../tool/fake_server/identity.dart';
import 'support/fake_transport.dart';

void main() {
  late FakeNetwork network;
  late Waits waits;
  late DateTime clock;

  ServerHub hub(ServerProfileStore profiles) => ServerHub(
        profiles: profiles,
        open: (ConnectionPath path, String url, String fingerprint) => network.open(path, url),
        schemas: SharedSchemas.embedded,
        delay: waits.call,
        now: () => clock,
      );

  ServerProfileStore saved({bool withToken = true}) {
    final ServerProfileStore profiles = ServerProfileStore(local: MemoryKeyValueStore(), session: MemoryKeyValueStore());
    profiles.save(<ServerProfile>[profile]);
    if (withToken) profiles.saveToken(profile, token);
    return profiles;
  }

  setUp(() {
    network = FakeNetwork(serverHandler());
    waits = Waits();
    clock = DateTime.utc(2026, 11, 4, 12);
  });

  tearDown(() => PageActivity.hidden = false);

  test('should find the paired server of a server workspace address', () {
    final ServerHub servers = hub(saved());
    final String id = ServerHub.workspaceIdOf(profile.id);
    expect(ServerHub.isServerWorkspace(id), isTrue);
    expect(servers.serverOfWorkspace(id)?.id, profile.id);
    expect(ServerHub.isServerWorkspace('ws-1'), isFalse);
    expect(servers.serverOfWorkspace('ws-1'), isNull);
    expect(ServerHub.isServerWorkspace('server-unpaired'), isTrue);
    expect(servers.serverOfWorkspace('server-unpaired'), isNull);
  });

  test('should check a saved server with a hello and no token, connection or stream', () async {
    final ServerHub servers = hub(saved());
    servers.probeServers();
    expect(servers.status(profile.id).phase, ConnectionPhase.connecting);
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.online);
    expect(network.sent.map(((ConnectionPath, ApiRequest) sent) => sent.$2.path).toSet(), <String>{'/v1/hello'});
    expect(network.sent.every(((ConnectionPath, ApiRequest) sent) => !sent.$2.headers.containsKey('Authorization')), isTrue);
    expect(network.streams, isEmpty);
    expect(network.transports.every((FakeTransport transport) => transport.closed), isTrue);
  });

  test('should say a saved server is not reachable when no path answers', () async {
    network.down.addAll(ConnectionPath.values);
    final ServerHub servers = hub(saved());
    servers.probeServers();
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.offline);
    expect(servers.status(profile.id).probed, isTrue);
  });

  test('should say that the pairing ended for a server without a token', () async {
    final ServerHub servers = hub(saved(withToken: false));
    expect(servers.status(profile.id).phase, ConnectionPhase.needsPairing);
    servers.probeServers();
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.needsPairing);
  });

  test('should keep saying Online over a break that ends within 3 seconds', () async {
    final ServerHub servers = hub(saved());
    await servers.connect(profile.id);
    await network.lastStream.end();
    await settle();
    expect(servers.connection(profile.id).status.phase, ConnectionPhase.reconnecting);
    expect(servers.status(profile.id).phase, ConnectionPhase.online);
    expect(servers.link(profile.id).phase, ConnectionPhase.online);
    waits.release(ServerHub.settle);
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.reconnecting);
    expect(servers.link(profile.id).phase, ConnectionPhase.reconnecting);
  });

  test('should not call a server connected because a check has reached it', () async {
    final ServerHub servers = hub(saved());
    servers.probeServers();
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.online);
    expect(servers.link(profile.id).phase, ConnectionPhase.offline);
    expect(hub(saved(withToken: false)).link(profile.id).phase, ConnectionPhase.needsPairing);
  });

  test('should say Not reachable as soon as the first try after a break has failed', () async {
    final ServerHub servers = hub(saved());
    await servers.connect(profile.id);
    network.down.addAll(ConnectionPath.values);
    await network.lastStream.end();
    servers.connection(profile.id).retryNow();
    await settle();
    servers.connection(profile.id).retryNow();
    await settle();
    expect(servers.status(profile.id).phase, isNot(ConnectionPhase.online));
  });

  test('should not check a server whose live connection is up, and show that instead', () async {
    final ServerHub servers = hub(saved());
    await servers.connect(profile.id);
    final int sent = network.sent.length;
    servers.probeServers();
    await settle();
    expect(network.sent.length, sent);
    expect(servers.status(profile.id).probed, isFalse);
    expect(servers.status(profile.id).path, ConnectionPath.direct);
  });

  test('should take the name the server reports', () async {
    network.handler = (ApiRequest request) async {
      final ApiResponse answer = await serverHandler()(request);
      if (request.path != '/v1/hello') return answer;
      return ApiResponse(answer.status, <String, Object?>{...answer.body! as Map<String, Object?>, 'serverName': 'Harbor Town'}, headers: answer.headers);
    };
    final ServerHub servers = hub(saved());
    servers.probeServers();
    await settle();
    expect(servers.server(profile.id)!.name, 'Harbor Town');
  });

  test('should give up on a path that never opens and say not reachable', () async {
    final Stopwatch watch = Stopwatch()..start();
    final (ConnectionPath, String?)? found = await probeServer(
      profile,
      (ConnectionPath path, String url) => Completer<ServerTransport>().future,
      timeout: const Duration(milliseconds: 50),
    );
    expect(found, isNull);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)), reason: 'each path waits only for the open timeout');
  });

  test('should reconnect at once on a browser wake instead of waiting out the long backoff', () async {
    PageActivity.hidden = true;
    network.down.addAll(ConnectionPath.values);
    final ServerHub servers = hub(saved());
    await servers.connect(profile.id);
    clock = clock.add(const Duration(minutes: 2));
    expect(waits.release(const Duration(seconds: 1)), 1);
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.reconnecting);
    expect(waits.durations, contains(const Duration(seconds: 30)), reason: 'two minutes down in a hidden tab');
    network.down.clear();
    PageActivity.hidden = false;
    servers.wake();
    await settle();
    expect(servers.status(profile.id).phase, ConnectionPhase.online);
    expect(waits.durations, contains(const Duration(seconds: 30)), reason: 'online without that wait');
  });

  group('the token', () {
    test('should be saved with the end that the server moved', () async {
      final ServerProfileStore profiles = saved();
      network.openExpiresAt = DateTime.utc(2030, 3, 4);
      await hub(profiles).connect(profile.id);
      expect(profiles.token(profile)!.expiresAt, DateTime.utc(2030, 3, 4));
    });

    test('should not be put over the newer one of another tab', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      servers.connection(profile.id);
      profiles.saveToken(profile, ServerToken(token: 'anm_new.secret', tokenId: 'new', scopes: const <String>['read'], expiresAt: DateTime.utc(2030)));
      await servers.connection(profile.id).connect();
      expect(profiles.token(profile)!.tokenId, 'new');
    });

    test('should not take the newer one with it when it ends, and connect with that', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      network.handler = (ApiRequest request) => request.path == '/v1/capabilities' ? const ApiResponse(200, <String, Object?>{}) : serverHandler()(request);
      profiles.saveToken(profile, ServerToken(token: 'anm_new.secret', tokenId: 'new', scopes: const <String>['read'], expiresAt: DateTime.utc(2030)));
      await network.lastStream.end('token-revoked');
      await settle();
      expect(profiles.token(profile)!.tokenId, 'new');
      expect(servers.connection(profile.id).token!.tokenId, 'new');
      expect(servers.status(profile.id).phase, ConnectionPhase.online);
    });

    test('should be taken from another tab that paired again', () async {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      final ServerProfile kept = profile.copyWith(remember: true);
      final ServerProfileStore profiles = ServerProfileStore(local: local, session: MemoryKeyValueStore())
        ..save(<ServerProfile>[kept])
        ..saveToken(kept, ServerToken(token: 'anm_old.secret', tokenId: 'old', scopes: const <String>['read'], expiresAt: DateTime.utc(2030)));
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      expect(servers.status(profile.id).phase, ConnectionPhase.needsPairing);
      expect(profiles.token(kept), isNull);
      ServerProfileStore(local: local, session: MemoryKeyValueStore()).saveToken(kept, token);
      local.writeFromOtherTab(ServerProfileStore.tokenKey(profile.id), local.read(ServerProfileStore.tokenKey(profile.id)));
      await settle();
      expect(servers.status(profile.id).phase, ConnectionPhase.online);
    });
  });

  group('pairing', () {
    String link({List<String>? folders}) => pairingCode(
          directUrl: 'http://127.0.0.1:9800',
          relayUrl: 'ws://127.0.0.1:9797',
          fingerprint: fakeFingerprint,
          serverKey: fakeServerKey,
          tokenId: 'tok_new_1',
          secret: 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
          expiresAt: DateTime.utc(2030),
          scopes: const <String>['read', 'spawn'],
          folders: folders,
          label: 'Laptop link',
          serverName: 'Harbor Town',
        );

    void answers({List<String>? folders}) => network.handler = (ApiRequest request) => switch (request.path) {
          '/v1/pair' => pairAnswer(token: 'anm_new.secret', tokenId: 'new', scopes: const <String>['read', 'spawn'], folders: folders),
          '/v1/capabilities' => const ApiResponse(200, <String, Object?>{}),
          '/v1/token' => const ApiResponse(204, null),
          _ => serverHandler()(request),
        };

    test('should keep what the pairing allows and how it was made', () async {
      answers(folders: <String>['harbor']);
      final ServerProfileStore profiles = ServerProfileStore(local: MemoryKeyValueStore(), session: MemoryKeyValueStore());
      final ServerHub servers = hub(profiles);
      final String id = await servers.pair(link(folders: <String>['harbor']), remember: true, client: 'Chrome on macOS');
      final ServerProfile kept = profiles.load().single;
      expect(kept.name, 'Harbor Town');
      expect(kept.label, 'Laptop link');
      expect(kept.client, 'Chrome on macOS');
      expect(kept.scopes, <String>['read', 'spawn']);
      expect(kept.folders, <String>['harbor']);
      expect(profiles.token(kept)!.tokenId, 'new');
      await settle();
      expect(servers.status(id).phase, ConnectionPhase.online);
    });

    test('should go on with the same connection, the new token and the new address, and end the old pairing', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      final Object before = servers.connection(profile.id);
      final List<ConnectionPhase> heard = <ConnectionPhase>[];
      servers.connection(profile.id).statuses.listen((ConnectionStatus status) => heard.add(status.phase));
      answers();
      await servers.pair(link(), remember: false);
      await settle();
      expect(servers.connection(profile.id), same(before));
      expect(servers.connection(profile.id).profile.directUrl, 'http://127.0.0.1:9800');
      expect(servers.status(profile.id).phase, ConnectionPhase.online);
      expect(heard, isNot(contains(ConnectionPhase.offline)));
      expect(network.sentTo('/v1/token').single.$2.headers['Authorization'], 'Bearer anm_tok.secret');
      expect(profiles.token(profile)!.tokenId, 'new');
      expect(profiles.leaving(), isEmpty);
    });
  });

  group('forgetting a server', () {
    List<ApiRequest> deletes() => <ApiRequest>[
          for (final (ConnectionPath _, ApiRequest request) in network.sent)
            if (request.method == 'DELETE') request,
        ];

    setUp(() => network.handler = serverHandler(rest: (ApiRequest request) {
          if (request.method != 'DELETE' || request.path != '/v1/token') return const ApiResponse(404, <String, Object?>{});
          unawaited(network.lastStream.end('token-revoked'));
          return const ApiResponse(204, null);
        }));

    test('should take it out here at once and leave its pairing for now', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      final ForgottenServer forgotten = servers.forget(profile.id)!;
      expect(servers.servers, isEmpty);
      expect(profiles.load(), isEmpty);
      expect(profiles.token(profile), isNull);
      await settle();
      expect(deletes(), isEmpty);
      expect(forgotten.token!.tokenId, 'tok');
    });

    test('should send the last word before the page is gone', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      final ForgottenServer forgotten = servers.forget(profile.id)!;
      final Future<void> ending = servers.end(forgotten);
      expect(deletes().single.path, '/v1/token');
      expect(deletes().single.headers['Authorization'], 'Bearer anm_tok.secret');
      expect(profiles.leaving(), hasLength(1), reason: 'no answer yet');
      await ending;
      expect(profiles.leaving(), isEmpty);
    });

    test('should open a connection for the last word when there was none', () async {
      final ServerHub servers = hub(saved());
      final ForgottenServer forgotten = servers.forget(profile.id)!;
      await settle();
      final Future<void> ending = servers.end(forgotten);
      expect(deletes(), hasLength(1));
      await ending;
    });

    test('should bring it back with its token and its open connection', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      final Object connection = servers.connection(profile.id);
      servers.restore(servers.forget(profile.id)!);
      expect(servers.servers.single.name, 'Town');
      expect(profiles.token(profile)!.tokenId, 'tok');
      expect(servers.connection(profile.id), same(connection));
      expect(servers.status(profile.id).phase, ConnectionPhase.online);
      await settle();
      expect(deletes(), isEmpty);
    });

    test('should leave a server that was paired again meanwhile as it is', () async {
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      await servers.connect(profile.id);
      final ForgottenServer forgotten = servers.forget(profile.id)!;
      network.handler = (ApiRequest request) => switch (request.path) {
            '/v1/pair' => pairAnswer(token: 'anm_new.secret', tokenId: 'new'),
            '/v1/capabilities' => const ApiResponse(200, <String, Object?>{}),
            '/v1/token' => const ApiResponse(204, null),
            _ => serverHandler()(request),
          };
      await servers.pair(
          pairingCode(
            directUrl: 'http://127.0.0.1:9797',
            fingerprint: fakeFingerprint,
            serverKey: fakeServerKey,
            tokenId: 'tok_new_1',
            secret: 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
            expiresAt: DateTime.utc(2030),
            scopes: const <String>['read'],
          ),
          remember: false);
      servers.restore(forgotten);
      await settle();
      expect(profiles.token(profile)!.tokenId, 'new');
      expect(deletes().single.headers['Authorization'], 'Bearer anm_tok.secret');
    });

    test('should end the pairing later when the server does not answer now', () async {
      network.down.addAll(ConnectionPath.values);
      final ServerProfileStore profiles = saved();
      final ServerHub servers = hub(profiles);
      final ForgottenServer forgotten = servers.forget(profile.id)!;
      await settle();
      final Future<void> ending = servers.end(forgotten);
      await settle();
      waits.release(const Duration(seconds: 30));
      await ending;
      expect(profiles.leaving().single.$2.tokenId, 'tok');
      network.down.clear();
      await hub(profiles).endLeft();
      expect(deletes(), hasLength(1));
      expect(profiles.leaving(), isEmpty);
    });

    test('should drop a left pairing that has ended by itself', () async {
      final ServerProfileStore profiles = ServerProfileStore(local: MemoryKeyValueStore(), session: MemoryKeyValueStore())..keepLeaving(profile, token);
      clock = DateTime.utc(2031);
      await hub(profiles).endLeft();
      expect(profiles.leaving(), isEmpty);
      expect(network.opened, isEmpty);
    });

    test('should send nothing for a server whose pairing had ended', () async {
      final ServerHub servers = hub(saved(withToken: false));
      await servers.end(servers.forget(profile.id)!);
      expect(network.opened, isEmpty);
    });
  });
}
