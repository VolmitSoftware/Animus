import 'package:animus_editor/logic/gui/gui_catalog.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';

import 'every_action.dart';
import 'hologram_kind.dart';
import 'settings_walk.dart';
import 'world_seen.dart';

JsonMap _menu(List<Object?> components, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'offset': <Object?>[0, 1.6, 2.5],
  'components': components,
  ...more,
};

JsonMap _part(String id, JsonMap data, {JsonMap more = const <String, Object?>{}, List<num> at = const <num>[0, 0, 0]}) => <String, Object?>{
  'id': id,
  'offset': at,
  'data': data,
  ...more,
};

JsonMap _words(String text, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'type': 'text', 'text': text, ...more};

JsonMap _deco(JsonMap icon) => _part('sign', <String, Object?>{'type': 'decoration', 'icon': icon});

JsonMap _pick(String name, String value) => <String, Object?>{'type': 'setSession', 'var': name, 'value': value};

final List<JsonMap> _menus = <JsonMap>[
  _menu(
    <Object?>[
      _part(
        'bread',
        <String, Object?>{
          'type': 'button',
          'highlightModifier': .1,
          'hoverDurationTicks': 5,
          'hoverEasing': 'linear',
          'icon': _words('Bread and cake for everybody', <String, Object?>{
            'refreshTicks': 10,
            'style': <String, Object?>{...everyStyle, 'billboard': 'fixed'},
          }),
          'hitbox': <String, Object?>{
            'width': 1,
            'height': .4,
            'offset': <Object?>[0, 0, 0],
            'anchor': 'button',
          },
          'tooltip': <String, Object?>{
            'delayTicks': 5,
            'lines': <Object?>['Fresh', 'today'],
            'style': <String, Object?>{'textAlignment': 'left'},
          },
          'actions': pressed(says('bread')),
        },
        more: const <String, Object?>{
          'show': 'true',
          'motion': <String, Object?>{'x': 0, 'y': .1, 'z': 0, 'scale': 1.1, 'ticks': 5},
        },
        at: const <num>[.3, .2, 0],
      ),
    ],
    more: const <String, Object?>{'show': true, 'lockPosition': false, 'followPlayer': false, 'maxDistance': 8, 'closeOnDeath': true},
  ),
  _menu(
    <Object?>[
      _part('sound', <String, Object?>{
        'type': 'toggle',
        'condition': "session.sound == 'on'",
        'expectedValue': 'true',
        'trueIcon': _words('On'),
        'falseIcon': _words('Off'),
        'trueActions': <Object?>[_pick('sound', 'on'), says('louder')],
        'falseActions': <Object?>[_pick('sound', 'off'), says('quiet')],
        'highlightModifier': .1,
        'hoverDurationTicks': 5,
        'hoverEasing': 'linear',
        'hitbox': <String, Object?>{'width': 1, 'height': .4},
      }),
    ],
    more: const <String, Object?>{
      'vars': <String, Object?>{'sound': 'off'},
    },
  ),
  _menu(<Object?>[
    _part('fruits', <String, Object?>{
      'type': 'list',
      'var': 'fruit',
      'source': "['apple', 'melon', 'berry', 'plum', 'pear', 'fig']",
      'pageSize': 4,
      'flow': <String, Object?>{'columns': 2, 'spacingX': 1, 'spacingY': .4, 'x': 0, 'y': 0},
      'template': <String, Object?>{
        'type': 'button',
        'icon': _words('{{ fruit }}'),
        'actions': <Object?>[says('{{ fruit }}')],
      },
    }),
  ]),
  _menu(<Object?>[
    _part('price', <String, Object?>{'type': 'slider', 'var': 'price', 'min': 0, 'max': 10, 'step': 2, 'width': 1.5, 'label': 'Price', 'style': everyStyle}),
  ]),
  _menu(<Object?>[
    _part('tabs', <String, Object?>{
      'type': 'tabs',
      'var': 'tab',
      'spacing': 1,
      'style': everyStyle,
      'tabs': <Object?>[
        <String, Object?>{'id': 'one', 'label': 'First'},
        <String, Object?>{'id': 'two', 'label': 'Second'},
      ],
    }),
    _part('which', <String, Object?>{'type': 'decoration', 'icon': _words('{{ session.tab }}')}, at: const <num>[0, .5, 0]),
  ]),
  for (final JsonMap icon in <JsonMap>[
    <String, Object?>{
      'type': 'item',
      'item': 'minecraft:torch',
      'count': 3,
      'customModelValue': 1,
      'name': 'Light',
      'lore': <Object?>['Warm'],
      'countFormat': '&f&l{count}',
      'style': const <String, Object?>{'glowColor': '#FFFF0000'},
    },
    <String, Object?>{
      'type': 'block',
      'block': 'minecraft:sand',
      'name': 'Sand',
      'lore': <Object?>['Dry'],
    },
    <String, Object?>{'type': 'entity', 'entity': 'minecraft:pig', 'width': 1, 'height': 1},
    <String, Object?>{
      'type': 'playerHead',
      'player': 'Notch',
      'refreshTicks': 20,
      'name': 'Head',
      'lore': <Object?>['Old'],
    },
  ])
    _menu(<Object?>[_deco(icon)]),
  _menu(<Object?>[
    _part('pet', <String, Object?>{
      'type': 'button',
      'icon': <String, Object?>{'type': 'entity', 'entity': 'minecraft:pig', 'width': 1, 'height': 1},
      'actions': <Object?>[says('oink')],
    }),
  ]),
  // The schema of the neighbour does not know what is only here.
  for (final JsonMap action in everyAction)
    if (action['type'] != 'animus:open-shop')
      _menu(
        <Object?>[
          _part('go', <String, Object?>{'type': 'button', 'icon': _words('Go'), 'actions': pressed(action)}),
        ],
        more: <String, Object?>{'actions': namedActions, 'closeOnTeleport': true},
      ),
];

