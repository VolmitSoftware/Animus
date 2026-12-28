import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/quest/quest_marks.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

DateTime _time(Object? milliseconds) => DateTime.fromMillisecondsSinceEpoch(asInt(milliseconds)!, isUtc: true);

Object? _answer(PreviewCase entry) {
  final QuestLog log = QuestLog(
    active: <String, QuestProgress>{
      for (final MapEntry<String, Object?> running in asMap(entry.input['active']).entries)
        running.key: QuestProgress(
          asInt(asMap(running.value)['stage'])!,
          counts: asList(asMap(running.value)['progress']).cast<int>(),
          ready: asMap(running.value)['ready'] == true,
        ),
    },
    finished: <String, DateTime>{for (final MapEntry<String, Object?> done in asMap(entry.input['finished']).entries) done.key: _time(done.value)},
  );
  String? refusal(String id, JsonMap quest, DateTime now, {bool Function(String node)? permitted, bool holds = true}) =>
      questRefusal(id, quest, log, now, permitted: permitted ?? (String node) => true, titleOf: (String id) => '&6$id', holds: (String condition) => holds);
  switch (entry.input['do']) {
    case 'marks':
      final Map<String, JsonMap> quests = <String, JsonMap>{
        for (final JsonMap quest in asList(entry.input['quests']).map(asMap)) quest['id']! as String: quest,
      };
      return <String, Object?>{
        'marks': <String, Object?>{
          for (final MapEntry<String, QuestMark> mark in questMarks(
            quests,
            log,
            takes: (String id, JsonMap quest) => entry.flag('takes') && refusal(id, quest, _time(0)) == null,
          ).entries)
            mark.key: mark.value.name,
        },
      };
    case 'refusal':
      final JsonMap quest = asMap(entry.input['quest']);
      return <String, Object?>{
        'refusal': refusal(
          quest['id']! as String,
          quest,
          _time(entry.input['now']),
          permitted: (String node) => asList(entry.input['nodes']).contains(node),
          holds: entry.flag('holds'),
        ),
      };
    default:
      return <String, Object?>{'words': questDuration(entry.integer('seconds'))};
  }
}

void main() {
  test('should mark the NPCs and give the quests the plugin does', () => comparePreview('quest-marks', _answer));

  test('should let a daily quest be taken again after midnight here', () {
    const JsonMap daily = <String, Object?>{'mode': 'daily'};
    final DateTime last = DateTime(2026, 11, 9, 20);
    expect(questWait(daily, last, DateTime(2026, 11, 9, 23, 59))?.until, DateTime(2026, 11, 10));
    expect(questWait(daily, last, DateTime(2026, 11, 10)), isNull);
  });
}
