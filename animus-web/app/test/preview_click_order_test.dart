import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/click_answers.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  Iterable<ClickPart> parts({required bool attack, bool sneaking = false}) =>
      clickSteps(asMap(entry.input['npc']), attack: attack, sneaking: sneaking, behaviors: const <String, JsonMap>{}).map((ClickStep step) => step.part);
  switch (entry.input['do']) {
    case 'order':
      final List<ClickTaker> takers = clickOrder(
        attack: entry.flag('attack'),
        sneaking: entry.flag('sneaking'),
        mainHand: entry.flag('mainHand'),
        own: entry.flag('own'),
      );
      return <String, Object?>{
        'takers': <Object?>[for (final ClickTaker taker in takers) taker.name],
      };
    case 'trigger':
      return <String, Object?>{
        'accepts': <Object?>[
          for (final String pressed in const <String>['interact', 'attack', 'drop', 'swap_hands'])
            for (final bool sneaking in const <bool>[false, true])
              if (clickStarts(entry.input['action']! as String, pressed, sneaking: sneaking)) '${sneaking ? 'sneaking ' : ''}$pressed',
        ],
      };
    case 'opens':
      final Iterable<ClickPart> reached = parts(attack: entry.flag('attack'));
      return <String, Object?>{'shop': reached.contains(ClickPart.shop), 'gui': reached.contains(ClickPart.gui)};
    default:
      return <String, Object?>{'sits': parts(attack: false, sneaking: entry.flag('sneaking')).contains(ClickPart.seat)};
  }
}

void main() {
  test('should ask about a click in the order of the plugin', () => comparePreview('click-order', _answer));

  test('should list all that a click reaches, the pause of the route first', () {
    final JsonMap npc = <String, Object?>{
      'behaviors': <Object?>['town:greet', 'town:gate', 'town:none'],
      'modules': <String, Object?>{
        'animus:navigation': <String, Object?>{
          'pause': <String, Object?>{'onClick': true},
        },
        'animus:hire': <String, Object?>{},
        'animus:shop': <String, Object?>{'shop': 'town:bakery'},
        'animus:riding': <String, Object?>{'enabled': true},
        'animus:seat': <String, Object?>{},
      },
    };
    JsonMap started(String action, {bool consume = false}) => <String, Object?>{
      'triggers': <Object?>[
        <String, Object?>{'id': 'click', 'event': 'interaction', 'action': action, if (consume) 'consume': 'true'},
      ],
    };
    final Map<String, JsonMap> behaviors = <String, JsonMap>{'town:greet': started('interact'), 'town:gate': started('sneak_interact', consume: true)};
    List<String> reached({bool attack = false, bool sneaking = false, bool own = true}) => <String>[
      for (final ClickStep step in clickSteps(npc, attack: attack, sneaking: sneaking, own: own, behaviors: behaviors, quests: <String>{'town:herbs'}))
        '${step.part.name} ${step.id}${step.consumes ? ' consumes' : ''}'.trim(),
    ];
    expect(reached(), <String>['pause', 'behavior town:greet', 'hire', 'quest town:herbs', 'shop town:bakery', 'ride', 'seat']);
    expect(reached(sneaking: true), <String>['pause', 'behavior town:greet', 'behavior town:gate consumes', 'hire', 'quest town:herbs', 'shop town:bakery']);
    expect(reached(own: false), <String>['pause', 'behavior town:greet', 'hire', 'quest town:herbs', 'shop town:bakery']);
    expect(reached(attack: true), isEmpty);
  });
}
