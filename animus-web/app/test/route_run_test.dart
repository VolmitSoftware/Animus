import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/route_run.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:animus_editor/logic/recording/recording_model.dart';
import 'package:animus_editor/mc/npc/npc_look.dart' show NpcPose;
import 'package:test/test.dart';

JsonMap _point(num x, num z, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'x': x, 'y': 64, 'z': z, ...more};

JsonMap _route(List<JsonMap> points, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'waitTicks': 10, 'speed': 4, 'points': points, ...more};

/// A floor under height 64 with walls where [solid] says so.
final class _Land implements VoxelWorld {
  _Land(this.solid);

  final bool Function(int x, int y, int z) solid;

  static final Voxel _stone = Voxel.of('minecraft:stone', const <VoxelBox>[(minX: 0, minY: 0, minZ: 0, maxX: 1, maxY: 1, maxZ: 1)]);

  @override
  Voxel? at(int x, int y, int z) => y < 64 || solid(x, y, z) ? _stone : Voxel.air;

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) => fromX >= -4 && fromZ >= -4 && toX <= 4 && toZ <= 4;
}

RouteRun _run(JsonMap route, {JsonMap npc = const <String, Object?>{}, Place from = const Place(0, 64, 0), VoxelWorld? land, int seed = 1, int until = 4000}) => RouteRun(
  route,
  npc: npc,
  from: from,
  land: land,
  seed: seed,
  recording: (String id) => id == 'wave' ? _wave : null,
)..plan(until: until);

final Recording _wave = Recording.parse(<String, Object?>{
  'origin': <String, Object?>{'x': 10, 'y': 64, 'z': 0, 'yaw': 90, 'pitch': 0},
  'durationTicks': 20,
  'frames': <Object?>[
    <num>[0, 0, 0, 0, 90, 0, 1],
    <num>[20, 0, 0, 2, 0, 10, 3],
  ],
  'events': <Object?>[
    <String, Object?>{'tick': 5, 'type': 'swing'},
    <String, Object?>{'tick': 6, 'type': 'equipment', 'slot': 'main_hand', 'item': <String, Object?>{'id': 'minecraft:torch'}},
  ],
})!;

const JsonMap _stuck = <String, Object?>{
  'movement': <String, Object?>{'stuck': <String, Object?>{'afterTicks': 100}},
};

