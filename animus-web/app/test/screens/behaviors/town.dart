import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';

import '../../support/page.dart';

extension TownPage on TestPage {
  /// Opens the list of the field [field] and takes [name] from it, after
  /// [search] was typed.
  Future<void> pick(Pattern field, Pattern name, {String? search}) async {
    driver.button(field).first.tap();
    await settle();
    if (search != null) {
      driver.focused.edit(search);
      await settle();
    }
    driver.dialog().option(name).first.tap();
    await settle();
  }
}

/// Files for the tests of behaviors, by their place in the data folder.
Map<String, Uint8List> filesOf(Map<String, Object?> files) => <String, Uint8List>{for (final MapEntry<String, Object?> each in files.entries) each.key: utf8.encode(const JsonEncoder.withIndent('  ').convert(each.value))};

JsonMap say(String text, {int? bubble}) => <String, Object?>{'type': 'action', 'capability': 'animus:say', 'arguments': <String, Object?>{'text': text, 'bubbleTicks': ?bubble}};

JsonMap steps(List<Object?> all) => <String, Object?>{'type': 'sequence', 'steps': all};

JsonMap behavior(String id, {List<Object?> steps = const <Object?>[], JsonMap routines = const <String, Object?>{}, List<Object?>? triggers, JsonMap? variables, bool server = false}) => <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': id,
      if (server) 'server': true,
      'entry': 'main',
      'variables': ?variables,
      'routines': <String, Object?>{
        'main': <String, Object?>{'type': 'sequence', 'steps': steps},
        ...routines,
      },
      'triggers': triggers ??
          <Object?>[
            <String, Object?>{'id': 'click', 'event': 'interaction'},
          ],
    };

/// A guard who repeats himself, so it is no conversation.
JsonMap guard() => behavior(
      'town:guard',
      steps: <Object?>[
        say('Halt!'),
        <String, Object?>{'type': 'wait', 'ticks': 40},
        <String, Object?>{
          'type': 'condition',
          'capability': 'animus:flag-state',
          'arguments': <String, Object?>{'name': 'met'},
          'then': steps(<Object?>[say('Pass, friend.')]),
          'else': say('Who are you?'),
        },
        <String, Object?>{'type': 'repeat', 'count': 2, 'body': steps(<Object?>[say('Hm.')])},
      ],
      routines: <String, Object?>{'alarm': steps(<Object?>[say('Alarm!')])},
      variables: <String, Object?>{
        'count': <String, Object?>{'type': 'integer', 'initial': 0},
        'title': <String, Object?>{'type': 'string', 'initial': 'guard', 'scope': 'player', 'lifetime': 'persistent'},
      },
    );

Map<String, Uint8List> guardFiles() => filesOf(<String, Object?>{'behaviors/town/guard.json': guard()});

JsonMap ask(String id, String prompt, List<JsonMap> options) => <String, Object?>{
      'type': 'action',
      'capability': 'animus:choices',
      'arguments': <String, Object?>{'id': id, 'prompt': prompt, 'options': options},
    };

JsonMap option(String id, String text, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'id': id, 'text': text, ...more};

JsonMap answerTo(String dialogue, String choice, String routine) => <String, Object?>{'id': '$dialogue-$choice', 'event': 'dialogue_choice', 'dialogue': dialogue, 'choice': choice, 'routine': routine};

/// The baker greets, asks, and checks a quest at the end.
JsonMap bakerTalk() => behavior(
      'town:baker-talk',
      steps: <Object?>[
        say('Hello, {player_name}.'),
        ask('what', 'What brings you here?', <JsonMap>[option('bread', 'Bread'), option('work', 'Work')]),
      ],
      routines: <String, Object?>{
        'bread': steps(<Object?>[say('Coming right up.'), say('Two coins.')]),
      },
      triggers: <Object?>[
        <String, Object?>{'id': 'click', 'event': 'interaction'},
        answerTo('what', 'bread', 'bread'),
      ],
    );

/// An NPC of the folder town.
JsonMap npc(String id, String name, {List<String> behaviors = const <String>[]}) => <String, Object?>{
      'schemaVersion': 2,
      'revision': 1,
      'uuid': '00000000-0000-4000-8000-${id.codeUnits.fold(1, (int sum, int each) => sum * 31 % 999983 + each).toString().padLeft(12, '0')}',
      'id': id,
      'group': 'town',
      'name': name,
      'type': 'minecraft:player',
      'spawned': true,
      'position': <String, Object?>{'world': 'world', 'x': 10.5, 'y': 64, 'z': 20.5, 'yaw': 0, 'pitch': 0},
      if (behaviors.isNotEmpty) 'behaviors': behaviors,
    };

Map<String, Uint8List> bakerFiles() => filesOf(<String, Object?>{
      'behaviors/town/baker-talk.json': bakerTalk(),
      'npcs/town/baker.json': npc('baker', 'Baker', behaviors: <String>['town:baker-talk']),
      'npcs/town/smith.json': npc('smith', 'Smith'),
    });
