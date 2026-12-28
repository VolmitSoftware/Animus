import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/npc_appearance.dart' show bodySettingsTypes;
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_repository.dart';

import '../../fixtures.dart';
import 'npc_seen.dart';
import 'npc_unseen.dart';
import 'settings_walk.dart';
import 'town_seen.dart' show townPlayer;
import 'way_kinds.dart' show recordingExample, routeExamples;

const String _uuid = '6b1e52a0-7d3c-4c55-9a5d-0f2f7a4f1c22', _other = '00000000-0000-4000-8000-00000000000a';
const String exampleSkin = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    otherSkin = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

JsonMap npcExample(String type, JsonMap more) => <String, Object?>{
  'schemaVersion': 2,
  'revision': 1,
  'uuid': _uuid,
  'id': 'guard',
  'group': 'town',
  'name': '&aGuard',
  'type': type,
  'spawned': true,
  'position': <String, Object?>{'world': 'world', 'x': 0, 'y': 0, 'z': 0, 'yaw': 0, 'pitch': 15},
  ...more,
};

JsonMap _module(String key, JsonMap values) => <String, Object?>{
  'modules': <String, Object?>{key: values},
};

JsonMap _item(String id, [String? components]) => <String, Object?>{'id': 'minecraft:$id', 'count': 1, 'components': ?components};

AnimusDocument seenFile(DocumentKind kind, String id, Object? json) =>
    AnimusDocument(kind: kind, id: id, path: '${kind.folder}/$id.json', source: '', json: json, diagnostics: const <Never>[]);

String _texture(String url, {bool slim = false, String? cape}) => base64.encode(
  utf8.encode(
    jsonEncode(<String, Object?>{
      'textures': <String, Object?>{
        'SKIN': <String, Object?>{
          'url': url,
          if (slim) 'metadata': <String, Object?>{'model': 'slim'},
        },
        if (cape != null) 'CAPE': <String, Object?>{'url': cape},
      },
    }),
  ),
);

/// The files that the examples name.
final WorkspaceSnapshot townFiles = WorkspaceSnapshot(
  id: 'town',
  name: 'Town',
  generation: 1,
  documents: <AnimusDocument>[
    seenFile(DocumentKind.skin, exampleSkin, <String, Object?>{'textureRaw': _texture('a')}),
    seenFile(DocumentKind.skin, otherSkin, <String, Object?>{'textureRaw': _texture('b', slim: true, cape: 'c')}),
    seenFile(DocumentKind.rig, 'town:golem', readFixture('animation/rigs/golem.json')),
    seenFile(DocumentKind.npc, 'town/horse', npcExample('minecraft:horse', const <String, Object?>{'id': 'horse', 'name': 'Horse'})),
    seenFile(DocumentKind.npc, 'town/camel', npcExample('minecraft:camel', const <String, Object?>{'id': 'camel', 'name': 'Camel'})),
    seenFile(DocumentKind.group, 'brave', const <String, Object?>{
      'values': <String, Object?>{'glowing': true},
    }),
    for (final (String id, num x) in const <(String, num)>[('round', 4), ('long', 9)])
      seenFile(DocumentKind.route, id, <String, Object?>{
        'points': <Object?>[_at(0, 0, 0), _at(x, 0, 0)],
      }),
    seenFile(DocumentKind.recording, 'round', recordingExample('round')),
    for (final String id in const <String>['town:sign', 'town:notice'])
      seenFile(DocumentKind.hologram, id, <String, Object?>{
        'lines': <Object?>[id],
      }),
    seenFile(DocumentKind.shop, 'town:bakery', <String, Object?>{
      ...asMap(readFixture('documents/shop/book-shop.json')),
      'id': 'town:bakery',
      'title': null,
      'closed': null,
    }),
    seenFile(DocumentKind.quest, 'town:ring', const <String, Object?>{
      'title': 'Ring',
      'givers': <String>['smith'],
      'stages': <Object?>[],
    }),
    seenFile(DocumentKind.behavior, 'town:greet', <String, Object?>{
      'triggers': const <Object?>[
        <String, Object?>{'id': 'click', 'event': 'interaction', 'action': 'any', 'routine': 'main'},
      ],
      'routines': <String, Object?>{
        'main': <String, Object?>{
          'type': 'sequence',
          'steps': <Object?>[
            _act('say', const <String, Object?>{'text': 'Hello'}),
            _act('pose', const <String, Object?>{'pose': 'left'}),
            _act('teleport', const <String, Object?>{'target': 'npc', 'anchor': 'door'}),
          ],
        },
      },
    }),
  ],
);

