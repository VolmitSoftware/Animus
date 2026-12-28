import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_facts.dart' show sampleFacts, samplePlayerUuid;
import 'package:animus_editor/logic/inspect/behavior_rules.dart';
import 'package:animus_editor/logic/inspect/completion_catalog.dart' show TriggerSpec;
import 'package:animus_editor/logic/inspect/inspect_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';

import 'behavior_seen.dart';
import 'settings_walk.dart';

const String _other = '00000000-0000-4000-8000-00000000000a';

JsonMap _act(String capability, [JsonMap arguments = const <String, Object?>{}, JsonMap more = const <String, Object?>{}]) => <String, Object?>{
  'type': 'action',
  'capability': 'animus:$capability',
  'arguments': arguments,
  ...more,
};

JsonMap _if(String capability, [JsonMap arguments = const <String, Object?>{}]) => <String, Object?>{
  'type': 'condition',
  'capability': 'animus:$capability',
  'arguments': arguments,
  'then': _say('yes'),
  'else': _say('no'),
};

JsonMap _say(String text) => _act('say', <String, Object?>{'text': text});

JsonMap _steps(List<Object?> all) => <String, Object?>{'type': 'sequence', 'steps': all};

JsonMap _wait(int ticks) => <String, Object?>{'type': 'wait', 'ticks': ticks};

