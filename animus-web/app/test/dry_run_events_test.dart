import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_facts.dart' show samplePlayerUuid;
import 'package:animus_editor/logic/offline/builtin_steps.dart';
import 'package:animus_editor/logic/offline/dry_run.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/preview.dart';

JsonMap _action(String capability, [JsonMap arguments = const <String, Object?>{}, JsonMap more = const <String, Object?>{}]) => <String, Object?>{
  'type': 'action',
  'capability': 'animus:$capability',
  'arguments': arguments,
  ...more,
};
JsonMap _wait(int ticks) => <String, Object?>{'type': 'wait', 'ticks': ticks};
JsonMap _say(String text) => _action('say', <String, Object?>{'text': text});

JsonMap _behavior(List<JsonMap> steps, {JsonMap variables = const <String, Object?>{}, List<Object?> triggers = const <Object?>[], bool server = false}) =>
    <String, Object?>{
      'id': 'example:test',
      'entry': 'main',
      if (server) 'server': true,
      'variables': variables,
      'triggers': triggers,
      'routines': <String, Object?>{
        'main': <String, Object?>{'type': 'sequence', 'steps': steps},
      },
    };

DryRunSession _play(List<JsonMap> steps, {JsonMap variables = const <String, Object?>{}, DryRunAround around = const DryRunAround(), int seed = 7}) =>
    dryRun(_behavior(steps, variables: variables), DryRunInputs.start(null).withSeed(seed), around: around);

List<String> _texts(DryRunSession session) => <String>[
  for (final DryRunRun run in session.runs)
    for (final DryRunStep step in run.steps) step.speech ?? step.text,
];
List<(int, String)> _seen(DryRunSession session) => <(int, String)>[for (final StageEvent event in session.events) (event.tick, event.kind)];

