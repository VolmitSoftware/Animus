/// The kinds of files that hold lists or values for other files.
library;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_presets.dart';
import 'package:animus_editor/logic/npc/group_merge.dart' show groupRefusedFields;
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_repository.dart';

import 'npc_kind.dart';
import 'npc_seen.dart';
import 'settings_walk.dart';

/// A group on somebody who has nothing but it.
String _groupSeen(JsonMap json) => npcSeen(
  npcExample('minecraft:${_bodyOf(asMap(json['values']))}', const <String, Object?>{
    'position': <String, Object?>{'world': 'world', 'x': .5, 'y': 64, 'z': .5, 'yaw': 0, 'pitch': 0},
    'groups': <Object?>['brave'],
    'modules': <String, Object?>{
      'animus:navigation': <String, Object?>{
        'enabled': true,
        'points': <Object?>[
          <String, Object?>{'x': 9, 'y': 64, 'z': .5},
        ],
      },
    },
  }),
  WorkspaceSnapshot(
    id: 'town',
    name: 'Town',
    generation: 1,
    documents: <AnimusDocument>[
      for (final AnimusDocument each in townFiles.documents)
        if (each.kind != DocumentKind.group) each,
      seenFile(DocumentKind.group, 'brave', json),
    ],
  ),
);

String _bodyOf(JsonMap values) =>
    const <String, String>{
      'armorStand': 'armor_stand',
      'horse': 'horse',
      'llama': 'llama',
      'frog': 'frog',
      'armadillo': 'armadillo',
      'dragon': 'ender_dragon',
    }.entries.where((MapEntry<String, String> each) => values.containsKey(each.key)).map((MapEntry<String, String> each) => each.value).firstOrNull ??
    'player';

SeenKind groupKind(Map<String, JsonMap> schemas) => SeenKind(
  'group',
  schema: 'group-v1.schema.json',
  schemas: <String, JsonMap>{'group-v1.schema.json': schemas['group-v1.schema.json']!},
  examples: <JsonMap>[
    for (final JsonMap values in <JsonMap>[
      const <String, Object?>{'pose': 'sneaking', 'glowing': true, 'teamColor': 'red', 'baby': false},
      const <String, Object?>{
        'behaviors': <Object?>['town:greet'],
        'poses': <String, Object?>{
          'left': <String, Object?>{'yaw': 90},
        },
        'tags': <Object?>['guard'],
      },
      const <String, Object?>{
        'equipment': <String, Object?>{
          'main_hand': <String, Object?>{'id': 'minecraft:bow'},
        },
        'usingItem': true,
      },
      const <String, Object?>{
        'modules': <String, Object?>{
          'animus:seat': <String, Object?>{'enabled': true},
        },
        'hologram': <String, Object?>{
          'lines': <Object?>['Hello'],
        },
      },
      const <String, Object?>{
        'nameplate': <String, Object?>{'visible': false},
        'attributes': <String, Object?>{'scale': 2},
        'skin': exampleSkin,
      },
      const <String, Object?>{
        'rig': <String, Object?>{'id': 'town:golem'},
      },
      const <String, Object?>{
        'skins': <Object?>[exampleSkin],
      },
      const <String, Object?>{
        'armorStand': <String, Object?>{'arms': true},
      },
      const <String, Object?>{
        'horse': <String, Object?>{'color': 'black'},
      },
      const <String, Object?>{
        'llama': <String, Object?>{'variant': 'gray'},
      },
      const <String, Object?>{
        'frog': <String, Object?>{'variant': 'cold'},
      },
      const <String, Object?>{
        'armadillo': <String, Object?>{'state': 'scared'},
      },
      const <String, Object?>{
        'dragon': <String, Object?>{'phase': 'sitting'},
      },
      const <String, Object?>{
        'movement': <String, Object?>{'speed': 3},
      },
    ])
      <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'brave', 'description': 'Who guards the gate', 'values': values},
  ],
  print: _groupSeen,
  refuses: (JsonMap json) => <String>[
    for (final String each in asMap(json['values']).keys)
      if (groupRefusedFields.contains(each)) each,
  ],
  samples: const <String, List<Object?>>{
    '*.pose': <Object?>['standing'],
    '*.teamColor': <Object?>['blue'],
    '*.behaviors': <Object?>[<Object?>[]],
    '*.skins': <Object?>[
      <Object?>[otherSkin],
    ],
  },
  unseen: const <String, String>{
    'group.revision': 'counts the edits',
    'group.id': 'the sample body belongs to it by any name',
    'group.description': 'for whoever reads the file',
    'group.values.tags': 'only the server has a use for it',
    'group.values.listed': 'its row in the player list of the game',
    'group.values.gravity': 'it stands on the ground either way',
  },
);

/// What a preset gives to the file that names it: the way to use it here is to
/// copy its values in.
String _presetsSeen(JsonMap json) => <Object?>[
  for (final String kind in presetKinds)
    for (final String name in <String>[...asMap(asMap(json['presets'])[kind]).keys, 'none']) '$kind $name ${resolvePreset(json, kind, name).values}',
].join('\n');

SeenKind presetsKind(Map<String, JsonMap> schemas) => SeenKind(
  'presets',
  schema: 'gloss/gloss-presets.schema.json',
  schemas: <String, JsonMap>{'gloss/gloss-presets.schema.json': schemas['gloss/gloss-presets.schema.json']!},
  examples: <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'defaults': <String, Object?>{
        for (final String kind in presetKinds) kind: const <String, Object?>{'show': true},
      },
      'presets': <String, Object?>{
        for (final String kind in presetKinds)
          kind: const <String, Object?>{
            'plain': <String, Object?>{
              'values': <String, Object?>{'title': 'Plain'},
            },
            'bold': <String, Object?>{
              'extends': 'plain',
              'values': <String, Object?>{'bold': true},
            },
          },
      },
    },
  ],
  print: _presetsSeen,
  unseen: const <String, String>{'presets.revision': 'counts the edits'},
);

const String _list = 'a list, nothing of it stands on a stage';

SeenKind packKind(Map<String, JsonMap> schemas) => SeenKind(
  'pack',
  schema: 'generated/pack.schema.json',
  schemas: <String, JsonMap>{'generated/pack.schema.json': schemas['generated/pack.schema.json']!},
  examples: const <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'id': 'town',
      'name': 'Town',
      'version': '1.0',
      'description': 'People of the town',
      'modules': <String, Object?>{
        'bank': <String, Object?>{
          'required': true,
          'configuration': <String, Object?>{'fee': 1},
        },
      },
    },
  ],
  print: (JsonMap _) => '',
  unseen: const <String, String>{
    'pack.id': _list,
    'pack.name': _list,
    'pack.version': _list,
    'pack.description': _list,
    'pack.modules.*.required': _list,
    'pack.modules.*.configuration': _list,
  },
);

SeenKind serverBehaviorsKind(Map<String, JsonMap> schemas) => SeenKind(
  'server behaviors',
  schema: 'server-behaviors-v1.schema.json',
  schemas: <String, JsonMap>{'server-behaviors-v1.schema.json': schemas['server-behaviors-v1.schema.json']!},
  examples: const <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'behaviors': <Object?>['town:welcome', 'town:rules'],
    },
  ],
  print: (JsonMap _) => '',
  unseen: const <String, String>{'server behaviors.behaviors': _list},
);
