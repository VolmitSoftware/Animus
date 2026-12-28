import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';

import 'every_action.dart';
import 'settings_walk.dart';
import 'windows_seen.dart';

JsonMap _icon(String item, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'type': 'item', 'item': 'minecraft:$item', ...more};

JsonMap _shows(String item) => <String, Object?>{'type': 'decoration', 'icon': _icon(item)};

/// One window for each action, so that a change draws no more than it has to.
final List<JsonMap> _actions = <JsonMap>[
  for (final JsonMap action in everyAction)
    <String, Object?>{
      'schemaVersion': 1,
      'title': 'One action',
      'resolution': '9x1',
      'actions': namedActions,
      'slots': <String, Object?>{
        '0': <String, Object?>{'type': 'button', 'icon': _icon('stone'), 'actions': pressed(action)},
      },
    },
];

final JsonMap _looks = <String, Object?>{
  'schemaVersion': 1,
  'revision': 1,
  'title': 'Looks {{ page }}',
  'resolution': '9x2',
  'mask': <Object?>['LL.x.....', '.........'],
  'keys': <String, Object?>{'x': _shows('barrier')},
  'show': true,
  'refresh': <String, Object?>{'mode': 'dynamic', 'titleTicks': 20, 'slotsTicks': 20, 'conditionsTicks': 20, 'listTicks': 20},
  'closeOnTeleport': true,
  'select': <String, Object?>{'priority': 0, 'when': 'true'},
  'slots': <String, Object?>{
    '4': <String, Object?>{
      'type': 'button',
      'show': true,
      'icon': _icon('diamond_sword', <String, Object?>{
        'count': 2,
        'customModelValue': 1,
        'name': '&bSword',
        'lore': <Object?>['&7Sharp'],
      }),
      'actions': <Object?>[
        <String, Object?>{'type': 'navigate', 'mode': 'page', 'target': 'next'},
      ],
    },
    '5': <String, Object?>{
      'type': 'toggle',
      'condition': "session.on == 'yes'",
      'expectedValue': 'true',
      'trueIcon': _icon('lime_dye'),
      'falseIcon': _icon('gray_dye'),
      'trueActions': <Object?>[
        <String, Object?>{'type': 'setSession', 'var': 'on', 'value': 'no'},
      ],
      'falseActions': <Object?>[
        <String, Object?>{'type': 'setSession', 'var': 'on', 'value': 'yes'},
      ],
    },
    '6': <String, Object?>{
      'type': 'decoration',
      'icon': <String, Object?>{'type': 'playerHead', 'player': 'Notch'},
    },
  },
  'list': <String, Object?>{
    'area': 'L',
    'var': 'fruit',
    'source': "['apple', 'melon', 'berry']",
    'pageSize': 1,
    'refreshTicks': 20,
    'template': <String, Object?>{
      'type': 'decoration',
      'icon': _icon('apple', const <String, Object?>{'name': '{{ fruit }}'}),
    },
  },
  'variants': <Object?>[
    <String, Object?>{
      'id': 'night',
      'priority': 1,
      'when': 'viewer.level > 1',
      'presentation': <String, Object?>{
        'title': 'Night',
        'mask': <Object?>['.........', 'y........'],
        'keys': <String, Object?>{'y': _shows('clock')},
        'slots': <String, Object?>{'8': _shows('torch')},
      },
    },
    <String, Object?>{
      'id': 'day',
      'priority': 0,
      'when': 'viewer.level > 1',
      'presentation': <String, Object?>{'title': 'Day'},
    },
  ],
};

JsonMap? _find(DocumentKind kind, String id) => switch ((kind, id)) {
  (DocumentKind.inventory, 'town:other') => otherWindow,
  _ => null,
};

const String _drawn = 'a window of the game draws its slots itself', _reads = 'how often the server reads it again';

SeenKind chestGuiKind(Map<String, JsonMap> schemas) => SeenKind(
  'gui',
  schema: 'gui-inventory-v1.schema.json',
  schemas: schemas,
  examples: <JsonMap>[_looks, ..._actions],
  print: (JsonMap json) => chestGuiSeen(json, find: _find),
  refuses: (JsonMap json) => guiRefuses(DocumentKind.inventory, json),
  same: actionsAlike,
  samples: <String, List<Object?>>{
    ...actionSamples('action'),
    'gui.show': <Object?>['false'],
    'gui.mask': <Object?>[
      <Object?>['.LLx.....', '.........'],
    ],
    'component.show': <Object?>['false'],
    'component toggle.condition': <Object?>['true'],
    'gui.variants[].when': <Object?>['false'],
  },
  unseen: <String, String>{
    ...actionsUnseen('action'),
    '*.revision': 'counts the edits',
    'icon.style': _drawn,
    'icon.countFormat': _drawn,
    'icon.refreshTicks': _drawn,
    for (final String field in <String>['highlightModifier', 'hoverDurationTicks', 'hoverEasing', 'hitbox', 'tooltip']) 'component *.$field': _drawn,
    'icon.customModelValue': 'only a resource pack has another look for it',
    'gui.refresh*': _reads,
    'gui.list.refreshTicks': _reads,
    'gui.list.var': 'the name that the entry of the list has in texts',
    'gui.select*': noEffect,
    'gui.preset': refusedReason,
    'gui.variants[].id': 'the name of the variant in the editor',
  },
);
