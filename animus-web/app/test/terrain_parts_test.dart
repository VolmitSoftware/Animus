import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/logic/terrain/terrain_path.dart';
import 'package:animus_editor/parts/map/route_terrain.dart';
import 'package:animus_editor/parts/stage/live_position.dart';
import 'package:animus_editor/parts/stage/stage_terrain.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart' show Vector3;
import 'package:test/test.dart';

import '../tool/fake_server/terrain.dart';
import 'support/memory_host.dart';
import 'support/small_pack.dart';
import 'support/terrain_server.dart';

void main() {
  late MemoryHost host;
  late ModelPack pack;
  late TerrainServer server;

  setUp(() async {
    host = MemoryHost();
    host.files.files.addAll(await smallPack());
    pack = ModelPack(host.files, host.decodeImage);
    server = await TerrainServer.attach();
  });

  tearDown(() => server.detach());

  group('RouteTerrain', () {
    test('should load each tile under the map once and draw those in view', () async {
      int heard = 0;
      final RouteTerrain terrain = RouteTerrain(pack, () => heard++);
      addTearDown(terrain.dispose);
      const RouteBounds view = RouteBounds(-32, -32, 32, 32);
      final TerrainPath home = TerrainPath.point(0, 64, 0);
      expect(terrain.available, isFalse, reason: 'no world yet');
      terrain.cover('world', view, home);
      await waitFor(() => terrain.tiles(view).length == 4, 'four tiles');
      expect(heard, greaterThanOrEqualTo(4));
      expect(terrain.tiles(view).map((RouteTile tile) => (tile.x, tile.z)).toSet(), <(int, int)>{(-64, -64), (0, -64), (-64, 0), (0, 0)});
      expect(terrain.tiles(view).first.picture.rgba, hasLength(64 * 64 * 4));
      expect(terrain.tiles(const RouteBounds(70, 70, 90, 90)), isEmpty);
      final int asked = server.asked('/v1/terrain/surface');
      terrain.cover('world', const RouteBounds(-30, -30, 30, 30), home);
      await Future<void>.delayed(Duration.zero);
      expect(server.asked('/v1/terrain/surface'), asked);
    });

    test('should ask again for a tile that did not arrive', () async {
      final RouteTerrain terrain = RouteTerrain(pack, () {});
      addTearDown(terrain.dispose);
      const RouteBounds view = RouteBounds(1, 1, 63, 63);
      final TerrainPath home = TerrainPath.point(0, 64, 0);
      host.files.offline = true;
      terrain.cover('world', view, home);
      await waitFor(() => pack.failure != null, 'the failure');
      await Future<void>.delayed(Duration.zero);
      host.files.offline = false;
      await pack.retry();
      terrain.cover('world', const RouteBounds(1, 1, 62, 62), home);
      await waitFor(() => terrain.tiles(view).isNotEmpty, 'the tile');
    });

    test('should put a placed point on the ground and flag one inside it', () async {
      final RouteTerrain terrain = RouteTerrain(pack, () {});
      addTearDown(terrain.dispose);
      const RouteBounds view = RouteBounds(1, 1, 63, 63);
      terrain.cover('world', view, TerrainPath.point(0, 64, 0));
      await waitFor(() => terrain.tiles(view).isNotEmpty, 'the tile');
      final Map<String, Object?> route = <String, Object?>{
        'points': <Object?>[
          <String, Object?>{'x': 2.5, 'y': 60, 'z': 2.5},
        ],
      };
      final RouteSpec before = RouteSpec(route);
      expect(terrain.warnings(before), <(String, int), List<String>>{
        ('points', 0): <String>['Below the surface'],
      });
      final RouteNode placed = RouteSpec(terrain.placed(route, 'points', 0, 3.5, 3.5)).placed.single;
      expect((placed.x, placed.y, placed.z), (3.5, fakeSurfaceY(3, 3) + 1, 3.5));
    });

    test('should say at the start of a leg where it is too steep', () async {
      final RouteTerrain terrain = RouteTerrain(pack, () {});
      addTearDown(terrain.dispose);
      const RouteBounds view = RouteBounds(1, 1, 63, 63);
      terrain.cover('world', view, TerrainPath.point(0, 64, 0));
      await waitFor(() => terrain.tiles(view).isNotEmpty, 'the tile');
      Map<String, Object?> on(int x) => <String, Object?>{'x': x + .5, 'y': fakeSurfaceY(x, 2) + 1, 'z': 2.5};
      final RouteSpec route = RouteSpec(<String, Object?>{'loop': false, 'points': <Object?>[on(1), on(12)]});
      expect(terrain.warnings(route), <(String, int), List<String>>{
        ('points', 0): <String>['The way to point 2 climbs ${fakeSurfaceY(5, 2) - fakeSurfaceY(4, 2)} blocks at 5, 2'],
      });
    });
  });

  group('StageTerrain', () {
    test('should draw the ground of the server instead of the grass patch until it is turned off', () async {
      final StageTerrain terrain = StageTerrain(pack, () {}, radius: 8);
      addTearDown(terrain.dispose);
      expect(terrain.available, isTrue);
      terrain.show('world', const Vector3(0.5, 65, 0.5));
      expect(terrain.loading, isTrue);
      await waitFor(() => !terrain.loading, 'the terrain');
      expect(terrain.ground, isNotNull);
      expect(terrain.bounds, isNotNull);
      terrain.toggle(false);
      expect(terrain.ground, isNull);
      expect(terrain.bounds, isNull);
      expect(terrain.line(), isNull);
    });

    test('should load again by itself once a missing pack is there', () async {
      host.files.offline = true;
      final StageTerrain terrain = StageTerrain(pack, () {}, radius: 8);
      addTearDown(terrain.dispose);
      terrain.show('world', const Vector3(0.5, 65, 0.5));
      await waitFor(() => !terrain.loading, 'the failure');
      expect(terrain.result, isNull);
      expect(terrain.line(), isNull, reason: 'the stage says that the models are missing');
      host.files.offline = false;
      await pack.retry();
      await waitFor(() => terrain.result != null && !terrain.loading, 'the terrain');
    });
  });

  group('LivePosition', () {
    test('should follow where the NPC stands, and ask nothing while the page is not in front', () async {
      int heard = 0;
      final LivePosition live = LivePosition(host.page, () => heard++);
      addTearDown(live.dispose);
      server.position = <String, Object?>{'active': true, 'world': 'world', 'x': 1, 'y': 65, 'z': 2};
      live.follow('town/guard');
      await waitFor(() => live.at != null, 'the first answer');
      expect(live.at, (world: 'world', x: 1.0, y: 65.0, z: 2.0));
      expect(heard, 1);

      final int asked = server.asked('/v1/terrain/position');
      host.page.report(focused: false);
      live.wake();
      host.page.report(focused: true, hidden: true);
      live.wake();
      host.page.report(hidden: false);
      live.seen = false;
      live.wake();
      await Future<void>.delayed(Duration.zero);
      expect(server.asked('/v1/terrain/position'), asked);

      live.seen = true;
      server.position = <String, Object?>{'active': true, 'world': 'world', 'x': 4, 'y': 65, 'z': 2};
      live.wake();
      await waitFor(() => live.at?.x == 4, 'the next answer');
      live.follow(null);
      expect(live.at, isNull);
      expect(heard, 3);
    });
  });
}
