import '../../motion/place.dart';
import '../../motion/walk_state.dart';
import '../gui_json.dart';
import '../menu_layout.dart';

/// The player who has a floating menu open and walks away from it, one stretch
/// after the other, and what the menu does about it (`MenuSession.tick`).
final class MenuWalk {
  /// Blocks of one stretch, and how far a player walks in a tick.
  static const double stretch = 2, _pace = 4.317 / 20;

  /// A player who may not leave is put back beyond this, squared.
  static const double _held = .01, _follows = 1e-3;

  /// What a menu allows that says nothing about it.
  static const double _endless = 6e7;

  Place feet = Place.zero;
  Place _before = Place.zero;
  double _left = 0;
  WalkState _legs = const WalkState.standing(0);

  /// Whether anything is still on its way.
  bool get goes => _left > 0 || feet != _before || _legs.speed > .01 || _pulled;
  bool _pulled = false;

  /// Whether the player has left the place where the menu opened.
  bool get away => feet != Place.zero || goes;

  void begin() => _left = stretch;

  /// Where this stretch ends when nothing holds the player.
  Place get ends => feet + _along * _left;
  Place _along = lookAlong(180, 0);

  /// One tick. False when the player is too far away for the menu.
  bool pass(JsonMap menu, MenuLayout layout) {
    _before = feet;
    final Place origin = layout.origin, offset = _vector(menu['offset']);
    final double most = asDouble(menu['maxDistance']) ?? _endless;
    if (_squared(origin - feet) > most * most + _squared(offset)) return false;
    final Place off = feet - layout.feet;
    if (menu['followPlayer'] == true) {
      if (off.x.abs() > _follows || off.z.abs() > _follows) layout.feet = feet;
    } else if (menu['lockPosition'] == true && _squared(off) > _held) {
      feet = _before = layout.feet;
    }
    final Place way = Place(feet.x - origin.x, 0, feet.z - origin.z);
    if (way.length > 1e-6) _along = way * (1 / way.length);
    final double pace = _left < _pace ? _left : _pace;
    _left -= pace;
    feet += _along * pace;
    _pulled = menu['lockPosition'] == true && menu['followPlayer'] != true && _squared(feet - layout.feet) > _held;
    _legs = _legs.next(WalkStep(dx: feet.x - _before.x, dz: feet.z - _before.z, facing: 0), mob: false);
    return true;
  }

  /// Where the player is [part] of a tick after the one before the last.
  Place at(double part) => _before.towards(feet, part);

  /// `BodyMotion.walkPhase` and `BodyMotion.walkSpeed`.
  ({double phase, double speed}) legs(double part) => (phase: _legs.phase(partial: part), speed: _legs.strength(partial: part));

  static double _squared(Place way) => way.x * way.x + way.y * way.y + way.z * way.z;

  static Place _vector(Object? at) => switch (at) {
    [final num x, final num y, final num z] => Place(x.toDouble(), y.toDouble(), z.toDouble()),
    _ => Place.zero,
  };
}
