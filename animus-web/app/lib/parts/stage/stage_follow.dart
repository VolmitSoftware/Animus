import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show Bounds3, Vector3;

import 'stage_controller.dart';

/// The view of a stage on which somebody walks: over the whole way when that
/// is short, else along with the walker.
final class StageFollow {
  StageFollow(this._stage);

  final StageController _stage;

  /// A way of so many blocks is in sight as a whole.
  static const double _fits = 24;

  /// A longer way in one picture is a jump, and the view is there at once.
  static const double _jump = 4;

  /// The share of a step up that is left after a tick, so it does not jolt.
  static const double _lag = 0.7;

  static const double _yaw = 160, _pitch = 30, _near = 2.5, _tall = 2, _room = 32;

  List<Vector3>? _places;
  bool? _chosen;
  bool _followed = false;
  Vector3 _feet = Vector3.zero, _at = Vector3.zero;
  double _then = 0;

  /// Whether it goes along: by choice, or for the length of the way.
  bool get follows => _chosen ?? _wide > _fits;

  set follows(bool value) {
    _chosen = value;
    _aim();
  }

  Bounds3 get _all => Bounds3.around(_places ?? const <Vector3>[Vector3.zero]);

  double get _wide {
    final Bounds3 all = _all;
    return math.max(all.max.x - all.min.x, all.max.z - all.min.z);
  }

  /// The way goes through [places], and the walker is at [feet]. The view gets
  /// to all of them and to the blocks in [land].
  void show(List<Vector3> places, Vector3 feet, {Bounds3? land}) {
    final List<Vector3>? old = _places;
    _places = places;
    _feet = feet;
    final Bounds3 all = _all;
    const Vector3 room = Vector3(_room, _room, _room);
    _stage.reach = Bounds3.around(<Vector3>[
      all.min - room,
      all.max + room,
      if (land != null) ...<Vector3>[land.min, land.max],
    ]);
    if (old == null || follows != _followed || !follows && !_same(old, places)) _aim(fresh: old == null);
  }

  static bool _same(List<Vector3> a, List<Vector3> b) => a.length == b.length && a.indexed.every(((int, Vector3) each) => each.$2 == b[each.$1]);

  void _aim({bool fresh = false}) {
    _followed = follows;
    _at = _feet;
    final Iterable<Vector3> points = _followed
        ? Bounds3(_feet - const Vector3(_near, 0, _near), _feet + const Vector3(_near, _near, _near)).corners
        : <Vector3>[
            for (final Vector3 each in _places!) ...<Vector3>[each, each + const Vector3(0, _tall, 0)],
          ];
    _stage.aim(points, yaw: _yaw, pitch: _pitch, fresh: fresh);
  }

  /// The walker is at [feet] at [ticks] of the clock of the stage.
  void go(Vector3 feet, double ticks) {
    _feet = feet;
    final double passed = math.max(0, ticks - _then);
    _then = ticks;
    if (!_followed) return;
    final Vector3 way = feet - _at;
    final double up = _stage.calm || way.length > _jump ? way.y : way.y * (1 - math.pow(_lag, passed));
    if (way.x == 0 && way.z == 0 && up.abs() < 1e-4) return;
    final Vector3 by = Vector3(way.x, up, way.z);
    _at += by;
    _stage.carry(by);
  }
}
