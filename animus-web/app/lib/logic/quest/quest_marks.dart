/// Which NPC carries a mark for a player and which quest the player may take, as
/// `QuestRules` on the server.
library;

import '../gui/gui_json.dart';

/// The objectives a click on their NPC answers.
const Set<String> questTalkTypes = <String>{'talk', 'bring'};

const Duration _day = Duration(days: 1);

/// What floats over an NPC: a quest to take, or something to do there.
enum QuestMark {
  offer('&e&l!'),
  task('&6&l?');

  const QuestMark(this.text);

  /// The text of the mark, drawn 1.6 times as big as a name plate.
  final String text;
}

/// How far above the top of a body its mark floats, how big it is and from how
/// far away it shows, over x and z.
const double questMarkLift = 0.75, questMarkScale = 1.6, questMarkRange = 48;

/// Where a player is on a quest. [stage] counts from zero; [ready] when every
/// stage is done and the NPC that takes it in waits.
final class QuestProgress {
  const QuestProgress(this.stage, {this.counts = const <int>[], this.ready = false});

  final int stage;
  final List<int> counts;
  final bool ready;

  int count(int objective) => objective < counts.length ? counts[objective] : 0;
}

/// A player's quests by id: those running and when others were finished last.
final class QuestLog {
  const QuestLog({this.active = const <String, QuestProgress>{}, this.finished = const <String, DateTime>{}});

  final Map<String, QuestProgress> active;
  final Map<String, DateTime> finished;
}

/// The stage of [quest] a player is on; null past the last one.
JsonMap? questStage(JsonMap quest, QuestProgress progress) {
  final List<Object?> stages = asList(quest['stages']);
  return progress.stage < stages.length ? asMap(stages[progress.stage]) : null;
}

/// The objectives of [stage] that count now: the first open one of a stage in
/// order, else every open one.
List<int> openObjectives(JsonMap stage, QuestProgress progress) {
  final List<Object?> objectives = asList(stage['objectives']);
  final Iterable<int> open = Iterable<int>.generate(objectives.length)
      .where((int index) => progress.count(index) < (asInt(asMap(objectives[index])['amount']) ?? 1));
  return (stage['order'] == 'ordered' ? open.take(1) : open).toList();
}

/// The NPCs with something to do now: talk, bring or turn in.
Set<String> questTasks(Map<String, JsonMap> quests, QuestLog log) {
  final Set<String> npcs = <String>{};
  for (final MapEntry<String, QuestProgress> running in log.active.entries) {
    final JsonMap? quest = quests[running.key];
    if (quest == null) continue;
    if (running.value.ready) {
      if (asString(quest['turnIn']) case final String npc) npcs.add(npc);
      continue;
    }
    final JsonMap? stage = questStage(quest, running.value);
    if (stage == null) continue;
    for (final int index in openObjectives(stage, running.value)) {
      final JsonMap objective = asMap(asList(stage['objectives'])[index]);
      if (asString(objective['npc']) case final String npc when questTalkTypes.contains(objective['type'])) npcs.add(npc);
    }
  }
  return npcs;
}

/// The mark over each NPC for a player: a task there beats a quest to take.
/// [takes] tells which quest the player may take now.
Map<String, QuestMark> questMarks(Map<String, JsonMap> quests, QuestLog log, {required bool Function(String id, JsonMap quest) takes}) {
  final Set<String> tasks = questTasks(quests, log);
  return <String, QuestMark>{
    for (final MapEntry<String, JsonMap> quest in quests.entries)
      if (takes(quest.key, quest.value))
        for (final Object? npc in asList(quest.value['givers']))
          if (npc is String) npc: QuestMark.offer,
    for (final String npc in tasks) npc: QuestMark.task,
  };
}

/// Until when a quest repeating by [repeat] and finished at [last] has to wait;
/// null when it may be taken [now], and [never] once and for all.
({DateTime? until, bool never})? questWait(JsonMap repeat, DateTime? last, DateTime now) {
  if (last == null) return null;
  final DateTime next;
  switch (repeat['mode']) {
    case 'cooldown':
      next = last.add(Duration(seconds: asInt(repeat['seconds']) ?? 0));
    case 'daily':
      next = last.isUtc ? DateTime.utc(last.year, last.month, last.day).add(_day) : DateTime(last.year, last.month, last.day + 1);
    default:
      return (until: null, never: true);
  }
  return now.isBefore(next) ? (until: next, never: false) : null;
}

/// Why a player may not take [quest] now, in the server's words; null when
/// nothing is in the way.
String? questRefusal(
  String id,
  JsonMap quest,
  QuestLog log,
  DateTime now, {
  required bool Function(String permission) permitted,
  required String Function(String id) titleOf,
  required bool Function(String condition) holds,
}) {
  if (log.active.containsKey(id)) return 'You are already on this quest.';
  final ({DateTime? until, bool never})? wait = questWait(asMap(quest['repeat']), log.finished[id], now);
  if (wait != null) {
    return wait.never ? 'You have finished this quest.' : 'You can take this quest again in ${questDuration(wait.until!.difference(now).inSeconds)}.';
  }
  final JsonMap needs = asMap(quest['requirements']);
  if (asString(needs['permission']) case final String node when !permitted(node)) return 'You may not take this quest.';
  for (final Object? before in asList(needs['quests'])) {
    if (before is String && !log.finished.containsKey(before)) return 'Finish ${titleOf(before)}&r first.';
  }
  if (asString(needs['condition']) case final String condition when !holds(condition)) return 'You are not ready for this quest yet.';
  return null;
}

/// `1h 5m`, `3m 10s` or `20s`: the time left.
String questDuration(int seconds) {
  final int left = seconds < 1 ? 1 : seconds;
  final int days = left ~/ 86400, hours = left % 86400 ~/ 3600, minutes = left % 3600 ~/ 60, rest = left % 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}m';
  return minutes > 0 ? '${minutes}m ${rest}s' : '${rest}s';
}
