// A quest as `QuestPlay` and `QuestText` on the server take a player through
// it.
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/speech.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/quest/quest_journal.dart';
import 'package:animus_editor/logic/quest/quest_visit.dart';
import 'package:test/test.dart';

JsonMap _quest([JsonMap more = const <String, Object?>{}]) => <String, Object?>{
  'id': 'town:herbs',
  'title': '&aHerbs',
  'description': 'Could you help?',
  'givers': <Object?>['healer'],
  'stages': <Object?>[
    <String, Object?>{
      'description': 'By the river',
      'objectives': <Object?>[
        <String, Object?>{
          'type': 'collect',
          'item': <String, Object?>{'id': 'minecraft:poppy'},
          'amount': 5,
        },
        <String, Object?>{'type': 'talk', 'npc': 'guard'},
      ],
    },
    <String, Object?>{
      'objectives': <Object?>[
        <String, Object?>{'type': 'talk', 'npc': 'healer'},
      ],
    },
  ],
  ...more,
};

QuestVisit _visit(JsonMap quest, List<QuestMove> moves) => QuestVisit(quest, moves, nameOf: (String id) => id == 'healer' ? 'Healer' : 'Guard', player: 'Alex');

List<String> _said(QuestVisit visit) => <String>[for (final QuestLine line in visit.lines) line.text];

