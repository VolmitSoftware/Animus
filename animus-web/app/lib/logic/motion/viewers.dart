/// Who sees an NPC and its boss bar, as `ViewerFilter` and `NpcBossBars` on
/// the server.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../gui/gui_text.dart';

/// A player as the filters ask about one. [nodes] are the permissions set for
/// them; an [operator] also has every one nobody set.
final class SeenBy {
  const SeenBy(this.uuid, {this.nodes = const <String>{}, this.operator = false});

  final String uuid;
  final Set<String> nodes;
  final bool operator;

  bool permitted(String node) => operator || nodes.contains(node);
}

/// Whether the `viewers` of a definition hide the NPC from [player] standing
/// [distance] away. A filter that denies counts only permissions set for them.
bool viewersHide(Object? viewers, SeenBy player, double distance) {
  if (viewers is! JsonMap) return false;
  final double? range = asDouble(viewers['range']);
  if (range != null && distance > range) return false;
  final List<String> players = jsonStrings(viewers['players']), groups = jsonStrings(viewers['groups']), permissions = jsonStrings(viewers['permissions']);
  final bool named = players.contains(player.uuid);
  if (viewers['mode'] != 'allow') {
    return named || groups.any((String group) => player.nodes.contains('group.$group')) || permissions.any(player.nodes.contains);
  }
  return players.isNotEmpty && !named ||
      groups.isNotEmpty && !groups.any((String group) => player.permitted('group.$group')) ||
      permissions.isNotEmpty && !permissions.any(player.permitted);
}

/// The boss bar of an NPC. [title] is section-coded, [fill] from 0 to 1 and
/// [notches] the parts it is cut into, 1 for a plain one.
typedef NpcBossBar = ({String title, String color, int notches, double fill, double range});

/// How far away a player reads a bar that names no range, in blocks.
const double bossBarRange = 64;

/// The bar of the definition [npc] while it has [health] of [maximum]; null
/// without one.
NpcBossBar? npcBossBar(JsonMap npc, {required double health, required double maximum}) {
  final Object? bar = npc['bossBar'];
  if (bar is! JsonMap) return null;
  final String title = asString(bar['title']) ?? '';
  return (
    title: guiColorize(title.isEmpty ? asString(npc['name']) ?? '' : title),
    color: asString(bar['color']) ?? 'purple',
    notches: int.tryParse((asString(bar['style']) ?? '').replaceFirst('segmented_', '')) ?? 1,
    fill: bar['progress'] == 'health' ? (maximum <= 0 ? 1 : math.max(0, math.min(1, health / maximum))) : asDouble(bar['progress']) ?? 1,
    range: asDouble(bar['range']) ?? bossBarRange,
  );
}

/// Whether [player], [distance] away from the NPC [npc], gets its boss bar.
bool bossBarShows(JsonMap npc, SeenBy player, double distance) {
  final Object? bar = npc['bossBar'];
  if (bar is! JsonMap || distance > (asDouble(bar['range']) ?? bossBarRange)) return false;
  final String? permission = asString(bar['permission']);
  return (permission == null || player.permitted(permission)) && !viewersHide(npc['viewers'], player, distance);
}