JsonMap _behavior(List<Object?> steps, {JsonMap routines = const <String, Object?>{}, JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'schemaVersion': 1,
  'revision': 1,
  'id': 'town:deal',
  'entry': 'main',
  'routines': <String, Object?>{'main': _steps(steps), ...routines},
  ...more,
};

JsonMap _at(num x, num y, num z) => <String, Object?>{'x': x, 'y': y, 'z': z};

const JsonMap _loaf = <String, Object?>{
  'item': 'minecraft:bread',
  'amount': 2,
  'name': 'Loaf',
  'lore': <Object?>['Warm'],
  'enchantments': <String, Object?>{'minecraft:sharpness': 2},
};

const List<Object?> _cost = <Object?>[
  <String, Object?>{
    'item': <String, Object?>{'id': 'minecraft:emerald', 'count': 1, 'components': '[custom_name="Old"]'},
    'amount': 3,
  },
];

final JsonMap _question = _act('choices', const <String, Object?>{
  'id': 'deal',
  'prompt': 'Deal?',
  'lifetimeSeconds': 20,
  'options': <Object?>[
    <String, Object?>{'id': 'yes', 'text': 'Yes', 'color': 'green', 'hover': 'Take it', 'style': 'bold'},
    <String, Object?>{'id': 'no', 'text': 'No'},
  ],
});

/// Each action with all of its settings, next to those that it needs.
final List<List<Object?>> _actions = <List<Object?>>[
  <Object?>[
    _act('say', const <String, Object?>{'text': 'Hello', 'audience': 'nearby', 'radius': 8, 'bubbleTicks': 30, 'chat': true}),
  ],
  <Object?>[
    _act('say', const <String, Object?>{'text': 'Hello {player_name}', 'player': _other}),
  ],
  <Object?>[
    _act('title', const <String, Object?>{'title': 'Hello', 'subtitle': 'there', 'fadeIn': 5, 'stay': 20, 'fadeOut': 5, 'player': _other}),
  ],
  <Object?>[
    _act('title', const <String, Object?>{'title': 'Hello', 'subtitle': 'there', 'fadeIn': 5, 'stay': 20, 'fadeOut': 5}),
  ],
  <Object?>[
    _act('actionbar', const <String, Object?>{'text': 'Bar'}),
  ],
  <Object?>[
    _act('bossbar', const <String, Object?>{'id': 'lane', 'title': 'Lane', 'progress': .4, 'color': 'red', 'style': 'solid'}),
    _wait(20),
    _act('bossbar', const <String, Object?>{'id': 'lane', 'operation': 'remove'}),
  ],
  <Object?>[
    _act('sidebar', const <String, Object?>{
      'title': 'Town',
      'lines': <Object?>['One', 'Two'],
    }),
    _wait(20),
    _act('sidebar', const <String, Object?>{
      'operation': 'set_line',
      'line': 2,
      'lines': <Object?>['Three'],
    }),
  ],
  <Object?>[
    _act('sidebar', const <String, Object?>{
      'title': 'Town',
      'lines': <Object?>['One'],
    }),
    _act('sidebar', const <String, Object?>{
      'operation': 'add',
      'title': 'Other',
      'lines': <Object?>['Two'],
    }),
  ],
  <Object?>[
    _act('sidebar', const <String, Object?>{
      'title': 'Town',
      'lines': <Object?>['One'],
    }),
    _wait(5),
    _act('sidebar', const <String, Object?>{'operation': 'remove'}),
  ],
  <Object?>[
    _act('message', const <String, Object?>{'text': 'Hello', 'to': 'all'}),
  ],
  for (final String to in const <String>['trigger', 'nearby'])
    <Object?>[
      _act('message', <String, Object?>{'text': 'Hello', 'to': to, if (to == 'nearby') 'radius': 8 else 'player': _other}),
    ],
  <Object?>[_question],
  for (final (String capability, JsonMap what) in const <(String, JsonMap)>[
    ('play-sound', <String, Object?>{'sound': 'minecraft:entity.villager.yes'}),
    ('spawn-particle', <String, Object?>{'particle': 'minecraft:heart'}),
  ])
    <Object?>[_act(capability, what)],
  for (final String at in const <String>['npc', 'player']) ...<List<Object?>>[
    <Object?>[
      _act('play-sound', <String, Object?>{
        'sound': 'minecraft:entity.villager.yes',
        'volume': .5,
        'pitch': 1.5,
        'at': at,
        if (at == 'player') 'atPlayer': _other,
        'audience': 'nearby',
        'radius': 8,
      }),
    ],
    <Object?>[
      _act('spawn-particle', <String, Object?>{
        'particle': 'minecraft:heart',
        'count': 4,
        'spread': .5,
        'height': 1,
        'at': at,
        if (at == 'player') 'atPlayer': _other,
        'audience': 'nearby',
        'radius': 8,
      }),
    ],
  ],
  <Object?>[
    _act('explode', <String, Object?>{..._at(1, 64, 1), 'world': 'world', 'power': 1, 'fire': true, 'breakBlocks': true}),
  ],
  <Object?>[
    _act('explode', const <String, Object?>{'location': '1,64,1,world'}),
  ],
  <Object?>[_act('look', _at(2, 64, 2))],
  <Object?>[
    _act('look', const <String, Object?>{'location': '2,64,2'}),
  ],
  <Object?>[
    _act('look', const <String, Object?>{'target': 'player'}),
  ],
  <Object?>[
    _act('look-close', const <String, Object?>{'enabled': true, 'range': 8, 'lineOfSight': true}),
    _wait(40),
  ],
  <Object?>[
    _act('pose', const <String, Object?>{'pose': 'left'}),
  ],
  <Object?>[
    _act('animate', const <String, Object?>{'animation': 'swing'}),
    _wait(20),
  ],
  <Object?>[
    _act('animate', const <String, Object?>{'animation': 'use_item'}),
    _wait(5),
    _act('animate', const <String, Object?>{'animation': 'stop_using_item'}),
    _wait(20),
  ],
  <Object?>[
    _act('animate', const <String, Object?>{'animation': 'sit'}),
    _wait(5),
    _act('animate', const <String, Object?>{'animation': 'stand'}),
    _wait(20),
  ],
  <Object?>[
    _act('navigate', <String, Object?>{..._at(2, 64, 2), 'mode': 'walk', 'speed': 2, 'wait': true, 'timeoutTicks': 200}),
    _say('there'),
  ],
  for (final (String key, String value) in const <(String, String)>[('route', 'round'), ('anchor', 'door'), ('location', '2,64,2')])
    <Object?>[
      _act('navigate', <String, Object?>{key: value}),
      _wait(60),
    ],
  <Object?>[_act('navigate', _at(3, 64, 0)), _wait(10), _act('stop-navigation'), _wait(20), _act('resume-patrol'), _wait(60)],
  <Object?>[
    _act('play-recording', const <String, Object?>{'recording': 'dance', 'playback': 'once', 'wait': true, 'timeoutTicks': 200}),
    _say('done'),
  ],
  <Object?>[
    _act('play-recording', const <String, Object?>{'recording': 'dance', 'playback': 'once'}),
    _wait(200),
  ],
  <Object?>[
    _act('set-appearance', <String, Object?>{'name': 'Miller', 'skin': 'a' * 64}),
    _wait(10),
    _act('set-appearance', const <String, Object?>{'reset': true}),
  ],
  <Object?>[
    _act('set-equipment', const <String, Object?>{'slot': 'main_hand', 'item': 'minecraft:iron_sword'}),
  ],
  <Object?>[
    _act('set-attribute', const <String, Object?>{'attribute': 'scale', 'value': 1.5}),
    _wait(10),
    _act('set-attribute', const <String, Object?>{'attribute': 'scale', 'reset': true}),
  ],
  <Object?>[
    _act('play-animation', const <String, Object?>{'animation': 'town:cart/bob', 'speed': 1, 'loop': 'loop', 'layer': 0}),
    _wait(45),
    _act('stop-animation', const <String, Object?>{'layer': 0, 'fadeTicks': 10}),
    _wait(20),
  ],
  <Object?>[
    _act('combat-control', const <String, Object?>{'operation': 'target', 'target': 'player'}),
  ],
  <Object?>[
    _act('combat-control', const <String, Object?>{'operation': 'guard'}),
  ],
  <Object?>[
    _act('build', <String, Object?>{
      'operation': 'start',
      'schematic': 'house.schem',
      ..._at(1, 64, 1),
      'rotation': 90,
      'mirror': 'x',
      'anchor': 'center',
      'pattern': 'spiral',
      'materials': 'creative',
      'excavate': true,
      'ignoreAir': true,
      'ignoreLiquids': true,
    }),
  ],
  <Object?>[
    _act('build', const <String, Object?>{'operation': 'start', 'schematic': 'house.schem', 'location': '1,64,1'}),
  ],
  <Object?>[
    _act('build', const <String, Object?>{'operation': 'pause'}),
  ],
  <Object?>[
    _act('open-shop', const <String, Object?>{'shop': 'town:bakery'}),
  ],
  <Object?>[
    _act('open-gui', const <String, Object?>{'gui': 'town:hub', 'kind': 'inventory'}),
  ],
  <Object?>[
    _act('open-gui', const <String, Object?>{'gui': 'hub', 'kind': 'gloss'}),
  ],
  <Object?>[
    _act('command', const <String, Object?>{'command': 'spawn', 'as': 'console'}),
  ],
  <Object?>[
    _act('command', const <String, Object?>{
      'command': 'spawn',
      'as': 'player',
      'asOperator': true,
      'permissions': <Object?>['town.spawn'],
      'permissionTicks': 40,
    }),
  ],
  for (final String target in const <String>['npc', 'player'])
    <Object?>[
      _act('teleport', <String, Object?>{'target': target, ..._at(1, 64, 2), 'world': 'world', 'yaw': 90, 'pitch': 10}),
      _wait(10),
    ],
  <Object?>[
    _act('teleport', const <String, Object?>{'target': 'npc', 'to': 'player'}),
    _wait(10),
  ],
  for (final (String key, String value) in const <(String, String)>[('to', 'npc'), ('anchor', 'door'), ('location', '1,64,2,world')])
    <Object?>[
      _act('teleport', <String, Object?>{if (key == 'anchor') 'target': 'npc', key: value}),
      _wait(10),
    ],
  <Object?>[_act('give-item', _loaf)],
  <Object?>[
    _act('give-item', const <String, Object?>{'stack': _loaf}),
  ],
  <Object?>[
    _act('take-item', const <String, Object?>{'item': 'minecraft:bread', 'amount': 2}),
  ],
  <Object?>[
    _act('give-book', const <String, Object?>{
      'title': 'Bread',
      'author': 'Baker',
      'pages': <Object?>['Flour', 'Water'],
    }),
  ],
  <Object?>[
    _act('charge', const <String, Object?>{'money': 5, 'levels': 2, 'items': _cost, 'match': 'strict'}),
  ],
  <Object?>[
    _act('set-flag', const <String, Object?>{'name': 'met', 'scope': 'player', 'value': true, 'expireSeconds': 60, 'player': _other}),
  ],
  <Object?>[
    _act('set-flag', const <String, Object?>{'name': 'met', 'scope': 'npc', 'value': 1, 'npc': _other}),
    _act('set-flag', const <String, Object?>{'name': 'seen', 'scope': 'npc', 'value': 1}),
    _act('set-flag', const <String, Object?>{'name': 'seen', 'scope': 'npc', 'clear': true}),
  ],
  <Object?>[
    _act('set-quest-state', const <String, Object?>{'name': 'bread', 'scope': 'player', 'value': 2}),
    _act('advance-quest-state', const <String, Object?>{'name': 'bread', 'scope': 'player', 'by': 3, 'maximum': 4}),
  ],
  <Object?>[
    _act('set-quest-state', const <String, Object?>{'name': 'bread', 'random': 5}),
  ],
  <Object?>[
    _act('start-quest', const <String, Object?>{'quest': 'bread', 'force': true}),
    _act('advance-quest', const <String, Object?>{'quest': 'bread', 'stage': 2}),
    _act('quest-objective', const <String, Object?>{'quest': 'bread', 'objective': 'flour', 'amount': 2}),
    _act('complete-quest', const <String, Object?>{'quest': 'bread', 'rewards': false}),
  ],
  <Object?>[
    _act('ray-trace', const <String, Object?>{'range': 10}, const <String, Object?>{'result': 'kept'}),
    _act('read-block', const <String, Object?>{'location': '1,64,1,world'}, const <String, Object?>{'result': 'kept'}),
    _act('read-inventory', const <String, Object?>{}, const <String, Object?>{'result': 'kept'}),
  ],
];

final List<JsonMap> _conditions = <JsonMap>[
  _if('can-afford', const <String, Object?>{'money': 5, 'levels': 2, 'items': _cost, 'match': 'strict'}),
  _if('can-fit', _loaf),
  _if('can-fit', const <String, Object?>{'stack': _loaf}),
  _if('commands-allowed'),
  _if('has-permission', const <String, Object?>{'permission': 'town.vip'}),
  _if('npc-state', const <String, Object?>{'spawned': true, 'minimumHealth': 1, 'maximumHealth': 5}),
  _if('player-in-range', const <String, Object?>{'radius': 5, 'anyPlayer': true}),
  _if('quest-status', const <String, Object?>{'quest': 'bread', 'status': 'active'}),
];

/// What is kept between two steps, with the steps that read it.
final List<List<Object?>> _kept = <List<Object?>>[
  <Object?>[
    _act('set-flag', const <String, Object?>{'name': 'met', 'scope': 'player', 'value': 2}),
    _if('flag-state', const <String, Object?>{'name': 'met', 'scope': 'player', 'value': 2}),
    _if('flag-state', const <String, Object?>{'name': 'met', 'scope': 'player', 'value': 2, 'player': _other}),
    _act('set-flag', const <String, Object?>{'name': 'seen', 'scope': 'npc', 'value': 2}),
    _if('flag-state', const <String, Object?>{'name': 'seen', 'scope': 'npc', 'value': 2, 'npc': _other}),
  ],
  <Object?>[
    _act('set-quest-state', const <String, Object?>{'name': 'bread', 'scope': 'player', 'value': 2}),
    _if('quest-state', const <String, Object?>{'name': 'bread', 'scope': 'player', 'equals': 2}),
    _if('quest-state', const <String, Object?>{'name': 'bread', 'scope': 'player', 'atLeast': 2, 'atMost': 3}),
  ],
];

JsonMap _variable(String type, Object? initial, {String? scope}) => <String, Object?>{
  'type': type,
  'initial': initial,
  'scope': ?scope,
  if (scope != null && scope != 'execution') 'lifetime': 'persistent',
};

/// Says what a variable holds.
JsonMap _reads(String expression) => _act(
  'say',
  const <String, Object?>{'text': null},
  <String, Object?>{
    'templates': <String, Object?>{'/text': '{{ $expression }}'},
  },
);

/// Every kind of step in one behavior.
final JsonMap _flow = _behavior(
  <Object?>[
    <String, Object?>{'type': 'set', 'variable': 'count', 'value': 3},
    <String, Object?>{'type': 'wait', 'ticks': 5},
    <String, Object?>{
      'type': 'repeat',
      'count': <String, Object?>{'expression': '3'},
      'maximum': 5,
      'index': 'pass',
      'body': _steps(<Object?>[
        <String, Object?>{
          'type': 'condition',
          'expression': 'pass == 1',
          'then': <String, Object?>{'type': 'continue'},
          'else': _say('No.'),
        },
        _reads('pass'),
      ]),
    },
    <String, Object?>{
      'type': 'foreach',
      'list': <String, Object?>{'variable': 'goods'},
      'as': 'each',
      'index': 'pass',
      'key': 'word',
      'maximum': 5,
      'body': _steps(<Object?>[_reads('each'), _reads('pass'), _reads('word')]),
    },
    <String, Object?>{
      'type': 'while',
      'expression': 'count > 1',
      'maximum': 5,
      'body': _steps(<Object?>[
        _reads('count'),
        <String, Object?>{
          'type': 'set',
          'variable': 'count',
          'value': <String, Object?>{'expression': 'count - 1'},
        },
        <String, Object?>{
          'type': 'condition',
          'expression': 'count < 0',
          'then': <String, Object?>{'type': 'break'},
        },
      ]),
    },
    <String, Object?>{
      'type': 'parallel',
      'branches': <Object?>[_say('left'), _say('right')],
    },
    <String, Object?>{
      'type': 'call',
      'routine': 'sum',
      'arguments': <String, Object?>{'count': 4},
      'result': 'word',
      'player': <String, Object?>{'template': samplePlayerUuid},
      'npc': <String, Object?>{'template': sampleFacts['npc.uuid']},
    },
    _reads('word'),
    _act(
      'title',
      const <String, Object?>{'title': null, 'subtitle': null, 'stay': null},
      const <String, Object?>{
        'bindings': <String, Object?>{
          '/title': <String, Object?>{'variable': 'word'},
        },
        'expressions': <String, Object?>{'/stay': 'count + 20'},
        'templates': <String, Object?>{'/subtitle': 'for {{ count }}'},
      },
    ),
    for (final (String field, Object? fills) in const <(String, Object?)>[
      ('templates', 'town.{{ word }}'),
      ('expressions', 'word'),
      ('bindings', <String, Object?>{'variable': 'word'}),
    ])
      <String, Object?>{
        'type': 'condition',
        'capability': 'animus:flag-state',
        'arguments': <String, Object?>{'name': 'met', 'value': null},
        field: <String, Object?>{'/value': fills},
        'then': _say('yes'),
      },
  ],
  more: <String, Object?>{
    'variables': <String, Object?>{
      'count': _variable('integer', 0),
      'pass': _variable('any', 0),
      'word': _variable('string', 'none', scope: 'execution'),
      'each': _variable('any', ''),
      'goods': _variable('any', const <String, Object?>{'first': 'bread', 'second': 'cake'}),
    },
  },
  routines: <String, Object?>{
    'sum': _steps(<Object?>[
      _reads('player.uuid'),
      _act('set-equipment', const <String, Object?>{'slot': 'head', 'item': 'minecraft:carved_pumpkin'}),
      <String, Object?>{
        'type': 'return',
        'value': <String, Object?>{'template': '{{ count }} in all'},
      },
    ]),
    'other': _say('other'),
  },
);

/// Variables of every scope, which the second run finds as the first left them.
final List<JsonMap> _scopes = <JsonMap>[
  for (final String scope in const <String>['npc', 'player', 'relationship', 'global'])
    _behavior(
      <Object?>[
        _reads('count'),
        <String, Object?>{
          'type': 'set',
          'variable': 'count',
          'value': <String, Object?>{'expression': 'count + 1'},
        },
      ],
      more: <String, Object?>{
        'variables': <String, Object?>{'count': _variable('integer', 1, scope: scope)},
      },
    ),
];

/// Shows what each type makes of a number and of a text.
JsonMap _typed(String type, Object? initial, {required bool number}) => _behavior(
  <Object?>[
    _reads('held'),
    <String, Object?>{
      'type': 'set',
      'variable': 'held',
      'value': <String, Object?>{'variable': number ? 'number' : 'text'},
    },
    _reads(number ? 'held + 1' : 'held'),
    <String, Object?>{
      'type': 'set',
      'variable': 'held',
      'value': <String, Object?>{'variable': number ? 'text' : 'number'},
    },
    _reads(type == 'string' ? 'held + 1' : 'held'),
  ],
  more: <String, Object?>{
    'variables': <String, Object?>{'number': _variable('any', 2.5), 'text': _variable('any', 'words'), 'held': _variable(type, initial)},
  },
);

final List<JsonMap> _types = <JsonMap>[
  _typed('integer', 3, number: true),
  _typed('string', 'none', number: false),
  _typed('boolean', true, number: false),
  _typed('list', const <Object?>['one'], number: false),
  _typed('map', const <String, Object?>{'one': 1}, number: false),
];

const Map<String, JsonMap> _triggers = <String, JsonMap>{
  'interaction': <String, Object?>{'action': 'interact', 'consume': 'true', 'playerCooldownTicks': 20, 'whileRunning': 'queue'},
  'proximity': <String, Object?>{'phase': 'enter', 'radius': 5, 'playerCooldownTicks': 20},
  'damage': <String, Object?>{'players': true},
  'waypoint': <String, Object?>{'waypoint': 1},
  'timer': <String, Object?>{'intervalTicks': 40},
  'dialogue_choice': <String, Object?>{'dialogue': 'deal', 'choice': 'yes'},
  'module': <String, Object?>{'key': 'other:thing'},
  'animation_finished': <String, Object?>{'animation': 'town:cart/bob'},
  'entity_proximity': <String, Object?>{
    'phase': 'enter',
    'radius': 5,
    'entity': 'minecraft:cow',
    'named': 'Bess',
    'tag': 'farm',
    'players': false,
    'entityCooldownTicks': 20,
  },
  'entity_collide': <String, Object?>{'contact': 'any', 'permission': 'town.vip', 'players': true},
  'hit_by_projectile': <String, Object?>{'projectile': 'minecraft:arrow'},
  'item_dropped': <String, Object?>{'radius': 5, 'item': 'minecraft:bread', 'thrown': true},
  'leash_pass': <String, Object?>{'radius': 5},
  'npc_proximity': <String, Object?>{'phase': 'enter', 'radius': 5, 'npc': 'smith'},
  'npc_speech': <String, Object?>{'radius': 5, 'npc': 'smith', 'pattern': '*bread*'},
  'player_join': <String, Object?>{'first': true},
  'player_chat': <String, Object?>{'pattern': '*bread*'},
  'command': <String, Object?>{
    'name': 'bread',
    'aliases': <Object?>['loaf'],
    'permission': 'town.bread',
    'description': 'Bread',
    'usage': '/bread',
  },
  'player_world_change': <String, Object?>{'from': 'world', 'to': 'world_nether'},
  'player_area': <String, Object?>{
    'phase': 'enter',
    'area': 'market',
    'world': 'world',
    'cuboid': <Object?>[0, 60, 0, 9, 70, 9],
  },
};

/// One behavior for each event, which says all that the event tells.
final List<JsonMap> _starts = <JsonMap>[
  for (final TriggerSpec event in InspectSchemas.embedded.catalog.triggers.values)
    for (final bool server in <bool>[if (event.reach != 'server') false, if (event.reach != 'npc') true])
      _behavior(
        <Object?>[
          if (event.event == 'dialogue_choice') _question,
          if (event.context.isEmpty || event.event == 'dialogue_choice')
            _act('message', const <String, Object?>{'text': 'Started', 'to': 'all'})
          else
            _act(
              'message',
              const <String, Object?>{'text': null, 'to': 'all'},
              <String, Object?>{
                'templates': <String, Object?>{
                  '/text': <String>[for (final String key in event.context) '$key {{ context.$key }}'].join(' '),
                },
              },
            ),
        ],
        routines: <String, Object?>{
          'other': _act('message', const <String, Object?>{'text': 'Something else', 'to': 'all'}),
        },
        more: <String, Object?>{
          if (server) 'server': true,
          'triggers': <Object?>[
            <String, Object?>{
              'id': 'it',
              'event': event.event,
              'cooldownTicks': 20,
              'routine': event.event == 'dialogue_choice' ? 'other' : 'main',
              ...?_triggers[event.event],
            },
          ],
        },
      ),
];

final Map<String, List<Object?>> _samples = <String, List<Object?>>{
  '*.arguments.player': <Object?>[_other, samplePlayerUuid],
  '*.arguments.npc': <Object?>[_other, sampleFacts['npc.uuid']],
  '*.arguments.atPlayer': <Object?>[samplePlayerUuid],
  '*.arguments.location': const <Object?>['1,64,1', '1,64,1,world_nether'],
  'behavior.entry': const <Object?>['other'],
  'explode.arguments.world': const <Object?>['world_nether'],
  'navigate.arguments.timeoutTicks': const <Object?>[20],
  'navigate.arguments.anchor': const <Object?>['window'],
  'navigate.arguments.route': const <Object?>['back'],
  'teleport.arguments.anchor': const <Object?>['window'],
  'pose.arguments.pose': const <Object?>['right'],
  'play-recording.arguments.recording': const <Object?>['bow'],
  'play-recording.arguments.timeoutTicks': const <Object?>[20],
  'play-animation.arguments.animation': const <Object?>['town:cart/wave'],
  'set-appearance.arguments.skin': <Object?>['b' * 64],
  'set-attribute.arguments.attribute': const <Object?>['step_height'],
  'combat-control.arguments.target': const <Object?>[_other],
  'node-repeat.maximum': const <Object?>[2],
  'node-call.routine': const <Object?>['other'],
  'node-call.result': const <Object?>['each'],
  'node-call.player': const <Object?>[
    <String, Object?>{'template': _other},
  ],
  'node-call.npc': const <Object?>[
    <String, Object?>{'template': _other},
  ],
  'node-set.variable': const <Object?>['pass'],
  'node-foreach.as': const <Object?>['pass'],
  'node-*.expression': const <Object?>['false'],
  'operand.expression': const <Object?>['2'],
  'operand.template': const <Object?>['other'],
  '*.variable': const <Object?>['each', 'text'],
};

const String _decides = 'decides whether an event starts it, and a test starts it at once';

const Map<String, String> _unseen = <String, String>{
  'behavior.revision': 'counts the edits',
  'behavior.id': 'the name of the file',
  '*.arguments': 'empty for a step without settings',
  '*.stack.slot': 'where a read inventory had it',
  '*.items[].item.count': 'the amount beside it counts',
  'variable.lifetime=*': 'what a restart of the server leaves',
  'trigger.id': 'names the trigger for this file',
  'trigger-*.cancel': 'keeps the event from happening on the server',
  'trigger-*.consume': 'keeps the click from what else waits for it',
  'trigger-interaction.whileRunning=*': 'a second click while the first still runs',
  'trigger-command.aliases': 'other names of the command',
  'trigger-command.description': 'for the help of the server',
  'trigger-command.usage': 'for the help of the server',
  '*ooldownTicks': _decides,
  'trigger-*.radius': _decides,
  'trigger-*.entity': _decides,
  'trigger-*.named': _decides,
  'trigger-*.tag': _decides,
  'trigger-*.players': _decides,
  'trigger-*.permission': _decides,
  'trigger-*.npc': _decides,
  'trigger-player_area.cuboid': _decides,
  'trigger-player_area.ellipsoid': _decides,
};

SeenKind behaviorKind(Map<String, JsonMap> schemas) => SeenKind(
  'behavior',
  schema: 'generated/behavior.schema.json',
  schemas: <String, JsonMap>{'generated/behavior.schema.json': schemas['generated/behavior.schema.json']!},
  examples: <JsonMap>[
    for (final List<Object?> steps in _actions)
      _behavior(
        steps,
        more: <String, Object?>{
          if (steps.any((Object? each) => asMap(each)['result'] != null)) 'variables': <String, Object?>{'kept': _variable('map', const <String, Object?>{})},
        },
      ),
    for (final JsonMap condition in _conditions) _behavior(<Object?>[condition]),
    for (final List<Object?> steps in _kept) _behavior(steps),
    ..._scopes,
    ..._types,
    ..._starts,
    _flow,
  ],
  print: behaviorSeen,
  samples: _samples,
  unseen: _unseen,
  refuses: (JsonMap json) => <String>[
    for (final Diagnostic each in behaviorRuleDiagnostics(json, catalog: InspectSchemas.embedded.catalog))
      if (each.severity == DiagnosticSeverity.error) '${each.path}: ${each.message}',
  ],
);
