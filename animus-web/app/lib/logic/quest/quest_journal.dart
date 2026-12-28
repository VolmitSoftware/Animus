/// `/quests` as `QuestJournal` lays it out on the server.
library;

import '../gui/gui_json.dart';
import '../gui/gui_layout.dart';
import 'quest_model.dart';

/// How far the player is with a quest.
sealed class QuestPoint {
  const QuestPoint();
}

/// Stage [stage] counts, from 0. [counts] says how far its objectives are.
final class QuestAtStage extends QuestPoint {
  const QuestAtStage(this.stage, {this.counts = const <int>[]});

  final int stage;
  final List<int> counts;
}

/// Every stage is done, and the NPC of `turnIn` waits.
final class QuestReady extends QuestPoint {
  const QuestReady();
}

/// It was finished just now.
final class QuestFinished extends QuestPoint {
  const QuestFinished();
}

/// What the journal shows for a quest: its item, name and lore, in `&` codes.
final class QuestJournalEntry {
  const QuestJournalEntry({required this.title, required this.lore, required this.icon});

  final String title;
  final List<String> lore;
  final String icon;
}

const int _loreWidth = 36;

/// Plain words wrapped at about 36 characters, each line starting in
/// [colour], as the server wraps journal lore.
List<String> wrapLore(String text, String colour) {
  final List<String> lines = <String>[];
  final StringBuffer line = StringBuffer();
  for (final String word in text.trim().split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    if (line.isNotEmpty && '$line $word'.replaceAll(RegExp(r'&[0-9a-fk-or]', caseSensitive: false), '').length > _loreWidth) {
      lines.add('$colour$line');
      line.clear();
    }
    if (line.isNotEmpty) line.write(' ');
    line.write(word);
  }
  if (line.isNotEmpty) lines.add('$colour$line');
  return lines;
}

/// `QuestRules.duration`.
String questWait(int seconds) {
  final int left = seconds < 1 ? 1 : seconds;
  final int days = left ~/ 86400, hours = left % 86400 ~/ 3600, minutes = left % 3600 ~/ 60, rest = left % 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m ${rest}s';
  return '${rest}s';
}

/// The journal entry of [quest] at [point].
QuestJournalEntry journalEntry(JsonMap quest, {QuestPoint point = const QuestAtStage(0), String Function(String id)? npcName}) {
  final JsonList stages = asList(quest['stages']);
  final List<String> lore = wrapLore(asString(quest['description']) ?? '', '&7');
  if (lore.isNotEmpty) lore.add('');
  switch (point) {
    case QuestFinished():
      lore.add('&aFinished');
      final JsonMap repeat = asMap(quest['repeat']);
      final int? wait = switch (asString(repeat['mode'])) {
        'cooldown' => (repeat['seconds'] as num? ?? 0).round(),
        // Until midnight, for a quest that was finished at noon.
        'daily' => 43200,
        _ => null,
      };
      if (wait != null) lore.add('&7Again in &f${questWait(wait)}');
    case QuestReady():
      final String npc = asString(quest['turnIn']) ?? '';
      lore
        ..add('&6Stage ${stages.length}/${stages.length}')
        ..add('&aReturn to &f${npcName?.call(npc) ?? npc}');
    case QuestAtStage(:final int stage, :final List<int> counts) when stages.isNotEmpty:
      final int shown = stage.clamp(0, stages.length - 1);
      final JsonMap current = asMap(stages[shown]);
      lore
        ..add('&6Stage ${shown + 1}/${stages.length}')
        ..addAll(wrapLore(asString(current['description']) ?? '', '&f'));
      for (final (int at, Object? objective) in asList(current['objectives']).indexed) {
        lore.add(questLine(asMap(objective), at < counts.length ? counts[at] : 0, npcName: npcName));
      }
    case QuestAtStage():
  }
  return QuestJournalEntry(
    title: asString(quest['title']) ?? asString(quest['id']) ?? 'Quest',
    lore: lore,
    icon: asString(asMap(quest['icon'])['id']) ?? (point is QuestFinished ? 'minecraft:book' : 'minecraft:writable_book'),
  );
}

/// The slots of the journal that a press uses.
const int journalActive = 47, journalClose = 49, journalFinished = 51;

/// The journal of a player who has only the quest of [entry], or none.
ChestLayout journalWindow(QuestJournalEntry? entry, {required bool finished}) => layoutChest(<String, Object?>{
  'resolution': '9x6',
  'title': '&8Quests',
  'slots': <String, Object?>{
    if (entry != null)
      '0': _slot(entry.icon, '&r${entry.title}', entry.lore)
    else
      '22': _slot('minecraft:paper', finished ? '&7No finished quests yet' : '&7No active quests', const <String>['&8Talk to NPCs marked with &e! &8to find one.']),
    '$journalActive': _slot(finished ? 'minecraft:writable_book' : 'minecraft:enchanted_book', '${finished ? '&7' : '&e'}Active', const <String>['&8Quests you are on']),
    '$journalClose': _slot('minecraft:barrier', '&cClose', const <String>[]),
    '$journalFinished': _slot(finished ? 'minecraft:enchanted_book' : 'minecraft:book', '${finished ? '&e' : '&7'}Finished', const <String>['&8Quests you completed']),
  },
});

JsonMap _slot(String item, String name, List<String> lore) => <String, Object?>{
  'type': 'decoration',
  'icon': <String, Object?>{'type': 'item', 'item': item, 'name': name, 'lore': lore},
};
