import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/npc_health.dart' show HitOutcome;
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart' show NpcAct;
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/preview/npc_script.dart';
import 'package:animus_editor/screens/preview/npc_subject.dart';
import 'package:test/test.dart';

JsonMap _step(String capability, [JsonMap arguments = const <String, Object?>{}]) =>
    <String, Object?>{'type': 'action', 'capability': 'animus:$capability', 'arguments': arguments};

JsonMap _behavior(List<JsonMap> triggers, Map<String, List<JsonMap>> routines) => <String, Object?>{
      'schemaVersion': 1,
      'triggers': triggers,
      'routines': <String, Object?>{for (final MapEntry<String, List<JsonMap>> each in routines.entries) each.key: <String, Object?>{'type': 'sequence', 'steps': each.value}},
    };

JsonMap _click(String id, String routine, {String? action, Object? consume}) => <String, Object?>{'id': id, 'event': 'interaction', 'action': ?action, 'routine': routine, 'consume': ?consume};

final Map<String, JsonMap> _behaviors = <String, JsonMap>{
  'town:greet': _behavior(<JsonMap>[_click('click', 'main')], <String, List<JsonMap>>{
    'main': <JsonMap>[
      _step('animate', <String, Object?>{'animation': 'swing'}),
      _step('say', <String, Object?>{'text': 'Hello', 'bubbleTicks': 60}),
    ],
  }),
  'town:hum': _behavior(<JsonMap>[_click('click', 'main', action: 'any')], <String, List<JsonMap>>{
    'main': <JsonMap>[
      <String, Object?>{'type': 'wait', 'ticks': 5},
      _step('actionbar', <String, Object?>{'text': 'Hm'}),
    ],
  }),
  'town:gate': _behavior(<JsonMap>[_click('click', 'main', consume: 'true')], <String, List<JsonMap>>{
    'main': <JsonMap>[_step('say', <String, Object?>{'text': 'Closed'})],
  }),
  'town:ask': _behavior(<JsonMap>[
    _click('click', 'main'),
    <String, Object?>{'id': 'yes', 'event': 'dialogue_choice', 'dialogue': 'way', 'choice': 'yes', 'routine': 'yes'},
  ], <String, List<JsonMap>>{
    'main': <JsonMap>[
      _step('choices', <String, Object?>{
        'id': 'way',
        'prompt': 'Do you know the way?',
        'options': <Object?>[
          <String, Object?>{'id': 'yes', 'text': 'Yes'},
          <String, Object?>{'id': 'no', 'text': 'No'},
        ],
      }),
    ],
    'yes': <JsonMap>[_step('say', <String, Object?>{'text': 'Then go'})],
  }),
};

NpcScript? _pressed(JsonMap npc, {bool attack = false, Map<String, JsonMap> quests = const <String, JsonMap>{}, HitOutcome hit = HitOutcome.nothing, String? health}) => NpcScript.click(
      NpcSubject('town/guard', <String, Object?>{'type': 'minecraft:player', 'id': 'guard', 'name': 'Guard', ...npc}, null),
      attack: attack,
      find: (DocumentKind kind, String id) => kind == DocumentKind.behavior ? _behaviors[id] : null,
      names: (DocumentKind kind, String id) => id,
      quests: quests,
      hit: hit,
      health: health,
    );

List<String> _kinds(NpcScript script) => <String>[for (final StageEvent each in script.events) each.kind];

