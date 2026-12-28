import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_terrain.dart';
import 'package:animus_editor/logic/motion/maneuver.dart';
import 'package:animus_editor/logic/motion/motion_check.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/path_planner.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:test/test.dart';

import 'support/preview.dart';
import 'support/preview_room.dart';

Object? _plan(PreviewCase entry) {
  final JsonMap body = asMap(entry.input['profile']);
  final MovementProfile profile = MovementProfile(
    modes: <PathMode>{for (final String mode in jsonStrings(body['modes'])) PathMode.values.byName(mode)},
    width: asDouble(body['width'])!,
    height: asDouble(body['height'])!,
    stepHeight: asDouble(body['step'])!,
    jumpHeight: asDouble(body['jump'])!,
    maximumFall: asInt(body['fall'])!,
    diagonals: body['diagonals'] == true,
    climbs: body['climbs'] == true,
    opensDoors: body['doors'] == true,
  );
  final List<int> limits = <int>[for (final Object? limit in asList(entry.input['limits'])) asInt(limit)!];
  final Place from = entry.place('from'), to = entry.place('to');
  final PathPlan plan = planPath(
    PreviewRoom(entry.input['blocks'], missing: entry.flag('missing')),
    blockAt(from),
    blockAt(to),
    profile,
    limits: PathLimits(visited: limits[0], frontier: limits[1], length: limits[2], partial: entry.flag('partial')),
  );
  final List<Object?> moves = <Object?>[];
  if (plan.steps.isNotEmpty) {
    final PathWalk walk = PathWalk(from, plan.steps, to, profile);
    WalkPoint at = walk.start;
    for (int tick = 0; tick < 400; tick++) {
      final WalkPoint? next = walk.next(at, entry.number('pace'));
      if (next == null) break;
      at = next;
      moves.add(<Object?>[at.place.x, at.place.y, at.place.z, javaConstant(at.medium.name), at.onGround ? 1 : 0]);
    }
  }
  return <String, Object?>{
    'status': javaConstant(plan.status.name),
    'visited': plan.visited,
    'path': <Object?>[
      for (final PathStep step in plan.steps) <Object?>[step.block.x, step.block.y, step.block.z, step.y, step.peak, step.motion.name, step.swimming ? 1 : 0],
    ],
    'moves': moves,
  };
}

String _moved(MotionStatus status) => switch (status) {
  MotionStatus.unknown => 'unavailable_terrain',
  MotionStatus.unsupported => 'unsupported_geometry',
  MotionStatus.tooLarge => 'budget_exhausted',
  _ => javaConstant(status.name),
};

List<Object?> _rested(BodyTerrain body, bool footing, Place at, double climb, double drop, bool hazards) {
  final Rest rest = footing ? body.footing(at.x, at.z, at.y.floor()) : body.rest(at.x, at.z, at.y, climb: climb, drop: drop, hazards: hazards);
  final String kind = switch (rest.kind) {
    RestKind.unknown => 'unavailable',
    RestKind.tooLarge => 'budget',
    _ => javaConstant(rest.kind.name),
  };
  return <Object?>[kind, rest.feet];
}

Object? _answer(PreviewCase entry) {
  switch (entry.input['do']) {
    case 'plan':
      return _plan(entry);
    case 'ahead':
      final PathPlan plan = PathPlan(
        PathStatus.found,
        steps: <PathStep>[
          for (final Object? point in asList(entry.input['path'])) PathStep(blockAt(placeOf(point)!), placeOf(point)!.y, placeOf(point)!.y, PathMotion.walk),
        ],
      );
      return <String, Object?>{'from': plan.steps.length - plan.ahead(entry.place('at')).length};
    case 'moves':
      final PreviewRoom room = PreviewRoom(entry.input['blocks'], missing: entry.flag('missing'));
      return <String, Object?>{
        'found': <String>[
          for (final Object? move in asList(entry.input['moves']))
            switch (move) {
              [final Object from, final Object to, final num width, final num height, final String medium, final bool support] => _moved(
                checkMotion(
                  placeOf(from)!,
                  placeOf(to)!,
                  width.toDouble(),
                  height.toDouble(),
                  MotionMedium.values.singleWhere((MotionMedium one) => javaConstant(one.name) == medium),
                  room.at,
                  support: support,
                ),
              ),
              _ => throw FormatException('No move: $move'),
            },
        ],
      };
    case 'rests':
      final PreviewRoom room = PreviewRoom(entry.input['blocks'], missing: entry.flag('missing'));
      return <String, Object?>{
        'found': <Object?>[
          for (final Object? rest in asList(entry.input['rests']))
            switch (rest) {
              [final String kind, final Object at, final num width, final num height, final bool swims, final num climb, final num drop, final bool hazards] =>
                _rested(
                  BodyTerrain(width: width.toDouble(), height: height.toDouble(), swims: swims, read: room.at),
                  kind == 'footing',
                  placeOf(at)!,
                  climb.toDouble(),
                  drop.toDouble(),
                  hazards,
                ),
              _ => throw FormatException('No place of rest: $rest'),
            },
        ],
      };
    default:
      final PathMode mode = PathMode.values.byName(entry.input['mode']! as String);
      if (mode == PathMode.fly) return <String, Object?>{'to': placeJson(entry.place('goal'))};
      final BodyTerrain body = BodyTerrain(width: .6, height: 1.8, swims: mode == PathMode.swim, read: PreviewRoom(entry.input['blocks']).at);
      return <String, Object?>{'to': placeJson(body.stuckTarget(entry.place('goal')))};
  }
}

void main() {
  test('should find the way and take the steps of the plugin', () => comparePreview('path', _answer));

  test('should walk straight where no blocks are known', () {
    final PathWalk walk = PathWalk.straight(const Place(0, 64, 0), const Place(4, 64, 0));
    expect(walk.length, 4);
    WalkPoint at = walk.start;
    int ticks = 0;
    for (WalkPoint? next = walk.next(at, .3); next != null; next = walk.next(at, .3)) {
      at = next;
      ticks++;
    }
    expect((at.place, ticks), (const Place(4, 64, 0), 14));
  });

  test('should shape an open door against its hinge', () {
    expect(Voxel.opening('iron_door'), isNull);
    expect(Voxel.opening('spruce_fence_gate'), VoxelOpening.gate);
    expect(Voxel.openShape(VoxelOpening.gate, 'north'), isEmpty);
    expect(Voxel.openShape(VoxelOpening.door, 'north').single.maxX, 0.1875);
    expect(Voxel.openShape(VoxelOpening.door, 'north', rightHinge: true).single.minX, 1 - 0.1875);
    expect(Voxel.openShape(VoxelOpening.door, 'west').single.minZ, 1 - 0.1875);
    expect(Voxel.openShape(VoxelOpening.trapdoor, 'south').single.maxZ, 0.1875);
  });

  test('should refuse a body and a move too large to check', () {
    MotionStatus check(Place to, double width) => checkMotion(Place.zero, to, width, 1.8, MotionMedium.ground, (int x, int y, int z) => Voxel.air);
    expect(check(const Place(3, 0, 0), .6), MotionStatus.unsupported);
    expect(check(Place.zero, 5), MotionStatus.unsupported);
  });
}
