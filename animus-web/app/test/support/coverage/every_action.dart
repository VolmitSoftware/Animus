/// One of every action that a GUI, a menu or a hologram can do, with all of
/// its settings.
library;

import 'package:animus_editor/logic/gui/gui_catalog.dart' show refusedSequenceFields;
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_validation.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';

JsonMap says(String words) => <String, Object?>{'type': 'message', 'message': words};

JsonMap _item(String id, {String? name}) => <String, Object?>{'type': 'item', 'item': 'minecraft:$id', 'name': ?name};

List<Object?> _saying(String words) => <Object?>[says(words)];

/// The files that the actions open.
const JsonMap otherWindow = <String, Object?>{
  'schemaVersion': 1,
  'title': 'Other {{ args.tab }}',
  'resolution': '9x1',
  'slots': <String, Object?>{
    '4': <String, Object?>{
      'type': 'decoration',
      'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:book'},
    },
  },
};

final List<JsonMap> everyAction = <JsonMap>[
  <String, Object?>{'type': 'command', 'command': 'say {{ viewer.name }}', 'source': 'server'},
  <String, Object?>{'type': 'sound', 'sound': 'minecraft:ui.button.click', 'source': 'master', 'volume': 1, 'pitch': 1},
  <String, Object?>{'type': 'message', 'message': 'Hello', 'trigger': 'any', 'when': 'true', 'cooldownTicks': 0},
  <String, Object?>{'type': 'title', 'title': '&6Hi', 'subtitle': 'there', 'fadeInTicks': 5, 'stayTicks': 20, 'fadeOutTicks': 5},
  <String, Object?>{'type': 'actionbar', 'text': 'bar'},
  <String, Object?>{'type': 'bossbar', 'id': 'lane', 'title': 'Boss', 'progress': '.5', 'color': 'red', 'style': 'solid', 'ticks': 40},
  <String, Object?>{'type': 'close'},
  <String, Object?>{'type': 'navigate', 'target': 'other', 'mode': 'push'},
  <String, Object?>{
    'type': 'inventory',
    'id': 'other',
    'args': <String, Object?>{'tab': 'one'},
  },
  <String, Object?>{'type': 'setSession', 'var': 'picked', 'value': 'stone'},
  <String, Object?>{'type': 'give', 'item': _item('bread', name: 'Loaf'), 'amount': '3', 'dropIfFull': false},
  <String, Object?>{'type': 'take', 'item': _item('emerald'), 'amount': '2', 'denyMessage': 'No emeralds'},
  <String, Object?>{'type': 'economy', 'op': 'withdraw', 'amount': '5', 'denyMessage': 'No money'},
  <String, Object?>{'type': 'delay', 'ticks': 5},
  <String, Object?>{
    'type': 'sequence',
    'steps': <Object?>[
      says('one'),
      <String, Object?>{...says('two'), 'atTicks': 10},
    ],
  },
  <String, Object?>{
    'type': 'parallel',
    'branches': <Object?>[_saying('left'), _saying('right')],
  },
  <String, Object?>{'type': 'repeat', 'times': 3, 'everyTicks': 4, 'steps': _saying('again'), 'while': 'viewer.level >= 0'},
  <String, Object?>{'type': 'if', 'when': 'viewer.level > 1', 'then': _saying('high'), 'else': _saying('low')},
  <String, Object?>{
    'type': 'switch',
    'on': 'viewer.level > 1',
    'cases': <String, Object?>{'true': _saying('case')},
    'default': _saying('default'),
  },
  <String, Object?>{'type': 'chance', 'percent': 50, 'then': _saying('lucky'), 'else': _saying('unlucky')},
  <String, Object?>{'type': 'cooldown', 'key': 'wait', 'ticks': 40, 'then': _saying('ready'), 'else': _saying('not yet')},
  <String, Object?>{'type': 'stop'},
  <String, Object?>{'type': 'call', 'action': 'done'},
  <String, Object?>{'type': 'teleport', 'world': 'minecraft:overworld', 'x': 1, 'y': 64, 'z': 2, 'yaw': 90, 'pitch': 0},
  <String, Object?>{'type': 'broadcast', 'message': 'All', 'scope': 'radius', 'radius': 20, 'permission': 'town.news'},
  <String, Object?>{'type': 'effect', 'effect': 'minecraft:speed', 'ticks': 100, 'amplifier': 1},
  <String, Object?>{'type': 'particle', 'particle': 'minecraft:heart', 'count': 4, 'offset': .5, 'at': 'viewer'},
  <String, Object?>{'type': 'animus:open-shop', 'shop': 'town:bakery'},
];