/// The settings of the actions under the names that this schema has for them.
Map<String, T> _own<T>(Map<String, T> all) => <String, T>{
  for (final MapEntry<String, T> each in all.entries)
    each.key.replaceFirstMapped(RegExp(r'^action ([a-zA-Z]+)\.'), (Match match) => '${_names[match[1]] ?? match[1]}Action.'): each.value,
};

const Map<String, String> _names = <String, String>{'actionbar': 'actionBar', 'bossbar': 'bossBar', 'navigate': 'navigation'};

const String _dies = 'nobody dies in the preview',
    _tooltips = 'a floating item has no tooltip',
    _notHere = 'the server does not take it from the neighbour, and the editor says so';

SeenKind menuKind(Map<String, JsonMap> schemas) => SeenKind(
  'menu',
  schema: 'gloss/gloss.schema.json',
  schemas: schemas,
  examples: _menus,
  print: (JsonMap json) => menuSeen(json, find: everyFile),
  refuses: (JsonMap json) => guiRefuses(DocumentKind.menu, json),
  samples: <String, List<Object?>>{
    ...styleSamples,
    ..._own(actionSamples('action')),
    'iconDisplayStyle.viewRange': const <Object?>[.01],
    'toggleComponent.condition': const <Object?>['true'],
    'toggleComponent.expectedValue': const <Object?>['false'],
    'listComponent.source': const <Object?>["['apple', 'melon']"],
  },
  unseen: <String, String>{
    ...styleUnseen,
    ..._own(actionsUnseen('action')),
    'menu.closeOnDeath': _dies,
    'menu.particleLayers': refusedReason,
    '*.box': refusedReason,
    'componentData.type=field': refusedReason,
    for (final String type in GuiActionLists.instance.refused) 'action.type=$type': refusedReason,
    for (final String type in menuRefusedIconTypes) 'icon.type=$type': refusedReason,
    '*Action.*=subject': _notHere,
    '*Action.*=source': _notHere,
    'textIcon.refreshTicks': noEffect,
    'blockIcon.name': noEffect,
    'blockIcon.lore': noEffect,
    'itemIcon.lore': _tooltips,
    'playerHeadIcon.*': _tooltips,
    'listComponent.var': 'the name that the entry of the list has in texts',
  },
);