JsonMap _act(String capability, JsonMap arguments) => <String, Object?>{'type': 'action', 'capability': 'animus:$capability', 'arguments': arguments};

JsonMap _at(num x, num y, num z) => <String, Object?>{'x': x, 'y': y, 'z': z};

String? _npcOf(String id) => const <String, String>{'horse': 'town/horse', 'camel': 'town/camel', 'guard': 'town/guard'}[id];

/// Each block that belongs to one type of body, with a value for all in it.
JsonMap _block(JsonMap schema, String field) => <String, Object?>{
  for (final MapEntry<String, Object?> each in asMap(
    asMap(schema['properties'])[field] is JsonMap ? asMap(asMap(schema['properties'])[field])['properties'] : null,
  ).entries)
    each.key: _plain(asMap(each.value), '$field.${each.key}'),
};

const Map<String, Object?> _values = <String, Object?>{
  'villager.profession': 'farmer',
  'zombieVillager.profession': 'farmer',
  'painting.variant': 'minecraft:kebab',
  'fallingBlock.block': 'minecraft:sand',
  'blockDisplay.block': 'minecraft:sand',
  'textDisplay.text': 'First line\nand the second one, which is long',
  'textDisplay.lineWidth': 100,
  'armorStand.arms': true,
  'player.gameMode': 'survival',
  'player.cape': 'shown',
};

Object? _plain(JsonMap schema, String name) =>
    _values[name] ??
    switch (schema) {
      {r'$ref': '#/\$defs/item'} => _item('iron_sword'),
      {'enum': final List<Object?> values} => values.first,
      {'type': 'boolean'} => false,
      {'type': 'integer', 'minimum': final num low} => low.toInt() + 1,
      {'type': 'array', 'minItems': final int count} => List<Object?>.filled(count, 0),
      _ => throw StateError('No value for $name'),
    };

