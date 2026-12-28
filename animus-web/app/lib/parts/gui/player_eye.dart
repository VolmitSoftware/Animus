import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

/// The view of a player who stands at the origin. Once somebody turns the
/// stage it glides out to the view around it, and back in with a reset.
final class PlayerEye implements CameraRig {
  PlayerEye(this._around);

  /// Over the feet, and the field of view the game opens with.
  static const double height = 1.62, fieldOfView = 70;

  /// The widest that still looks like a view and not like a lens, across the
  /// shorter side of the picture.
  static const double _widest = 110;
  static const double _air = 1.08, _seconds = .35;

  /// The view around the subject.
  final OrbitRig _around;

  /// A little off the origin: a corner of the ground exactly beside the eye is
  /// clipped wrong by some drivers.
  static const Vector3 _place = Vector3(0, height, .001);

  Eye _own = const Eye(_place);

  /// 0 in the eye, 1 out at [_around].
  double _out = 0;
  bool leaves = false, calm = false;

  /// Whether it is the player who looks.
  bool get isIn => _out == 0 && !leaves;
  bool get isOut => _out == 1 && leaves;

  /// Looks at [target] so that all of [points] fit in a picture [aspect] times
  /// as wide as high.
  void aim(Vector3 target, Iterable<Vector3> points, double aspect) {
    final Eye still = Eye.towards(_own.place, target, fieldOfView: fieldOfView);
    double slope = math.tan(fieldOfView * degree / 2);
    for (final Vector3 point in points) {
      final Vector3 way = point - still.place;
      final double depth = way.dot(still.forward);
      if (depth < .2) continue;
      slope = math.max(slope, math.max(way.dot(still.up).abs(), way.dot(still.right).abs() / aspect) / depth * _air);
    }
    final double most = math.tan(_widest * degree / 2) / math.min(1, aspect);
    _own = Eye(still.place, yaw: still.yaw, pitch: still.pitch, fieldOfView: 2 * math.atan(math.min(most, slope)) / degree);
  }

  @override
  Eye get eye {
    if (_out == 0) return _own;
    final Eye far = _around.eye;
    final double share = _out * _out * (3 - 2 * _out);
    double mixed(double from, double to) => from + (to - from) * share;
    return Eye(
      _own.place + (far.place - _own.place) * share,
      yaw: _own.yaw + ((far.yaw - _own.yaw + 540) % 360 - 180) * share,
      pitch: mixed(_own.pitch, far.pitch),
      fieldOfView: mixed(_own.fieldOfView, far.fieldOfView),
      near: math.min(_own.near, far.near),
      shiftX: far.shiftX * share,
      shiftY: far.shiftY * share,
    );
  }

  @override
  bool get rests => _out == (leaves ? 1 : 0) && _around.rests;

  @override
  void advance(double seconds) {
    _around.advance(seconds);
    _out = calm ? (leaves ? 1 : 0) : (_out + (leaves ? seconds : -seconds) / _seconds).clamp(0, 1).toDouble();
  }
}
