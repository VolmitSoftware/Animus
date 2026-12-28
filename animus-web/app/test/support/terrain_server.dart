import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/services/terrain/terrain_link.dart';

import '../../tool/fake_server/protocol.dart';
import '../../tool/fake_server/terrain.dart';
import 'fake_transport.dart';
import 'memory_terrain_cache.dart';

const List<FakeReach> _anchors = <FakeReach>[(world: 'world', ax: 0.5, az: 0.5, bx: 0.5, bz: 0.5)];

/// A paired server that shares the terrain of the generated fixture world,
/// attached as the server of the open workspace.
class TerrainServer {
  TerrainServer._(this.network, this.connection);

  /// [before] changes what it answers before the page hears of it.
  static Future<TerrainServer> attach({List<String> scopes = const <String>['read', 'terrain'], void Function(TerrainServer server)? before}) async {
    final FakeNetwork network = FakeNetwork(serverHandler());
    late final TerrainServer server;
    final FakeHandler known = network.handler;
    network.handler = (ApiRequest request) async => switch (request.path) {
          '/v1/capabilities' => const ApiResponse(200, <String, Object?>{
              'features': <String, Object?>{
                'terrain': <String, Object?>{'available': true},
              },
            }),
          final String path when path.startsWith('/v1/terrain/position') => ApiResponse(200, server.position),
          final String path when path.startsWith('/v1/terrain/surface') => server._answer(fakeTerrainSurface, request),
          final String path when path.startsWith('/v1/terrain/blocks') => server._answer(fakeTerrainBlocks, request),
          _ => await known(request),
        };
    final ServerConnection connection = ServerConnection(
      profile: profile,
      token: ServerToken(token: 'anm_tok.secret', tokenId: 'tok', scopes: scopes, expiresAt: DateTime.utc(2030)),
      open: network.open,
    );
    server = TerrainServer._(network, connection);
    await connection.connect();
    before?.call(server);
    TerrainLink.attach(profile.id, connection, cache: MemoryTerrainCache());
    return server;
  }

  final FakeNetwork network;
  final ServerConnection connection;

  /// The answer about a live NPC.
  Map<String, Object?> position = const <String, Object?>{'active': false};

  ApiResponse _answer(FakeResponse Function(FakeRequest request, List<FakeReach> anchors) read, ApiRequest request) {
    final FakeResponse answer = read(FakeRequest(transport: Transport.direct, method: 'GET', target: request.path, headers: request.headers), _anchors);
    return ApiResponse(answer.status, answer.body, headers: answer.headers);
  }

  int asked(String path) => network.sent.where(((ConnectionPath, ApiRequest) sent) => sent.$2.path.startsWith(path)).length;

  Future<void> detach() async {
    TerrainLink.detach();
    await connection.dispose();
  }
}

/// Lets futures and short timers run until [done], for two seconds at most.
Future<void> waitFor(bool Function() done, String what) async {
  final Stopwatch clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 2)) throw StateError('Waited in vain for $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