/// Those that go somewhere by themselves, or that not everybody sees.
List<JsonMap> _inTown(JsonMap Function(String type, JsonMap values, {Set<String>? of}) only) {
  const Map<String, Object?> place = <String, Object?>{
    'position': <String, Object?>{'world': 'world', 'x': .5, 'y': 64, 'z': .5, 'yaw': 0, 'pitch': 0},
  };
  JsonMap walker(JsonMap values, {Set<String>? of}) => only('minecraft:player', <String, Object?>{...place, ...values}, of: of ?? values.keys.toSet());
  return <JsonMap>[
    for (final JsonMap movement in <JsonMap>[
      const <String, Object?>{
        'speed': 3,
        'avoidWater': false,
        'openDoors': true,
        'stepHeight': .6,
        'maximumFall': 3,
        'pathRange': 32,
        'arrivalMargin': .5,
        'style': 'walk',
      },
      const <String, Object?>{
        'style': 'swim',
        'onLand': 'walk',
        'auto': <String, Object?>{'swim': true, 'crawl': true},
      },
      const <String, Object?>{
        'avoidWater': false,
        'stuck': <String, Object?>{'afterTicks': 40, 'teleport': false},
        'auto': <String, Object?>{'swim': false},
      },
    ])
      walker(<String, Object?>{'movement': movement}),
    for (final JsonMap viewers in <JsonMap>[
      const <String, Object?>{
        'mode': 'deny',
        'permissions': <Object?>['town.away'],
        'range': 20,
      },
      const <String, Object?>{
        'mode': 'allow',
        'groups': <Object?>['guests'],
      },
      <String, Object?>{
        'mode': 'deny',
        'players': <Object?>[townPlayer],
      },
    ])
      walker(<String, Object?>{'viewers': viewers}),
    for (final JsonMap route in routeExamples) walker(_module('animus:navigation', <String, Object?>{...route, 'enabled': true}..remove('schemaVersion'))),
    walker(
      _module('animus:navigation', <String, Object?>{
        'enabled': true,
        'waitTicks': 5,
        'loop': true,
        'points': <Object?>[_at(6, 64, .5), _at(0, 64, .5)],
        'pause': const <String, Object?>{'playerRange': 6, 'ticks': 30, 'lockoutTicks': 60},
      }),
    ),
    walker(
      _module('animus:navigation', <String, Object?>{
        'enabled': true,
        'points': <Object?>[_at(30, 64, .5)],
        'pause': const <String, Object?>{'onClick': true, 'ticks': 40},
      }),
    ),
    walker(_module('animus:navigation', const <String, Object?>{'enabled': true, 'recording': 'round', 'playback': 'loop'})),
    walker(<String, Object?>{
      'modules': <String, Object?>{
        'animus:navigation': <String, Object?>{
          'enabled': true,
          'waitTicks': 5,
          'points': <Object?>[_at(9, 64, .5), _at(0, 64, .5)],
        },
        'animus:look-close': const <String, Object?>{'enabled': true, 'whileNavigating': true},
      },
    }),
    walker(
      _module('animus:schedule', <String, Object?>{
        'enabled': true,
        'speed': 3,
        'locations': <Object?>[
          <String, Object?>{
            ..._at(3, 64, 0),
            'time': 0,
            'yaw': 90,
            'pitch': 20,
            'pose': 'sitting',
            'clearEquipment': true,
            'equipment': <String, Object?>{
              for (final String slot in const <String>['main_hand', 'off_hand', 'head', 'chest', 'legs', 'feet', 'body', 'saddle']) slot: _item('stick'),
            },
            'skin': otherSkin,
            'skinOnDeparture': false,
            'commands': const <Object?>['say hello'],
          },
          <String, Object?>{
            ..._at(6, 64, 2),
            'time': 12000,
            'staySeconds': 4,
            'wander': const <String, Object?>{'radius': 3, 'waitSeconds': 1},
          },
          <String, Object?>{..._at(-6, 64, 2), 'time': 12000, 'chance': 50, 'weather': 'any'},
        ],
      }),
    ),
    walker(
      _module('animus:schedule', <String, Object?>{
        'locations': <Object?>[
          <String, Object?>{
            ..._at(3, 64, 0),
            'time': 0,
            'wander': const <String, Object?>{
              'area': <Object?>[0, 64, 0, 6, 64, 6],
              'waitSeconds': 1,
            },
          },
        ],
      }),
    ),
    walker(
      <String, Object?>{
        'equipment': <String, Object?>{'main_hand': _item('stick')},
        ..._module('animus:schedule', <String, Object?>{
          'locations': <Object?>[
            <String, Object?>{..._at(3, 64, 0), 'time': 0, 'clearEquipment': true},
          ],
        }),
      },
      of: const <String>{'modules'},
    ),
    for (final String way in const <String>['teleport', 'walk'])
      walker(
        _module('animus:home', <String, Object?>{'enabled': true, ..._at(4, 64, 3), 'yaw': 90, 'pitch': 10, 'delayTicks': 100, 'distance': 2, 'return': way}),
      ),
  ];
}

