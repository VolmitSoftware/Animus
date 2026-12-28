import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/viewers.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  final SeenBy player = SeenBy(entry.input['player']! as String, nodes: jsonStrings(entry.input['nodes']).toSet(), operator: entry.flag('operator'));
  final double distance = entry.number('distance');
  if (entry.input['do'] == 'hides') return <String, Object?>{'hides': viewersHide(entry.input['viewers'], player, distance)};
  final JsonMap npc = asMap(entry.input['npc']);
  final NpcBossBar bar = npcBossBar(npc, health: entry.number('health'), maximum: entry.number('maximum'))!;
  return <String, Object?>{'title': bar.title, 'fill': bar.fill, 'shown': bossBarShows(npc, player, distance)};
}

void main() {
  test('should show an NPC and its boss bar to those the plugin does', () => comparePreview('viewers', _answer));

  test('should read the notches of a boss bar', () {
    NpcBossBar? bar(JsonMap? bar) => npcBossBar(<String, Object?>{'bossBar': ?bar}, health: 5, maximum: 0);
    expect(bar(null), isNull);
    expect(bossBarShows(const <String, Object?>{}, const SeenBy('x'), 0), isFalse);
    expect(
      (bar(<String, Object?>{'style': 'segmented_12'})!.notches, bar(<String, Object?>{'style': 'solid', 'progress': 'health'})!),
      (12, (title: '', color: 'purple', notches: 1, fill: 1.0, range: 64.0)),
    );
  });
}