void main() {
  test('should offer it and wait for an answer', () {
    final QuestVisit visit = _visit(_quest(), const <QuestMove>[]);
    expect(_said(visit), <String>['&6Quest &8» &r&aHerbs', speechLine('Healer', 'Could you help?')]);
    expect(visit.point, isNull);
  });

  test('should say what the quest has set for each answer', () {
    final JsonMap quest = _quest(<String, Object?>{
      'messages': <String, Object?>{'offer': '{player}, about {quest}.', 'accept': 'Thank you, {player}.', 'decline': 'A pity.'},
    });
    expect(_said(_visit(quest, const <QuestMove>[])).last, speechLine('Healer', 'Alex, about Herbs.'));
    expect(_said(_visit(quest, const <QuestMove>[QuestMove.decline()])).last, speechLine('Healer', 'A pity.'));
    expect(_said(_visit(_quest(), const <QuestMove>[QuestMove.decline()])).last, speechLine('Healer', 'Perhaps another time.'));
    final QuestVisit taken = _visit(quest, const <QuestMove>[QuestMove.accept()]);
    expect(_said(taken).skip(2), <String>[
      '&6Quest &8» &r&aStarted &r&aHerbs',
      '&7By the river',
      '  &e• &fCollect 5 poppy&7 0/5',
      '  &e• &fTalk to Guard&7',
      speechLine('Healer', 'Thank you, Alex.'),
    ]);
    expect((taken.point! as QuestAtStage).stage, 0);
  });

  test('should count an objective over the hotbar and go on when the stage is done', () {
    final QuestVisit one = _visit(_quest(), const <QuestMove>[QuestMove.accept(), QuestMove.done(0)]);
    expect((one.lines.last.kind, one.lines.last.text), (QuestSays.actionBar, '&a✔ Collect 5 poppy 5/5'));
    expect(one.open, <int>[1]);
    expect(one.counts, <int>[5, 0]);
    final QuestVisit both = _visit(_quest(), const <QuestMove>[QuestMove.accept(), QuestMove.done(0), QuestMove.done(1)]);
    expect(_said(both).skip(7), <String>['&a✔ Talk to Guard', '&6Quest &8» &r&aHerbs &8(&7stage 2/2&8)', '  &e• &fTalk to Healer&7']);
    expect((both.point! as QuestAtStage).stage, 1);
  });

  test('should take the objectives of an ordered stage one after another', () {
    final JsonMap quest = _quest();
    asMap(asList(quest['stages']).first)['order'] = 'ordered';
    expect(_visit(quest, const <QuestMove>[QuestMove.accept()]).open, <int>[0]);
    // The second does not count yet.
    expect(_visit(quest, const <QuestMove>[QuestMove.accept(), QuestMove.done(1)]).counts, <int>[0, 0]);
  });

  test('should send the player back, and pay there', () {
    final JsonMap quest = _quest(<String, Object?>{
      'turnIn': 'guard',
      'messages': <String, Object?>{'complete': 'Well done.'},
      'rewards': <String, Object?>{
        'items': <Object?>[
          <String, Object?>{
            'item': <String, Object?>{'id': 'minecraft:emerald', 'count': 3, 'components': '[enchantments={}]'},
          },
        ],
        'money': 12.5,
        'experience': 40,
        'commands': <Object?>[
          <String, Object?>{'command': 'say {player}'},
          <String, Object?>{'command': 'spawn', 'as': 'player'},
        ],
        'flags': <Object?>[
          <String, Object?>{'name': 'healed'},
          <String, Object?>{'name': 'war', 'scope': 'global', 'value': 2},
        ],
      },
    });
    const List<QuestMove> all = <QuestMove>[QuestMove.accept(), QuestMove.done(0), QuestMove.done(1), QuestMove.done(0)];
    final QuestVisit ready = _visit(quest, all);
    expect(ready.point, isA<QuestReady>());
    expect(_said(ready).last, '&6Quest &8» &r&aHerbs&8: &7return to &fGuard&7.');
    final QuestVisit paid = _visit(quest, const <QuestMove>[...all, QuestMove.turnIn()]);
    expect(paid.point, isA<QuestFinished>());
    expect(_said(paid).skip(_said(ready).length), <String>[
      '&6Quest &8» &r&aCompleted &r&aHerbs',
      speechLine('Guard', 'Well done.'),
      'Gives 3 emerald',
      '&6Quest &8» &r&7You received &f12.5&7.',
      'Gives 40 experience',
      'Runs /say Alex',
      'Runs /spawn as the player',
      'Sets flag healed',
      'Sets global flag war to 2',
    ]);
    final WindowItem goods = paid.lines[paid.lines.length - 7].item!;
    expect(<Object?>[goods.id, goods.components], <Object?>['minecraft:emerald', '[enchantments={}]']);
  });

  test('should end at once where the last step is with the NPC it goes back to', () {
    const List<QuestMove> all = <QuestMove>[QuestMove.accept(), QuestMove.done(0), QuestMove.done(1), QuestMove.done(0)];
    expect(_visit(_quest(<String, Object?>{'turnIn': 'healer'}), all).point, isA<QuestFinished>());
    expect(_visit(_quest(), all).point, isA<QuestFinished>());
  });

  test('should go on from a stage that a behavior wrote', () {
    final QuestVisit visit = _visit(_quest(), const <QuestMove>[QuestMove.stage(1)]);
    expect(_said(visit), <String>['&6Quest &8» &r&aHerbs &8(&7stage 2/2&8)', '  &e• &fTalk to Healer&7']);
    expect(_visit(_quest(<String, Object?>{'turnIn': 'guard'}), const <QuestMove>[QuestMove.stage(2)]).point, isA<QuestReady>());
    expect(_visit(_quest(), const <QuestMove>[QuestMove.stage(2)]).point, isA<QuestFinished>());
  });

  test('should forget what no longer fits the quest', () {
    expect(_visit(_quest(<String, Object?>{'stages': <Object?>[]}), const <QuestMove>[QuestMove.accept(), QuestMove.done(0)]).point, isA<QuestFinished>());
    expect(_visit(_quest(), const <QuestMove>[QuestMove.accept(), QuestMove.done(9), QuestMove.turnIn()]).counts, <int>[0, 0]);
  });

  test('should tick what is done in the journal, and say when nothing is there', () {
    final QuestVisit visit = _visit(_quest(), const <QuestMove>[QuestMove.accept(), QuestMove.done(0)]);
    expect(journalEntry(_quest(), point: visit.point!).lore.sublist(4), <String>['&a✔ &7&mCollect 5 poppy', '&e• &fTalk to guard&7']);
    expect(journalWindow(null, finished: true).cells[22].icon['name'], '&7No finished quests yet');
    expect(journalWindow(null, finished: false).cells[22].icon['name'], '&7No active quests');
  });
}
