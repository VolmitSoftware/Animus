import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/long_leg.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/path_planner.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:test/test.dart';

import 'support/preview.dart';
import 'support/preview_room.dart';

/// Ground below 64 and air above it, with the blocks of a case in it.
final class _World implements VoxelWorld {
  _World(JsonMap input) : _end = asInt(input['end']) ?? 1000, _fills = <(List<int>, Voxel)>[...previewFills(input['blocks'])].reversed.toList();

  final int _end;
  final List<(List<int>, Voxel)> _fills;

  @override
  Voxel? at(int x, int y, int z) {
    if (x >= _end * 16) return null;
    for (final (List<int> at, Voxel cell) in _fills) {
      if (x >= at[0] && y >= at[1] && z >= at[2] && x <= at[3] && y <= at[4] && z <= at[5]) return cell;
    }
    return y < 64 ? Voxel.solid : Voxel.air;
  }

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) => toX < _end;
}

String _told(LegNext? next) => switch (next) {
  null => 'waits',
  LegNext.last => 'final',
  _ => next.name,
};

void main() {
  test(
    'should plan and walk a leg of any length as the plugin does',
    () => comparePreview('long-leg', (PreviewCase entry) {
      final MovementProfile profile = MovementProfile(
        modes: <PathMode>{for (final String mode in jsonStrings(entry.input['modes'])) PathMode.values.byName(mode)},
        width: entry.number('width'),
        height: entry.number('height'),
        stepHeight: entry.number('step'),
        jumpHeight: 1.25,
        maximumFall: 3,
        diagonals: true,
        climbs: entry.flag('climbs'),
        opensDoors: false,
      );
      final List<Object?> plans = <Object?>[];
      walkLeg(
        _World(entry.input),
        const Place(.5, 64, .5),
        entry.place('to'),
        profile,
        range: asDouble(entry.input['range']),
        seen: (LegPlan made, LongLeg leg, Place at) {
          final BlockRoom room = made.request.room;
          final BlockAt aim = made.request.aim;
          plans.add(<String, Object?>{
            'box': <int>[room.x, room.y, room.z, room.across, room.tall, room.deep],
            'aim': <int>[aim.x, aim.y, aim.z],
            'visits': made.request.limits.visited,
            'partial': made.request.limits.partial,
            'status': javaConstant(made.plan.status.name),
            'steps': made.plan.steps.length,
            'next': _told(made.next),
            'tries': leg.tries,
            'terrain': leg.terrainBlocks,
            'at': <double>[at.x, at.y, at.z],
          });
        },
      );
      return <String, Object?>{'plans': plans};
    }),
  );
}
