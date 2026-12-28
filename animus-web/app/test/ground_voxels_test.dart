import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/resting.dart';
import 'package:animus_editor/mc/terrain/ground_voxels.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

final class _Stairs implements BlockVolume {
  const _Stairs();

  /// Stairs that open to the south, on stone.
  @override
  StageBlock? blockAt(int x, int y, int z) => switch (y) {
        < 0 => const StageBlock.solid(<BlockQuad>[]),
        0 when x == 0 && z == 0 => const StageBlock(
            quads: <BlockQuad>[],
            boxes: <Bounds3>[Bounds3(Vector3.zero, Vector3(1, 0.5, 1)), Bounds3(Vector3(0, 0.5, 0), Vector3(1, 1, 0.5))],
          ),
        _ => null,
      };
}

void main() {
  test('A body sits on the step of a stair and looks out', () {
    final Ground land = Ground(blocks: const _Stairs(), box: const BlockBox(-2, -2, -2, 3, 3, 3));
    final RestSeat seat = restSeat(const Place(0.5, 0.5, 0.5), voxelsOf(land));
    expect(seat.at.y, closeTo(0.525, 1e-9));
    expect(seat.at.z, closeTo(0.623, 1e-9));
    expect(seat.yaw, closeTo(0, 1e-9));
    expect(voxelsOf(land)(9, 0, 0), isNull, reason: 'nothing is known there');
  });
}
