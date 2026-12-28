/// The health of an NPC while somebody hits it with an empty hand, as
/// `HealthSettings` and the combat engine read its file. Pure Dart.
library;

import '../gui/gui_json.dart';
import 'combat_presets.dart' show healthCanBeHurt;
import 'health_settings.dart';
import 'npc_attributes.dart' show attributeNamespace, attributesField;

enum HitOutcome { nothing, hurt, dies }

final class NpcHealth {
  NpcHealth(JsonMap npc)
      : _module = asMap(asMap(npc['modules'])[healthModule]),
        most = _most(npc) {
    left = most;
  }

  final JsonMap _module;

  /// Full health.
  final double most;
  late double left;
  double? _hitAt;

  static double _most(JsonMap npc) {
    final Object? own = asMap(asMap(npc['modules'])[healthModule])['maximumHealth'];
    final JsonMap attributes = asMap(npc[attributesField]);
    return ((asDouble(own) ?? asDouble(attributes['${attributeNamespace}max_health']) ?? asDouble(attributes['max_health'])) ?? 20).clamp(1, 2048);
  }

  /// Whether a player who needs no permission can hurt it.
  bool get canBeHurt => healthCanBeHurt(_module) && _module['dead'] != true && (_module['sources'] == null || asList(_module['sources']).contains('players')) && _module['attackerPermission'] == null;

  int get _rest => asInt(_module['invulnerableTicks']) ?? 10;

  /// Ticks until it comes back; null when it does not.
  int? get returnsAfter {
    final JsonMap respawn = asMap(_module['respawn']);
    return (asString(respawn['afterDeath']) ?? 'respawn') == 'respawn' ? asInt(respawn['delayTicks']) ?? 100 : null;
  }

  /// A hit at the tick [now] of any clock that goes on.
  HitOutcome hit(double now) {
    if (!canBeHurt) return HitOutcome.nothing;
    final double? last = _hitAt;
    if (last != null && now >= last && now - last < _rest) return HitOutcome.nothing;
    // The one before killed it, and it is back.
    if (left <= 0) left = most;
    left = left <= 1 ? 0 : left - 1;
    _hitAt = left <= 0 ? null : now;
    return left <= 0 ? HitOutcome.dies : HitOutcome.hurt;
  }

  /// What the player who hit it reads above the hotbar.
  String? words(String name) => _module['showHealth'] == true ? '$name ${_amount(left)}/${_amount(most)}' : null;

  static String _amount(double value) {
    final double tenths = (value * 10).ceilToDouble() / 10;
    return tenths == tenths.roundToDouble() ? '${tenths.toInt()}' : '$tenths';
  }
}