SeenKind npcKind(Map<String, JsonMap> schemas) {
  final JsonMap schema = schemas['generated/npc.schema.json']!;
  final Map<JsonMap, Set<String>> within = Map<JsonMap, Set<String>>.identity();
  JsonMap only(String type, JsonMap values, {Set<String>? of}) {
    final JsonMap json = npcExample(type, values);
    within[json] = of ?? values.keys.toSet();
    return json;
  }

  final List<JsonMap> examples = <JsonMap>[
    only('minecraft:player', const <String, Object?>{}, of: const <String>{'type', 'uuid', 'id', 'name'}),
    npcExample('minecraft:player', <String, Object?>{
      'skin': exampleSkin,
      'pose': 'standing',
      'equipment': <String, Object?>{'main_hand': _item('iron_sword', '[enchantment_glint_override=false]')},
      'behaviors': <String>['town:greet'],
      'poses': <String, Object?>{
        'left': <String, Object?>{'yaw': 90, 'pitch': 20},
      },
      'anchors': <String, Object?>{'door': _at(2, 0, 2)},
    }),
    for (final MapEntry<String, String> each in <String, String>{'armorStand': 'minecraft:armor_stand', ...bodySettingsTypes}.entries)
      only(each.value, <String, Object?>{each.key: _block(schema, each.key), if (each.key == 'player') 'skin': otherSkin}, of: <String>{each.key}),
    for (final String gene in const <String>['brown', 'weak'])
      only('minecraft:panda', <String, Object?>{
        'panda': <String, Object?>{'mainGene': gene, 'hiddenGene': gene},
      }),
    only('minecraft:player', <String, Object?>{
      'equipment': <String, Object?>{
        for (final String slot in const <String>['main_hand', 'off_hand', 'head', 'chest', 'legs', 'feet'])
          slot: _item(
            slot == 'main_hand'
                ? 'iron_sword'
                : slot == 'off_hand'
                ? 'torch'
                : 'iron_${const <String, String>{'head': 'helmet', 'chest': 'chestplate', 'legs': 'leggings', 'feet': 'boots'}[slot]}',
          ),
      },
    }),
    only('minecraft:horse', <String, Object?>{
      'equipment': <String, Object?>{'body': _item('iron_horse_armor'), 'saddle': _item('saddle')},
    }),
    only(
      'minecraft:player',
      <String, Object?>{
        'usingItem': true,
        'equipment': <String, Object?>{'main_hand': _item('bow')},
      },
      of: const <String>{'usingItem'},
    ),
    only(
      'minecraft:pig',
      const <String, Object?>{
        'pose': 'sitting',
        'baby': false,
        'pig': <String, Object?>{'variant': 'cold'},
      },
      of: const <String>{'pose', 'baby'},
    ),
    only('minecraft:player', const <String, Object?>{
      'hologram': <String, Object?>{
        'lines': <Object?>[
          'Fresh bread',
          <String, Object?>{'text': 'and cake', 'marginTop': .2, 'marginBottom': .1},
        ],
        'lineHeight': .3,
        'viewRange': 32,
        'billboard': 'center',
        'shadowed': true,
        'seeThrough': false,
        'interpolationDelay': 0,
        'interpolationDuration': 2,
      },
    }),
    only('minecraft:player', const <String, Object?>{
      'glowing': true,
      'teamColor': 'red',
      'nameplate': <String, Object?>{'visible': true},
    }),
    only('minecraft:player', const <String, Object?>{
      'rig': <String, Object?>{'id': 'town:golem'},
    }),
    only('minecraft:player', const <String, Object?>{
      'disguise': 'zombie',
      'groups': <Object?>['brave'],
      'clickRedirect': _other,
    }),
    only('minecraft:player', const <String, Object?>{
      'bossBar': <String, Object?>{'title': 'Old king', 'progress': .5},
    }),
    only(
      'minecraft:villager',
      _module('animus:shop', const <String, Object?>{
        'shop': 'town:bakery',
        'style': 'native',
        'villager': <String, Object?>{'profession': 'minecraft:farmer', 'level': 2},
      }),
    ),
    only(
      'minecraft:player',
      const <String, Object?>{
        'attributes': <String, Object?>{'scale': 2, 'max_health': 4},
        'modules': <String, Object?>{
          'animus:health': <String, Object?>{'killable': true},
        },
      },
      of: const <String>{'attributes'},
    ),
    only(
      'minecraft:player',
      <String, Object?>{
        'skin': otherSkin,
        'equipment': <String, Object?>{'main_hand': _item('stick')},
        ..._module('animus:mirror', const <String, Object?>{'enabled': true, 'skin': true}),
      },
      of: const <String>{'modules'},
    ),
    for (final JsonMap module in <JsonMap>[
      _module('animus:look-close', const <String, Object?>{
        'enabled': true,
        'range': 5,
        'npcs': true,
        'headOnly': true,
        'turnRate': <String, Object?>{'yaw': 4, 'pitch': 1},
        'randomLook': <String, Object?>{
          'enabled': true,
          'delayTicks': 10,
          'yaw': <Object?>[-60, 60],
          'pitch': <Object?>[-10, 10],
        },
      }),
      _module('animus:health', const <String, Object?>{
        'killable': true,
        'maximumHealth': 4,
        'invulnerableTicks': 5,
        'showHealth': true,
        'sources': <Object?>['players'],
        'respawn': <String, Object?>{'afterDeath': 'respawn', 'delayTicks': 40},
      }),
      _module('animus:mount', const <String, Object?>{'enabled': true, 'vehicle': 'horse'}),
      _module('animus:mount', const <String, Object?>{'enabled': true, 'entity': 'minecraft:camel', 'range': 8}),
      _module('animus:seat', const <String, Object?>{'enabled': true, 'click': 'right'}),
      _module('animus:riding', const <String, Object?>{'enabled': true}),
      _module('animus:hire', <String, Object?>{
        'enabled': true,
        'price': 10,
        'items': <Object?>[_item('stick')],
      }),
      _module('animus:shop', const <String, Object?>{'shop': 'town:bakery', 'openOn': 'right'}),
      _module('animus:gui', const <String, Object?>{
        'open': <String, Object?>{'kind': 'menu', 'id': 'town:board', 'openOn': 'right'},
      }),
      _module('animus:gui', const <String, Object?>{
        'hologram': <String, Object?>{
          'id': 'town:sign',
          'offset': <num>[0, 2.5, 0],
        },
      }),

      _module('animus:skin', const <String, Object?>{'fromName': true}),
      _module('animus:navigation', const <String, Object?>{'enabled': true, 'route': 'round'}),
    ])
      only('minecraft:player', module),
    ..._inTown(only),
  ];
  return SeenKind(
    'NPC',
    schema: 'generated/npc.schema.json',
    schemas: <String, JsonMap>{'generated/npc.schema.json': schema},
    examples: examples,
    within: within,
    print: (JsonMap json) => npcSeen(json, townFiles, npcOf: _npcOf),
    samples: const <String, List<Object?>>{
      '*.skin': <Object?>[otherSkin],
      'NPC.uuid': <Object?>[_other],
      'NPC.id': <Object?>['smith'],
      'item.id': <Object?>['minecraft:diamond_sword', 'minecraft:diamond_helmet', 'minecraft:stick'],
      'item.components': <Object?>['[enchantment_glint_override=true]'],
      'NPC.type': <Object?>['minecraft:villager'],
      'NPC.behaviors': <Object?>[<String>[]],
      'NPC.disguise': <Object?>['skeleton'],
      '*.profession': <Object?>['minecraft:mason'],
      '*.block': <Object?>['minecraft:carved_pumpkin'],
      'painting.variant': <Object?>['minecraft:skeleton'],
      '*.vehicle': <Object?>['camel'],
      '*.entity': <Object?>['minecraft:horse'],
      '*.route': <Object?>['long'],
      'NPC.movement.stepHeight': <Object?>[1.5],
    },
    unseen: npcUnseen,
  );
}
