import 'package:block_stage/block_stage.dart';

/// A view without perspective.
enum StageSide {
  front('Front', 180, 0),
  side('Side', -90, 0),
  top('Top', 180, 90);

  const StageSide(this.label, this.turn, this.pitch);

  final String label;

  /// The way the viewer looks, from the way the subject does.
  final double turn;
  final double pitch;
}

/// Blocks to each side, and up.
const int _far = 16;

const int _thin = 0x33000000, _strong = 0x80000000;

/// Lines a block apart, square to [side] of a subject that looks to [facing]:
/// on the ground from above, otherwise behind it from the ground up. They
/// keep to whole blocks and cover what is [around].
List<StageLines> sideGrid(String key, StageSide side, {required double facing, required Vector3 around}) {
  final Eye eye = Eye(Vector3.zero, yaw: facing + side.turn, pitch: side.pitch);
  final Vector3 middle = Vector3(around.x.floorToDouble(), 0, around.z.floorToDouble());
  final Vector3 across = eye.right, up = eye.up;
  final Vector3 from = middle + (side == StageSide.top ? const Vector3(0, .01, 0) : eye.forward * _far.toDouble());
  final int low = side == StageSide.top ? -_far : 0;
  final List<Vector3> thin = <Vector3>[], strong = <Vector3>[];
  for (int at = -_far; at <= _far; at++) {
    (at == 0 ? strong : thin).addAll(<Vector3>[from + across * at.toDouble() + up * low.toDouble(), from + across * at.toDouble() + up * _far.toDouble()]);
    if (at < low) continue;
    (at == 0 ? strong : thin).addAll(<Vector3>[from + across * -_far.toDouble() + up * at.toDouble(), from + across * _far.toDouble() + up * at.toDouble()]);
  }
  return <StageLines>[
    StageLines(key, ends: StageLines.endsOf(thin), colour: _thin, width: 1),
    StageLines('$key/middle', ends: StageLines.endsOf(strong), colour: _strong, width: 1),
  ];
}