void main() {
  test('should have a row of its own only when there is time or words to show', () {
    expect(_pressed(const <String, Object?>{'modules': <String, Object?>{'animus:shop': <String, Object?>{'shop': 'town:bakery'}}})!.shows, isFalse);
    expect(_pressed(const <String, Object?>{}, attack: true, hit: HitOutcome.hurt, health: '1/2')!.shows, isTrue);
  });

  test('should do nothing when no one answers', () {
    expect(_pressed(const <String, Object?>{}), isNull);
    expect(_pressed(const <String, Object?>{'behaviors': <String>['town:greet']}, attack: true), isNull);
    expect(
      _pressed(const <String, Object?>{
        'clickRedirect': 'somebody',
        'behaviors': <String>['town:greet'],
      }),
      isNull,
    );
  });

  test('should play every behavior that a click starts, in the order of time', () {
    final NpcScript script = _pressed(const <String, Object?>{
      'behaviors': <String>['town:hum', 'town:greet'],
    })!;
    expect(_kinds(script), <String>['animate', 'say', 'actionbar']);
    final NpcAct act = script.theatre.at(5);
    expect(act.swing, isNotNull);
    expect(act.speech, 'Hello');
    expect(script.length, greaterThan(60));
    expect(script.turns, isFalse);
  });

  test('should write in the chat what is said and what else happens', () {
    final NpcScript script = _pressed(const <String, Object?>{
      'behaviors': <String>['town:hum', 'town:greet'],
    })!;
    expect(<(String?, bool)>[for (final ScriptLine each in script.lines) (each.label, each.words.contains('Hello'))], <(String?, bool)>[(null, true), ('Action bar', false)]);
    expect(script.lines.first.words, contains('Guard'));
  });

  test('should open the shop after the behaviors, unless one keeps the click', () {
    const JsonMap modules = <String, Object?>{
      'animus:shop': <String, Object?>{'shop': 'town:bakery'},
    };
    final NpcScript open = _pressed(const <String, Object?>{
      'behaviors': <String>['town:greet'],
      'modules': modules,
    })!;
    expect(open.openAt(0)?.values, <String, Object?>{'kind': 'shop', 'id': 'town:bakery'});
    final NpcScript kept = _pressed(const <String, Object?>{
      'behaviors': <String>['town:gate'],
      'modules': modules,
    })!;
    expect(kept.openAt(500), isNull);
  });

  test('should open what the GUI module names', () {
    final NpcScript script = _pressed(const <String, Object?>{
      'modules': <String, Object?>{
        'animus:gui': <String, Object?>{
          'open': <String, Object?>{'kind': 'menu', 'id': 'town:hub'},
        },
      },
    })!;
    expect(script.openAt(0)?.values, <String, Object?>{'kind': 'menu', 'id': 'town:hub'});
  });

  test('should say what the giver of a quest says, before the shop', () {
    final NpcScript script = _pressed(
      const <String, Object?>{
        'modules': <String, Object?>{
          'animus:shop': <String, Object?>{'shop': 'town:bakery'},
        },
      },
      quests: const <String, JsonMap>{
        'town:ring': <String, Object?>{'title': 'Lost ring', 'givers': <String>['guard'], 'stages': <Object?>[]},
      },
    )!;
    expect(_kinds(script).toSet(), <String>{'message'});
    expect('${script.events.first.values['text']}', contains('Lost ring'));
    expect(script.openAt(0), isNull);
  });

  test('should leave a quest that is only turned in here alone', () {
    expect(
      _pressed(const <String, Object?>{}, quests: const <String, JsonMap>{
        'town:ring': <String, Object?>{'title': 'Lost ring', 'givers': <String>['else'], 'turnIn': 'guard', 'stages': <Object?>[]},
      }),
      isNull,
    );
  });

  test('should seat a player who may ride or sit', () {
    expect(
      _pressed(const <String, Object?>{
        'modules': <String, Object?>{
          'animus:riding': <String, Object?>{'enabled': true},
        },
      })!.sits,
      isTrue,
    );
  });

  group('A question', () {
    test('should wait for an answer and go on after it', () {
      final NpcScript script = _pressed(const <String, Object?>{
        'behaviors': <String>['town:ask'],
      })!;
      expect(script.question?.options.length, 2);
      final NpcScript next = script.answer(0);
      expect(next.question, isNull);
      expect(_kinds(next), <String>['choices', 'say']);
      expect(next.begins, greaterThanOrEqualTo(0));
    });
  });

  group('A hit', () {
    test('should show red, and the health to the one who hit', () {
      final NpcScript script = _pressed(const <String, Object?>{}, attack: true, hit: HitOutcome.hurt, health: 'Guard 19/20')!;
      expect(script.theatre.at(3).hurt, 7);
      expect(script.events.any((StageEvent each) => each.kind == 'actionbar' && each.values['text'] == 'Guard 19/20'), isTrue);
      expect(script.deathAt(3), 0);
      expect(script.goneAt(30), isFalse);
    });

    test('should fall, go and come back', () {
      final NpcScript script = _pressed(const <String, Object?>{}, attack: true, hit: HitOutcome.dies)!;
      expect(script.deathAt(10), 10);
      expect(script.goneAt(19), isFalse);
      expect(script.goneAt(21), isTrue);
      expect(script.goneAt(script.length.toDouble()), isFalse);
      expect(script.deathAt(script.length.toDouble()), 0);
    });
  });
}