void main() {
  test('should wait, walk at its speed and end at the last point', () {
    final RouteRun run = _run(_route(<JsonMap>[_point(4, 0), _point(4, 6, <String, Object?>{'waitTicks': 30})]));
    expect(run.arrivals, <({int tick, int arrival})>[(tick: 10 + 20, arrival: 0), (tick: 30 + 10 + 30, arrival: 1)]);
    expect((run.over, run.halted, run.back, run.length), (true, false, null, 70));
    expect(run.placeAt(10), const Place(0, 64, 0));
    expect(run.placeAt(15.5).x, closeTo(5.5 * .2, 1e-9));
    expect(run.at(28, mob: false).bodyYaw, closeTo(-90, 1));
    expect(run.at(70, mob: false).place, const Place(4, 64, 6));
    expect(run.stretchAt(5)?.kind, StretchKind.waits);
    expect(run.stretchAt(12)?.kind, StretchKind.walks);
    expect(run.stretchAt(70), isNull);
  });

  test('should close a round where it stands as before, and go on past its end without a break', () {
    final RouteRun run = _run(_route(<JsonMap>[_point(4, 0), _point(4, 4), _point(0, 4)], <String, Object?>{'loop': true}));
    final int back = run.back!, length = run.length!;
    expect(back, run.arrivals.first.tick);
    expect(run.arrivals.map((({int tick, int arrival}) each) => each.arrival), <int>[0, 1, 2, 0]);
    for (int tick = 1; tick < 60; tick++) {
      expect(run.placeAt(length + tick + .5).distance(run.placeAt(back + tick + .5)), closeTo(0, 1e-9));
      final double turn = wrapDegrees(run.at(length + tick + 1, mob: false).bodyYaw - run.at(length + tick + 0.0, mob: false).bodyYaw);
      expect(turn.abs(), lessThan(45), reason: 'tick $tick');
    }
    expect(run.at(length + 1, mob: false).bodyYaw, closeTo(run.at(length + 0.0, mob: false).bodyYaw, 1), reason: 'it stands');
  });

  test('should go there and back', () {
    final RouteRun run = _run(_route(<JsonMap>[_point(4, 0), _point(4, 4), _point(0, 4)], <String, Object?>{'order': 'pingpong'}));
    expect(run.arrivals.map((({int tick, int arrival}) each) => each.arrival), <int>[0, 1, 2, 1, 0]);
    expect(run.back, run.arrivals.first.tick);
  });

  test('should never close a round that chance leads', () {
    for (final JsonMap more in <JsonMap>[
      <String, Object?>{'order': 'random'},
      <String, Object?>{'order': 'wander'},
      <String, Object?>{'loop': true, 'jitter': 2},
    ]) {
      final JsonMap route = _route(<JsonMap>[_point(4, 0), _point(4, 4), _point(0, 4)], more);
      final RouteRun run = _run(route), same = _run(route), other = _run(route, seed: 2);
      expect((run.over, run.length, run.rolls), (false, null, true));
      expect(run.known, greaterThan(3999));
      expect(run.placeAt(3000), same.placeAt(3000));
      expect(run.placeAt(3000), isNot(other.placeAt(3000)));
      expect(run.placeAt(3000).y, 64);
    }
  });

  test('should move at once where a point teleports it', () {
    final RouteRun run = _run(
      _route(<JsonMap>[
        _point(4, 0, <String, Object?>{'teleport': <String, Object?>{'x': 40, 'y': 70, 'z': 0, 'yaw': 180}}),
        _point(44, 0),
      ]),
    );
    expect(run.placeAt(29.9).x, lessThan(4));
    expect(run.placeAt(30), const Place(40, 70, 0));
    expect(run.at(30, mob: false).headYaw.abs(), closeTo(180, 1e-6));
  });

  group('over blocks', () {
    bool wall(int x, int y, int z) => y < 67 && x == 6;
    final JsonMap route = _route(<JsonMap>[_point(3.5, 0.5), _point(9.5, 0.5), _point(3.5, 4.5)]);
    const Place from = Place(0.5, 64, 0.5);

    test('should go around what stands in the way', () {
      final RouteRun run = _run(route, from: from, land: _Land((int x, int y, int z) => wall(x, y, z) && z < 4));
      expect(run.blocked, isEmpty);
      expect(run.arrivals.length, 3);
      expect(<double>[for (int tick = 0; tick <= run.length!; tick++) run.placeAt(tick.toDouble()).z].reduce((double a, double b) => a > b ? a : b), greaterThan(3.9));
    });

    test('should halt before a point nobody reaches', () {
      final RouteRun run = _run(route, from: from, land: _Land(wall));
      expect((run.over, run.halted, run.arrivals.length), (true, true, 1));
      expect((run.blocked.single.arrival, run.blocked.single.jumped), (1, false));
    });

    test('should be moved to it when the NPC teleports as soon as it is stuck', () {
      final RouteRun run = _run(route, npc: _stuck, from: from, land: _Land(wall));
      expect(run.blocked.first.jumped, isTrue);
      expect(run.arrivals.length, 3);
      expect(run.placeAt(run.arrivals[1].tick.toDouble()), const Place(9.5, 64, 0.5));
    });

    test('should try the exact point when nobody reaches the one beside it', () {
      final JsonMap near = _route(<JsonMap>[_point(3.5, 0.5, <String, Object?>{'jitter': 3})]);
      final _Land corridor = _Land((int x, int y, int z) => y < 67 && !(z == 0 && x < 4 && x >= 0));
      final List<RouteRun> runs = <RouteRun>[for (int seed = 0; seed < 12; seed++) _run(near, from: from, land: corridor, seed: seed)];
      expect(runs.expand((RouteRun each) => each.blocked), isEmpty);
      expect(runs.where((RouteRun each) => each.placeAt(each.length!.toDouble()) == const Place(3.5, 64, 0.5)).length, greaterThan(3));
    });

    test('should go straight where no blocks are known', () {
      final RouteRun run = _run(_route(<JsonMap>[_point(400.5, 0.5)]), from: const Place(390.5, 64, 0.5), land: _Land(wall));
      expect(run.length, 10 + 50);
    });
  });

  test('should count a long wait as being stuck, as the server does', () {
    final RouteRun run = _run(_route(<JsonMap>[_point(4, 0), _point(4, 40, <String, Object?>{'waitTicks': 0})], <String, Object?>{'waitTicks': 101}), npc: _stuck);
    expect(run.arrivals.first.tick, 101);
    expect(run.placeAt(100.5), const Place(0, 64, 0));
    expect(run.placeAt(101), const Place(4, 64, 0));
  });

  test('should walk to the first frame of a recording, play it, and go on from its end', () {
    final JsonMap route = _route(<JsonMap>[
      <String, Object?>{'recording': 'wave'},
      _point(10, 6),
    ]);
    final RouteRun run = _run(route);
    // Ten blocks at the four a second of such a walk.
    expect(run.stretches.map((RouteStretch each) => (each.kind, each.from, each.to)), <(StretchKind, int, int)>[
      (StretchKind.waits, 0, 10),
      (StretchKind.walks, 10, 60),
      (StretchKind.plays, 60, 80),
      (StretchKind.waits, 80, 90),
      (StretchKind.walks, 90, 110),
    ]);
    expect(run.at(66, mob: false).swing, isNotNull);
    expect(run.wornAt(65), isEmpty);
    expect(run.wornAt(66)['main_hand'], <String, Object?>{'id': 'minecraft:torch'});
    expect(run.placeAt(80), const Place(10, 64, 2));
    expect(run.wayTo(0), 10);
  });

  test('should halt at a recording that is not there', () {
    final RouteRun run = _run(_route(<JsonMap>[<String, Object?>{'recording': 'gone'}, _point(1, 1)]));
    expect((run.halted, run.blocked.single.missing), (true, 'gone'));
  });

  test('should take the pose, the gait and the speed of its style', () {
    RouteRun styled(String style, {String type = 'minecraft:player'}) =>
        _run(_route(<JsonMap>[_point(6, 0)], <String, Object?>{'style': style}), npc: <String, Object?>{'type': type});
    final RouteRun sneaks = styled('sneak'), runs = styled('sprint', type: 'minecraft:villager');
    expect(sneaks.length, 10 + 100);
    expect(sneaks.at(50, mob: false).pose, NpcPose.sneaking);
    expect(sneaks.at(110, mob: false).pose, NpcPose.standing);
    expect(runs.at(20, mob: true).gait, Gait.sprinting);
    expect(runs.length, lessThan(10 + 30));
  });

  test('should stand as long as somebody stops it, then go on', () {
    final RouteRun run = _run(_route(<JsonMap>[_point(8, 0)]));
    final Place at = run.placeAt(20);
    expect(run.at(20, mob: false).walkSpeed, greaterThan(.5));
    run.hold(20, 40);
    expect(run.placeAt(60), at);
    expect(run.at(55, mob: false).walkSpeed, lessThan(.01));
    expect((run.heldAt(55), run.heldAt(61)), (true, false));
    expect(run.placeAt(65).x, closeTo(at.x + 1, 1e-9));
    run.release();
    expect(run.placeAt(25).x, closeTo(at.x + 1, 1e-9));
  });
}
