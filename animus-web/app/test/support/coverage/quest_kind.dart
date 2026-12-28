import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/quest/quest_journal.dart';
import 'package:animus_editor/logic/quest/quest_marks.dart';
import 'package:animus_editor/logic/quest/quest_visit.dart';

import 'settings_walk.dart';
import 'windows_seen.dart';

JsonMap _item(String id) => <String, Object?>{'id': 'minecraft:$id', 'count': 1, 'components': '[custom_name="Old"]'};

const String _baker = 'baker', _smith = 'smith';

JsonMap _quest(List<Object?> stages, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{
  'schemaVersion': 1,
  'id': 'town:bread',
  'title': 'Bread for {player}',
  'givers': <Object?>[_baker],
  'stages': stages,
  ...more,
};

final List<JsonMap> _quests = <JsonMap>[
  _quest(
    <Object?>[
      <String, Object?>{
        'description': 'Collect the flour',
        'order': 'any',
        'objectives': <Object?>[
          <String, Object?>{'type': 'talk', 'npc': _smith, 'id': 'one', 'description': 'Greet the smith'},
          <String, Object?>{'type': 'bring', 'npc': _smith, 'item': _item('wheat'), 'amount': 3},
          <String, Object?>{'type': 'collect', 'item': _item('apple'), 'amount': 2},
        ],
      },
      <String, Object?>{
        'order': 'ordered',
        'objectives': <Object?>[
          <String, Object?>{'type': 'kill', 'entity': 'minecraft:zombie', 'amount': 2},
          <String, Object?>{'type': 'kill', 'npc': _smith},
          <String, Object?>{'type': 'reach', 'world': 'minecraft:overworld', 'x': 1, 'y': 64, 'z': 2, 'radius': 4},
          <String, Object?>{'type': 'custom', 'id': 'bell', 'amount': 2},
        ],
      },
    ],
    <String, Object?>{
      'revision': 1,
      'description': 'The baker needs help',
      'icon': _item('bread'),
      'turnIn': _baker,
      'requirements': <String, Object?>{
        'permission': 'town.quests',
        'quests': <Object?>['town:first'],
        'condition': 'player.level > 1',
      },
      'repeat': <String, Object?>{'mode': 'cooldown', 'seconds': 60},
      'rewards': <String, Object?>{
        'items': <Object?>[
          <String, Object?>{'item': _item('cake'), 'amount': 2},
          <String, Object?>{'item': _item('emerald')},
        ],
        'money': 5,
        'experience': 10,
        'commands': <Object?>[
          <String, Object?>{'command': 'say {player}', 'as': 'console'},
        ],
        'flags': <Object?>[
          <String, Object?>{'name': 'helped', 'value': true, 'scope': 'player'},
        ],
      },
      'messages': <String, Object?>{'offer': 'Will you help?', 'accept': 'Thanks', 'decline': 'Pity', 'complete': 'Well done'},
      'imported': <String, Object?>{'from': 'elsewhere'},
    },
  ),
  for (final String mode in const <String>['never', 'daily'])
    _quest(
      <Object?>[
        <String, Object?>{
          'objectives': <Object?>[
            <String, Object?>{'type': 'talk', 'npc': _smith},
          ],
        },
      ],
      <String, Object?>{
        'repeat': <String, Object?>{'mode': mode},
      },
    ),
];

String _entry(JsonMap quest, QuestPoint? point) {
  final ChestLayout window = journalWindow(
    point == null ? null : journalEntry(quest, point: point, npcName: _nameOf),
    finished: point is QuestFinished,
  );
  return chestSeen(window);
}

String _nameOf(String id) => 'the $id';

/// The way through the whole quest, each objective in its turn.
String _played(JsonMap quest) {
  final StringBuffer out = StringBuffer();
  void look(List<QuestMove> moves) {
    final QuestVisit visit = QuestVisit(quest, moves, nameOf: _nameOf, player: 'Steve');
    out
      ..writeAll(<String>[
        for (final QuestLine line in visit.lines) '${line.kind} ${line.text} ${line.item == null ? '' : '${line.item!.id} ${line.item!.components}'}',
      ], '\n')
      ..writeln()
      ..writeln('${visit.open} ${visit.counts}')
      ..writeln(_entry(quest, visit.point));
    // The marks over the heads of the NPCs, as the town and their pages show them.
    final Map<String, JsonMap> all = <String, JsonMap>{'town:bread': quest};
    final QuestLog log = switch (visit.point) {
      QuestAtStage(:final int stage) => QuestLog(active: <String, QuestProgress>{'town:bread': QuestProgress(stage, counts: visit.counts)}),
      QuestReady() => const QuestLog(active: <String, QuestProgress>{'town:bread': QuestProgress(9, ready: true)}),
      _ => const QuestLog(),
    };
    out.writeln(questMarks(all, log, takes: (String id, JsonMap quest) => log.active.isEmpty));
  }

  look(const <QuestMove>[QuestMove.decline()]);
  final List<QuestMove> moves = <QuestMove>[const QuestMove.accept()];
  look(moves);
  for (int step = 0; step < 40; step++) {
    final QuestVisit visit = QuestVisit(quest, moves, nameOf: _nameOf, player: 'Steve');
    if (visit.point is QuestReady) {
      moves.add(const QuestMove.turnIn());
    } else if (visit.open.isNotEmpty) {
      moves.add(QuestMove.done(visit.open.first));
    } else {
      break;
    }
    look(moves);
  }
  return '$out';
}

const String _decides = 'decides whether the giver offers it';

SeenKind questKind(Map<String, JsonMap> schemas) => SeenKind(
  'quest',
  schema: 'quest-v1.schema.json',
  schemas: schemas,
  examples: _quests,
  print: _played,
  samples: const <String, List<Object?>>{
    'item.id': <Object?>['minecraft:stone'],
  },
  unseen: const <String, String>{
    '*.revision': 'counts the edits',
    'quest.id': 'the name of the file',
    'quest.requirements*': _decides,
    'objective.world': 'the line of the game names only the place',
    'objective.radius': 'how near counts as being there',
    'quest.imported': 'what another plugin wrote, kept as it was',
  },
);
