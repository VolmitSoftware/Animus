import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/behavior_memory.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/logic/quest/quest_marks.dart';
import 'package:animus_editor/screens/town/town_player.dart';
import 'package:animus_editor/screens/town/town_quests.dart';
import 'package:test/test.dart';

const JsonMap _quest = <String, Object?>{
  'id': 'town:wheat',
  'title': 'Wheat',
  'givers': <Object?>['baker'],
  'turnIn': 'baker',
  'messages': <String, Object?>{'offer': 'Help me', 'accept': 'Thanks', 'decline': 'Oh'},
  'stages': <Object?>[
    <String, Object?>{
      'objectives': <Object?>[
        <String, Object?>{'type': 'talk', 'npc': 'farmer'},
      ],
    },
    <String, Object?>{
      'objectives': <Object?>[
        <String, Object?>{
          'type': 'collect',
          'item': <String, Object?>{'id': 'minecraft:wheat'},
          'amount': 3,
        },
        <String, Object?>{'type': 'reach', 'world': 'world', 'x': 10, 'y': 64, 'z': 0, 'radius': 2},
      ],
    },
  ],
};

final class _Town {
  _Town([JsonMap quest = _quest]) {
    quests = TownQuests(
      <String, JsonMap>{'town:wheat': quest},
      player: player,
      memory: memory,
      nameOf: (String id) => id.toUpperCase(),
      tell: (String kind, JsonMap values) => told.add(StageEvent(0, '', kind, values)),
    );
  }

  final TownPlayer player = TownPlayer();
  final BehaviorMemory memory = BehaviorMemory(now: 1000);
  final List<StageEvent> told = <StageEvent>[];
  late final TownQuests quests;

  List<String> words() {
    final List<String> words = <String>[for (final StageEvent each in told) '${each.values['text']}'.replaceAll(RegExp('[&§].'), '')];
    told.clear();
    return words;
  }

  Object? get stage => memory.read(BehaviorMemory.key(BehaviorMemory.quests('town:x'), 'player', 'wheat', (npc: '', player: TownPlayer.uuid)));
}

void main() {
  test('a quest is offered by its giver, and the answer counts', () {
    final _Town town = _Town();
    expect(town.quests.marks, <String, QuestMark>{'baker': QuestMark.offer});
    expect(town.quests.clicked('farmer'), isFalse);
    expect(town.quests.clicked('baker'), isTrue);
    expect(town.words().join('|'), contains('Help me'));
    expect(town.quests.offered, 'town:wheat');
    town.quests.answer(accepts: false);
    expect(town.words().last, contains('Oh'));
    expect(town.quests.offered, isNull);
    expect(town.quests.marks['baker'], QuestMark.offer);

    town.quests
      ..clicked('baker')
      ..answer(accepts: true);
    expect(town.words().join('|'), allOf(contains('Started Wheat'), contains('Thanks')));
    expect(town.quests.marks, <String, QuestMark>{'farmer': QuestMark.task});
    expect(town.stage, 1);
    expect(town.quests.statusOf('town:wheat'), 'active');
  });

  test('it goes through its stages to the one who takes it in', () {
    final _Town town = _Town();
    town.quests
      ..clicked('baker')
      ..answer(accepts: true);
    expect(town.quests.clicked('farmer'), isTrue);
    expect(town.stage, 2);
    expect(town.quests.jobs.map((QuestJob each) => each.type), <String>['collect', 'reach']);
    town.quests.walked(const Place(0, 64, 0), 'world');
    expect(town.quests.jobs, hasLength(2));
    town.quests.walked(const Place(9, 64, 0), 'world');
    expect(town.quests.jobs.single.type, 'collect');
    town.quests.does(town.quests.jobs.single);
    expect(town.quests.statusOf('town:wheat'), 'ready');
    expect(town.quests.marks, <String, QuestMark>{'baker': QuestMark.task});
    town.words();
    expect(town.quests.clicked('baker'), isTrue);
    expect(town.words().join('|'), contains('Completed Wheat'));
    expect(town.quests.statusOf('town:wheat'), 'finished');
    expect(town.quests.marks, isEmpty, reason: 'it is taken once');
    expect(town.quests.clicked('baker'), isFalse);
  });

  test('what is brought comes out of the bag', () {
    final _Town town = _Town(<String, Object?>{
      ..._quest,
      'turnIn': null,
      'stages': <Object?>[
        <String, Object?>{
          'objectives': <Object?>[
            <String, Object?>{
              'type': 'bring',
              'npc': 'baker',
              'item': <String, Object?>{'id': 'minecraft:wheat'},
              'amount': 3,
            },
          ],
        },
      ],
    });
    town.player.carries = false;
    town.quests
      ..clicked('baker')
      ..answer(accepts: true);
    town.words();
    expect(town.quests.clicked('baker'), isTrue);
    expect(town.words().single, contains('You still need to bring 3 wheat'));
    town.player.carries = true;
    expect(town.quests.clicked('baker'), isTrue);
    expect(town.quests.statusOf('town:wheat'), 'finished');
  });

  test('a behavior moves the player through a quest by its stage', () {
    final _Town town = _Town();
    final String key = BehaviorMemory.key(BehaviorMemory.quests('town:x'), 'player', 'wheat', (npc: '', player: TownPlayer.uuid));
    town.memory.write(key, 2);
    town.quests.adopt();
    expect(town.quests.jobs, hasLength(2));
    town.memory.write(key, 0);
    town.quests.adopt();
    expect(town.quests.statusOf('town:wheat'), 'none');
  });

  test('a behavior starts, counts and ends a quest', () {
    final _Town town = _Town(<String, Object?>{
      ..._quest,
      'stages': <Object?>[
        <String, Object?>{
          'objectives': <Object?>[
            <String, Object?>{'type': 'custom', 'id': 'taps', 'amount': 3},
          ],
        },
      ],
    });
    expect(town.quests.start('town:none', force: false), 'quest-unknown');
    expect(town.quests.start('town:wheat', force: false), isNull);
    expect(town.words().join('|'), allOf(contains('Started Wheat'), isNot(contains('Thanks'))));
    expect(town.quests.start('town:wheat', force: false), 'quest-active');
    expect(town.quests.counts('town:wheat', 'taps', 2), isNull);
    expect(town.quests.statusOf('town:wheat'), 'active');
    town.quests.counts('town:wheat', 'taps', 1);
    expect(town.quests.statusOf('town:wheat'), 'ready');
    expect(town.quests.ends('town:wheat', rewards: false), isNull);
    expect(town.quests.statusOf('town:wheat'), 'finished');
    expect(town.quests.ends('town:wheat', rewards: true), 'quest-not-active');
  });

  test('a quest needs those before it, and what the player has finished counts', () {
    final _Town town = _Town(<String, Object?>{
      ..._quest,
      'requirements': <String, Object?>{
        'quests': <Object?>['town:first'],
        'permission': 'town.quest',
      },
    });
    expect(town.quests.marks, isEmpty);
    town.player.finished.add('town:first');
    expect(town.quests.marks, isNotEmpty);
    town.player.nodes['town.quest'] = false;
    expect(town.quests.marks, isEmpty);
  });
}
