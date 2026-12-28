import '../gui/gui_json.dart';
import '../motion/viewers.dart';
import '../offline/stage_event.dart';

/// The bar of [npc] with [health] of [maximum] left, as a stage shows it; null
/// when it has none.
StageEvent? bossBarEvent(JsonMap npc, {required double health, required double maximum, int tick = 0}) => switch (npcBossBar(npc, health: health, maximum: maximum)) {
  final NpcBossBar bar => StageEvent(tick, '', 'bossbar', <String, Object?>{
    'id': 'npc',
    'title': bar.title,
    'color': bar.color,
    'style': bar.notches == 1 ? 'solid' : 'segmented_${bar.notches}',
    'progress': bar.fill,
  }),
  null => null,
};
