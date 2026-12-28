/// The place an NPC goes back to, as `HomeSettings` and `HomeTurns` on the
/// server have it.
library;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/place.dart';

/// Nearer than this it is at home; the ticks between two looks, the ticks for
/// which a fight counts, and blocks per second where it names no speed.
const double atHome = 0.1, homeSpeed = 2;
const int homeTicks = 20, fightTicks = 100;

final class TownHome {
  TownHome._(this.place, this._json);

  static TownHome? of(JsonMap npc) {
    final Object? module = asMap(npc['modules'])['animus:home'];
    if (module is! JsonMap || module['enabled'] == false) return null;
    return TownHome._(Place(asDouble(module['x']) ?? 0, asDouble(module['y']) ?? 0, asDouble(module['z']) ?? 0), module);
  }

  final Place place;
  final JsonMap _json;

  /// Since when it has nothing to do.
  int _idle = 0;

  bool get walks => _json['return'] == 'walk';
  double? get yaw => asDouble(_json['yaw']);
  double? get pitch => asDouble(_json['pitch']);

  /// Whether it goes home at [tick]. It stands at [at] and is [idle] or not.
  bool due(int tick, Place at, {required bool idle}) {
    if (tick % homeTicks != 0) return false;
    final double away = at.distance(place);
    if (!idle || away < atHome) {
      _idle = tick;
      return false;
    }
    if (tick - _idle < (asInt(_json['delayTicks']) ?? 0) || away < (asDouble(_json['distance']) ?? 0)) return false;
    _idle = tick;
    return true;
  }
}
