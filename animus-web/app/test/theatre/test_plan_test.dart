import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/dry_run.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/playback.dart';
import 'package:animus_editor/screens/test/test_plan.dart';
import 'package:test/test.dart';

JsonMap _act(String capability, [JsonMap arguments = const <String, Object?>{}]) => <String, Object?>{
  'type': 'action',
  'capability': 'animus:$capability',
  'arguments': arguments,
};

JsonMap _behavior(List<JsonMap> main, {List<JsonMap> more = const <JsonMap>[]}) => <String, Object?>{
  'schemaVersion': 1,
  'id': 'a:b',
  'entry': 'main',
  'routines': <String, Object?>{
    'main': <String, Object?>{'type': 'sequence', 'steps': main},
    'more': <String, Object?>{'type': 'sequence', 'steps': more},
  },
  'triggers': <Object?>[
    <String, Object?>{'id': 'click', 'event': 'interaction'},
    <String, Object?>{'id': 'yes', 'event': 'dialogue_choice', 'dialogue': 'q', 'choice': 'yes', 'routine': 'more'},
  ],
};

final JsonMap _talk = _behavior(
  <JsonMap>[
    _act('say', const <String, Object?>{'text': '&aHello', 'bubbleTicks': 50}),
    const <String, Object?>{'type': 'wait', 'ticks': 30},
    _act('open-shop', const <String, Object?>{'shop': 'a:shop'}),
    _act('choices', const <String, Object?>{
      'id': 'q',
      'prompt': 'Buy?',
      'options': <Object?>[
        <String, Object?>{'id': 'yes', 'text': 'Yes'},
      ],
    }),
  ],
  more: <JsonMap>[
    _act('title', const <String, Object?>{'title': 'Deal'}),
  ],
);

String _name(DocumentKind kind, String id) => id;

void main() {
  final DryRunInputs asked = DryRunInputs.start('click');
  final DryRunSession question = dryRun(_talk, asked), answered = dryRun(_talk, asked.withAnswer('q', 'yes'));

  test('should play until the last thing that somebody sees has gone', () {
    expect(playLength(question), 52);
    expect(playLength(answered), 140);
    expect(playLength(question, settles: 90), 90);
    final DryRunSession short = dryRun(
      _behavior(<JsonMap>[
        _act('say', const <String, Object?>{'text': 'Hello'}),
      ]),
      asked,
    );
    expect(playLength(short), short.runs.single.ended);
  });

  test('should play an animation for as long as its clip takes at its speed', () {
    const StageEvent wave = StageEvent(5, 'n', 'play-animation', <String, Object?>{'animation': 'a:wave', 'speed': 2});
    expect(seenFor(wave, clip: (String animation) => animation == 'a:wave' ? 60 : null), 30);
    expect(seenFor(wave), 0);
  });

  test('should mark sentences, waits and events in the order of time', () {
    expect(
      <(double, String, PlayTone)>[for (final PlayMark each in playMarks(answered, _talk, _name)) (each.tick, each.words, each.tone)],
      <(double, String, PlayTone)>[
        (2, 'Hello', PlayTone.speech),
        (4, 'Waits 30 ticks (1.5s)', PlayTone.wait),
        (35, 'Open shop', PlayTone.event),
        (37, 'Buy?', PlayTone.speech),
        (40, 'Title: Deal', PlayTone.event),
      ],
    );
  });

  test('should keep the sentences when there are too many marks', () {
    final JsonMap many = _behavior(<JsonMap>[
      for (int at = 0; at < 80; at++) _act('play-sound', const <String, Object?>{'sound': 'block.note_block.harp'}),
      _act('say', const <String, Object?>{'text': 'Done'}),
    ]);
    expect(playMarks(dryRun(many, asked), many, _name).single.words, 'Done');
  });

  test('should have the shop open from its tick on, until the next run begins', () {
    expect(openedAt(question, 34), isNull);
    expect(openedAt(question, 35)!.event.values['id'], 'a:shop');
    expect(openedAt(answered, 40), isNull);
  });

  test('should open nothing here when another player gets the window', () {
    const String other = '00000000-0000-4000-8000-00000000000a';
    final JsonMap behavior = _behavior(<JsonMap>[
      _act('open-shop', const <String, Object?>{'shop': 'a:shop', 'player': other}),
    ]);
    expect(openedAt(dryRun(behavior, asked), 40), isNull);
  });

  test('should write what is said, what others read and what only a server does as lines', () {
    List<(String?, String)> lines(JsonMap step) {
      final JsonMap behavior = _behavior(<JsonMap>[step]);
      return <(String?, String)>[
        for (final DryRunStep each in dryRun(behavior, asked, plain: true).runs.single.steps)
          if (stepLine(each, behavior, _name, said: (String words) => '<Tom> $words') case (
            :final String? label,
            :final String words,
            quiet: _,
            wrong: _,
            item: _,
          ))
            (label, words),
      ];
    }

    expect(lines(_act('say', const <String, Object?>{'text': 'Hi'})), <(String?, String)>[(null, '<Tom> Hi')]);
    expect(lines(_act('say', const <String, Object?>{'text': 'Hi', 'audience': 'nearby', 'radius': 8})), <(String?, String)>[('8 blocks', '<Tom> Hi')]);
    expect(lines(_act('say', const <String, Object?>{'text': 'Hi', 'chat': false, 'bubbleTicks': 20})), <(String?, String)>[('Bubble', 'Hi')]);
    expect(lines(_act('title', const <String, Object?>{'title': 'Hi'})), <(String?, String)>[('Title', 'Hi')]);
    expect(lines(_act('give-item', const <String, Object?>{'item': 'minecraft:bread', 'amount': 2, 'name': 'Loaf'})), <(String?, String)>[
      (null, 'On the server only: Gives the player items: 2 bread named Loaf'),
    ]);
    expect(lines(_act('teleport', const <String, Object?>{'target': 'npc', 'x': 1, 'y': 64, 'z': 2, 'yaw': 90})), <(String?, String)>[
      (null, 'Teleports the NPC to 1, 64, 2, facing 90'),
    ]);
  });

  test('should tell the step that runs', () {
    expect(stepAt(question, 12)!.path, r'$.routines.main.steps[1]');
    expect(stepAt(question, 40)!.path, r'$.routines.main.steps[3]');
  });

  test('should offer a new roll only where something is random', () {
    expect(rolls(_talk), isFalse);
    expect(
      rolls(
        _behavior(<JsonMap>[
          _act('say', const <String, Object?>{'text': '{{ pick(["a", "b"]) }}'}),
        ]),
      ),
      isTrue,
    );
    expect(
      rolls(
        _behavior(<JsonMap>[
          _act('set-quest-state', const <String, Object?>{'name': 'q', 'random': 3}),
        ]),
      ),
      isTrue,
    );
  });
}