void main() {
  test('should tell what players see with the tick it happens on', () {
    final DryRunSession session = _play(<JsonMap>[_say('One'), _wait(20), _say('Two')]);
    expect(_seen(session), <(int, String)>[(2, 'say'), (25, 'say')], reason: 'an answer takes a tick, and so does every step');
    expect(<int>[for (final DryRunStep step in session.runs.single.steps) step.tick], <int>[2, 4, 25]);
    expect(session.events.first.values, <String, Object?>{'player': samplePlayerUuid, 'text': 'One', 'chat': true});
    expect(session.runs.single.ended, greaterThan(25));
  });

  test('should go on counting where the last run ended', () {
    final DryRunSession session = dryRun(_behavior(<JsonMap>[_say('Hello')]), DryRunInputs.start(null).withTrigger(null));
    expect(session.runs.last.started, session.runs.first.ended);
    expect(session.events.last.tick, greaterThan(session.runs.first.ended));
  });

  test('should know every capability of the plugin and every one that players see', () {
    final Set<String> left = BuiltinSteps.capabilities.toSet(), silent = <String>{};
    for (final PreviewCase entry in previewCases('builtin-steps')) {
      final JsonMap input = entry.input;
      if (input['server'] == true) continue;
      final String capability = asString(input['capability'])!;
      final bool condition = BuiltinSteps.knows(capability, condition: true);
      final DryRunSession session = _play(<JsonMap>[
        <String, Object?>{'type': condition ? 'condition' : 'action', 'capability': capability, 'arguments': input['arguments']},
      ]);
      final DryRunStep step = session.runs.single.steps.first;
      expect(step.outcome == DryRunOutcome.problem, entry.output['refused'] == 'location-syntax', reason: '${entry.name}: ${step.text}');
      if (step.outcome == DryRunOutcome.problem) continue;
      expect(step.text, isNot(contains('module')), reason: entry.name);
      expect(step.text, isNot(contains('null')), reason: entry.name);
      expect(step.outcome == DryRunOutcome.assumed, assumedConditions.containsKey(capability), reason: entry.name);
      if (session.events.isEmpty && !condition) silent.add(capability);
      left.remove(capability);
    }
    expect(left, isEmpty);
    expect(silent, <String>{'animus:set-flag', 'animus:set-quest-state', 'animus:advance-quest-state'});
    expect(BuiltinSteps.capabilities, containsAll(<String>[...serverOnlyCapabilities.keys, ...assumedConditions.keys]));
  });

  test('should give every event the values the plugin gives it', () {
    final JsonMap triggers = asMap(asMap(readJson('generated/completions.json'))['triggers']);
    for (final MapEntry<String, Object?> event in triggers.entries) {
      final JsonMap spec = asMap(event.value), types = asMap(spec['contextTypes']);
      final Map<String, Object?> sample = sampleContext(<String, Object?>{'event': event.key});
      expect(sample.keys.toSet(), types.keys.toSet(), reason: event.key);
      for (final MapEntry<String, Object?> value in sample.entries) {
        final String type = switch (value.value) {
          bool() => 'boolean',
          num() => 'number',
          String() => 'text',
          List<Object?>() => 'list',
          _ => 'map',
        };
        expect(type, types[value.key], reason: '${event.key} ${value.key}');
      }
      if (event.key == 'dialogue_choice' || event.key == 'damage') continue;
      final DryRunStart start = dryRunStarts(<String, Object?>{
        'triggers': <Object?>[
          <String, Object?>{'id': 'a', 'event': event.key},
        ],
      }).first;
      expect(start.carriesPlayer, spec['carriesPlayer'], reason: event.key);
    }
  });

  test('should let a step wait for a walk as long as the way takes', () {
    List<JsonMap> steps(double x, {double? speed, int? timeout}) => <JsonMap>[
      _action('navigate', <String, Object?>{'x': x, 'y': 64, 'z': 0, 'wait': true, 'speed': ?speed, 'timeoutTicks': ?timeout}),
      _say('There'),
    ];
    int walked(DryRunSession session) => session.events.last.tick - session.events.first.tick;
    const DryRunAround home = DryRunAround(npc: <double>[0, 64, 0]);
    final int none = walked(_play(steps(0), around: home));
    expect(walked(_play(steps(8), around: home)) - none, 80, reason: 'two blocks a second');
    expect(walked(_play(steps(8, speed: 4), around: home)) - none, 40);
    expect(walked(_play(steps(8000))) - none, DryRunAround.unknownWalk, reason: 'nobody knows where the NPC starts');
    expect(_texts(_play(steps(500), around: home)).last, 'The NPC does not arrive in time. The server fails the run here.');
    expect(walked(_play(steps(500, timeout: 6000), around: home)) - none, 5000);
  });

  test('should take the length of a route or recording from the caller', () {
    final DryRunAround around = DryRunAround(lasts: (DocumentKind kind, String id) => kind == DocumentKind.recording && id == 'dance' ? 90 : null);
    int waited(String id) {
      final List<StageEvent> events = _play(<JsonMap>[
        _action('play-recording', <String, Object?>{'recording': id, 'wait': true}),
        _say('Done'),
      ], around: around).events;
      return events.last.tick - events.first.tick;
    }

    expect(waited('dance') - waited('other'), 90 - DryRunAround.unknownWalk);
  });

  test('should walk to the anchors of the NPC', () {
    const DryRunAround around = DryRunAround(
      anchors: <String, ({List<double> at, double? yaw})>{
        'door': (at: <double>[3, 64, 4], yaw: 90),
      },
    );
    final DryRunSession session = _play(<JsonMap>[
      _action('navigate', <String, Object?>{'anchor': 'door'}),
    ], around: around);
    expect(session.events.single.values['at'], <double>[3, 64, 4]);
    expect(session.runs.single.steps.single.text, startsWith('Walks to anchor door.'));
    expect(
      _texts(
        _play(<JsonMap>[
          _action('navigate', <String, Object?>{'anchor': 'gate'}),
        ], around: around),
      ).single,
      'The NPC has no anchor gate. The server fails the run here.',
    );
    expect(
      _play(<JsonMap>[
        _action('navigate', <String, Object?>{'anchor': 'gate'}),
      ]).events,
      hasLength(1),
    );
  });

  test('should show a sidebar as its lines come and go', () {
    final DryRunSession session = _play(<JsonMap>[
      _action('sidebar', <String, Object?>{
        'title': 'Town',
        'lines': <Object?>['a'],
      }),
      _action('sidebar', <String, Object?>{
        'operation': 'add',
        'lines': <Object?>['b'],
      }),
      _action('sidebar', <String, Object?>{'operation': 'remove'}),
    ]);
    expect(
      <Object?>[for (final StageEvent event in session.events) event.values['lines']],
      <Object?>[
        <String>['a'],
        <String>['a', 'b'],
        null,
      ],
    );
    expect(_texts(session), <String>['Shows the sidebar Town: a.', 'Shows the sidebar Town: a, b.', 'Takes the sidebar away.']);
  });

  test('should forget a flag when its time is over', () {
    JsonMap check() => <String, Object?>{
      'type': 'condition',
      'capability': 'animus:flag-state',
      'arguments': <String, Object?>{'name': 'met'},
      'then': _say('Yes'),
      'else': _say('No'),
    };
    final DryRunSession session = _play(<JsonMap>[
      _action('set-flag', <String, Object?>{'name': 'met', 'expireSeconds': 2}),
      check(),
      _wait(40),
      check(),
    ]);
    expect(<Object?>[for (final StageEvent event in session.events) event.values['text']], <String>['Yes', 'No']);
    expect(session.state, isEmpty);
  });

  test('should make the same random choices for the same seed', () {
    final List<JsonMap> steps = <JsonMap>[
      _action('set-quest-state', <String, Object?>{'name': 'dice', 'random': 1000}),
    ];
    Object? stage(int seed) => _play(steps, seed: seed).state['quest dice (player)'];
    expect(stage(3), stage(3));
    expect(<Object?>{for (int seed = 0; seed < 5; seed++) stage(seed)}, hasLength(greaterThan(1)));
  });

  test('should show branches one after another though they run at once', () {
    final DryRunSession session = _play(<JsonMap>[
      <String, Object?>{
        'type': 'parallel',
        'branches': <Object?>[
          <String, Object?>{
            'type': 'sequence',
            'steps': <Object?>[_wait(20), _say('Slow')],
          },
          _say('Quick'),
        ],
      },
      _say('Both'),
    ]);
    expect(_texts(session), <String>[
      'Branch 1 of 2, at the same time as the others.',
      'Waits 20 ticks (1s).',
      'Slow',
      'Branch 2 of 2, at the same time as the others.',
      'Quick',
      'Both',
    ]);
    expect(<Object?>[for (final StageEvent event in session.events) event.values['text']], <String>['Quick', 'Slow', 'Both']);
  });

  test('should fail where the plugin does when two branches change one variable', () {
    JsonMap set(int value) => <String, Object?>{'type': 'set', 'variable': 'n', 'value': value};
    final DryRunSession session = _play(
      <JsonMap>[
        <String, Object?>{
          'type': 'parallel',
          'branches': <Object?>[set(1), set(2)],
        },
      ],
      variables: const <String, Object?>{
        'n': <String, Object?>{'type': 'integer', 'initial': 0},
      },
    );
    expect(_texts(session).last, 'Two branches change n. The server fails the run here.');
  });

  test('should refuse what needs a player when nobody started the run', () {
    final JsonMap behavior = _behavior(
      <JsonMap>[_say('Hello')],
      triggers: <Object?>[
        <String, Object?>{'id': 'clock', 'event': 'timer', 'intervalTicks': 20},
      ],
    );
    final DryRunSession session = dryRun(behavior, DryRunInputs.start('clock'));
    expect(session.events, isEmpty);
    expect(_texts(session), <String>['No player started this, and the step needs one. The server fails the run here.']);
  });

  test('should refuse words with spaces in a command as the plugin does', () {
    DryRunSession run(String text) => _play(
      <JsonMap>[
        _action(
          'command',
          const <String, Object?>{'command': null},
          const <String, Object?>{
            'templates': <String, Object?>{'/command': 'give {{ who }} bread'},
          },
        ),
      ],
      variables: <String, Object?>{
        'who': <String, Object?>{'type': 'string', 'initial': text},
      },
    );
    expect(run('Steve').runs.single.steps.single.text, 'Runs a server command: /give Steve bread. Server only; not run.');
    expect(run('Steve and Alex').runs.single.steps.single.text, contains('unless rawTextBehaviors'));
    expect(run('Steve and Alex').events, isEmpty);
  });

  test('should store what every step answers', () {
    final DryRunSession session = _play(
      <JsonMap>[
        _action('navigate', const <String, Object?>{'x': 1, 'y': 64, 'z': 1}, const <String, Object?>{'result': 'out'}),
        <String, Object?>{
          'type': 'set',
          'variable': 'route',
          'value': <String, Object?>{'expression': 'out.route'},
        },
      ],
      variables: const <String, Object?>{
        'out': <String, Object?>{'type': 'map', 'initial': <String, Object?>{}},
        'route': <String, Object?>{'type': 'string', 'initial': ''},
      },
    );
    expect(_texts(session).last, 'Sets route to "walk-1".');
  });
}
