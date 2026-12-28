import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';

import 'every_action.dart';
import 'settings_walk.dart';
import 'world_seen.dart';

JsonMap _sign(Object? lines, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'schemaVersion': 3,
  'revision': 1,
  'anchor': <String, Object?>{
    'world': 'minecraft:overworld',
    'position': <Object?>[10, 66, 10],
  },
  'lines': lines,
  ...more,
};

/// Every setting of the style that all displays have.
const JsonMap everyStyle = <String, Object?>{
  'billboard': 'center',
  'shadow': true,
  'seeThrough': false,
  'textAlignment': 'left',
  'backgroundArgb': '#80112233',
  'textOpacity': 200,
  'lineWidth': 60,
  'blockLight': 7,
  'skyLight': 3,
  'viewRange': 1,
  'shadowRadius': 1,
  'shadowStrength': .5,
  'scaleX': 1,
  'scaleY': 1,
  'scaleZ': 1,
};

final List<JsonMap> _signs = <JsonMap>[
  _sign(
    <Object?>[
      'Welcome to the town of many words {{ time.ticks }}',
      null,
      <String, Object?>{'text': '&6Short', 'show': true},
      <String, Object?>{
        'item': <String, Object?>{'type': 'item', 'item': 'minecraft:torch'},
        'scale': 1,
        'show': true,
      },
      <String, Object?>{'head': 'Notch', 'scale': 1},
      <String, Object?>{'block': 'minecraft:sand', 'scale': 1},
      <String, Object?>{'entity': 'minecraft:pig', 'scale': 1},
    ],
    more: const <String, Object?>{'style': everyStyle, 'yaw': 10, 'pitch': 5, 'refreshTicks': 10, 'show': true, 'viewDistance': 48},
  ),
  // Turned once and fixed, where the two angles show.
  _sign(
    const <Object?>['Fixed {{ time.ticks }}'],
    more: const <String, Object?>{
      'style': <String, Object?>{'billboard': 'fixed'},
      'yaw': 10,
      'pitch': 5,
      'refresh': <String, Object?>{'contentTicks': 20, 'visibilityTicks': 10, 'motionTicks': 10},
      'variants': <Object?>[
        <String, Object?>{
          'id': 'night',
          'priority': 1,
          'when': 'viewer.level > 1',
          'presentation': <String, Object?>{
            'lines': <Object?>['Night'],
            'style': <String, Object?>{'shadow': true},
          },
        },
      ],
    },
  ),
  <String, Object?>{
    ..._sign(null)..remove('lines'),
    'pages': <Object?>[
      <String, Object?>{
        'id': 'news',
        'lines': <Object?>['News'],
        'show': true,
      },
      <String, Object?>{
        'id': 'rules',
        'lines': <Object?>['Rules', 'Two'],
      },
      <String, Object?>{
        'id': 'more',
        'lines': <Object?>['More'],
      },
    ],
    'hitbox': <String, Object?>{'width': 1.2, 'height': .35, 'perLine': true},
    'actions': <Object?>[
      <String, Object?>{'type': 'navigate', 'mode': 'page', 'target': 'more', 'trigger': 'any', 'when': 'true', 'cooldownTicks': 0},
    ],
  },
  // A hologram has no window to close and no lists to call.
  for (final JsonMap action in everyAction)
    if (_sign(const <Object?>['One action'], more: <String, Object?>{'actions': pressed(action)}) case final JsonMap sign
        when guiRefuses(DocumentKind.hologram, sign).isEmpty)
      sign,
];

final Map<String, List<Object?>> styleSamples = <String, List<Object?>>{
  'iconDisplayStyle.backgroundArgb': <Object?>['#FF445566'],
  'iconDisplayStyle.glowColor': <Object?>['#FF00FF00'],
};

const Map<String, String> styleUnseen = <String, String>{'iconDisplayStyle.cullingWidth': notUsed, 'iconDisplayStyle.cullingHeight': notUsed};

const String notUsed = 'the server does not use it, and the field says so',
    readsAgain = 'how often the server reads it again',
    pickedVariant = 'the preview shows the variant that is picked';

SeenKind hologramKind(Map<String, JsonMap> schemas) => SeenKind(
  'hologram',
  schema: 'gloss/gloss-holograms.schema.json',
  schemas: schemas,
  examples: _signs,
  print: (JsonMap json) => hologramSeen(json, find: everyFile),
  refuses: (JsonMap json) => guiRefuses(DocumentKind.hologram, json),
  samples: <String, List<Object?>>{
    ...styleSamples,
    ...actionSamples('action'),
    'action.type': const <Object?>['stop'],
    'action.target': const <Object?>['rules'],
    'hologram.show': const <Object?>['false'],
    'variant.when': const <Object?>['false'],
  },
  unseen: <String, String>{
    ...styleUnseen,
    'iconDisplayStyle.glowColor': 'the client outlines no text, and the server gives it to nothing else here',
    '*.revision': 'counts the edits',
    'hologram.anchor.*': 'the stage puts the land of the server around it',
    'hologram.preset': refusedReason,
    '*.box': refusedReason,
    '*.particleLayers': refusedReason,
    'hologram.viewDistance': 'how near the player has to be before the server shows it',
    'displayRefresh.visibilityTicks': readsAgain,
    'displayRefresh.motionTicks': readsAgain,
    'variant.id': 'the name of the variant in the editor',
    'variant.priority': pickedVariant,
    'variant.when': pickedVariant,
    'action.trigger=null': 'the same as any',
    'action.mode=*': 'refused: a hologram has only pages, and the choice does not offer it',
  },
);
