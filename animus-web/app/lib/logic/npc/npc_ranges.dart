/// How far an NPC looks, shows and waits, as rings on the ground tell it.
library;

import '../gui/gui_json.dart';
import '../motion/look_close.dart';
import '../motion/viewers.dart' show npcBossBar;
import 'mount_seat.dart' show isEntityUuid;
import 'route_model.dart' show navigationModule;

/// How far from its place an NPC looks for the entity to ride.
const double mountRange = 8;

/// The least and the most that the server takes for each distance.
const Map<String, (double, double)> rangeBounds = <String, (double, double)>{
  'look': (1, 64),
  'pause': (0, 64),
  'mount': (1, 32),
  'viewers': (1, 512),
  'text': (1, 512),
  'bossBar': (1, 256),
};

final class NpcRange {
  NpcRange(String kind, this.path, this.label, this.blocks) : least = rangeBounds[kind]!.$1, most = rangeBounds[kind]!.$2;

  /// Where an NPC has it in its file.
  final String path;
  final String label;
  final double blocks, least, most;

  /// The value for a ring drawn through a place [blocks] away.
  double settled(double blocks) => ((blocks * 2).roundToDouble() / 2).clamp(least, most);
}

/// The distances that count for [npc], the nearest first in what they are for.
List<NpcRange> npcRanges(JsonMap npc) {
  final JsonMap modules = asMap(npc['modules']), mount = asMap(modules['animus:mount']);
  final String? entity = mount['enabled'] == false ? null : asString(mount['entity']);
  final double? pause = asDouble(asMap(asMap(modules[navigationModule])['pause'])['playerRange']);
  return <NpcRange>[
    if (LookClose.of(npc) case final LookClose look) NpcRange('look', r'$.modules["animus:look-close"].range', 'Look range', look.range),
    if (pause != null && pause > 0) NpcRange('pause', '\$.modules["$navigationModule"].pause.playerRange', 'Pause range', pause),
    if (entity != null && !isEntityUuid(entity)) NpcRange('mount', r'$.modules["animus:mount"].range', 'Mount range', asDouble(mount['range']) ?? mountRange),
    if (asDouble(asMap(npc['viewers'])['range']) case final double range) NpcRange('viewers', r'$.viewers.range', 'Viewer range', range),
    if (asDouble(asMap(npc['hologram'])['viewRange']) case final double range) NpcRange('text', r'$.hologram.viewRange', 'Text range', range),
    if (npcBossBar(npc, health: 1, maximum: 1) case (range: final double range, title: _, color: _, notches: _, fill: _))
      NpcRange('bossBar', r'$.bossBar.range', 'Boss bar range', range),
  ];
}