/// What an action does to those after it, and what a second click does.
List<Object?> pressed(JsonMap action) => <Object?>[
  action,
  // Its key means something to another one.
  if (action['type'] == 'cooldown') <String, Object?>{'type': 'cooldown', 'key': 'wait', 'ticks': 5, 'then': _saying('shared')},
  says('after {{ session.picked }}'),
];

/// The lists that a call can run.
final JsonMap namedActions = <String, Object?>{'done': _saying('done'), 'other': _saying('other')};

/// Why the server does not take [json].
List<String> guiRefuses(DocumentKind kind, JsonMap json) => <String>[
  for (final Diagnostic each in validateGui(kind, json))
    if (each.severity == DiagnosticSeverity.error) '${each.path}: ${each.message}',
];

/// Values for the settings of actions whose schema leaves them open.
Map<String, List<Object?>> actionSamples(String owner) => <String, List<Object?>>{
  '$owner.trigger': <Object?>['right_click'],
  '$owner.when': <Object?>['false'],
  '$owner.cooldownTicks': <Object?>[400],
  '$owner bossbar.progress': <Object?>['.25'],
  '$owner command.source': <Object?>['player'],
  '$owner sound.source': <Object?>['voice'],
  '$owner navigate.mode': <Object?>['back'],
  '$owner repeat.while': <Object?>['false'],
  '$owner if.when': <Object?>['false'],
  '$owner switch.on': <Object?>['2 > 5'],
  '$owner animus:open-shop.shop': <Object?>['town:other'],
  '$owner economy.op': <Object?>['deposit'],
  '$owner economy.amount': <Object?>['7'],
  '$owner call.action': <Object?>['other'],
};

/// Settings that every action has.
const Map<String, String> actionsAlike = <String, String>{
  'action if.when': 'action if.when',
  'action *.trigger': 'action.trigger',
  'action *.when': 'action.when',
  'action *.cooldownTicks': 'action.cooldownTicks',
};

const String noEffect = 'taken from Gloss without an effect';

const String refusedReason = 'refused: Animus does not have it, and the field says so';

/// What an action takes and Animus does nothing with.
Map<String, String> actionsUnseen(String owner) => <String, String>{
  '$owner title.priority*': noEffect,
  '$owner actionbar.*': noEffect,
  '$owner bossbar.priority*': noEffect,
  '$owner navigate.list': noEffect,
  for (final String field in refusedSequenceFields) '$owner sequence.$field': refusedReason,
};

/// The files that an action may open.
JsonMap? everyFile(DocumentKind kind, String id) => switch ((kind, id)) {
  (DocumentKind.inventory, 'town:other') => otherWindow,
  (DocumentKind.menu, 'town:other') => otherMenu,
  _ => null,
};

const JsonMap otherMenu = <String, Object?>{
  'offset': <Object?>[0, 1.6, 2.5],
  'components': <Object?>[
    <String, Object?>{
      'id': 'sign',
      'offset': <Object?>[0, 0, 0],
      'data': <String, Object?>{
        'type': 'button',
        'icon': <String, Object?>{'type': 'text', 'text': 'Another menu'},
        'actions': <Object?>[
          <String, Object?>{'type': 'navigate', 'mode': 'back'},
        ],
      },
    },
  ],
};
