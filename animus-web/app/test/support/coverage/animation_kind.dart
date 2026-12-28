import 'package:animus_editor/logic/gui/gui_expression.dart' show sampleCondition;
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_text.dart';
import 'package:animus_editor/logic/gui/play/animation_round.dart';
import 'package:animus_editor/logic/gui/text_animation.dart';
import 'package:animus_editor/mc/npc/mc_text.dart' show McTextRun;
import 'package:animus_editor/model/document_kind.dart';

import 'every_action.dart' show guiRefuses;
import 'settings_walk.dart';

/// What `TextAnimation.parse` reads. Gloss has no schema for it.
const JsonMap _schema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'required': <Object?>['frames'],
  'properties': <String, Object?>{
    'schemaVersion': <String, Object?>{'const': 1},
    'revision': <String, Object?>{'type': 'integer', 'minimum': 1},
    'show': <String, Object?>{'type': 'boolean'},
    'mode': <String, Object?>{
      'enum': <Object?>['ascend', 'descend', 'ascend_descend', 'random'],
    },
    'frameIntervalMs': <String, Object?>{'type': 'integer', 'minimum': 1, 'maximum': 60000},
    'frames': <String, Object?>{
      'type': 'array',
      'minItems': 1,
      'items': <String, Object?>{'type': 'string'},
    },
  },
};

/// What the page plays in one round.
String _played(JsonMap json) {
  final AnimationRound round = AnimationRound('town:title', json);
  final List<Object?> frames = asList(json['frames']);
  return <Object?>[
    !json.containsKey('show') || sampleCondition(json['show']),
    round.length,
    for (int step = 0; step < round.steps; step++)
      '${round.startOf(step)} ${guiTextRuns(textAnimationPreviewText('${frames[round.frameAt(round.startOf(step))]}')).map((McTextRun run) => '${run.text} ${run.color}').join('|')}',
  ].join('\n');
}

final SeenKind animationKind = SeenKind(
  'text animation',
  schema: 'text-animation',
  schemas: const <String, JsonMap>{'text-animation': _schema},
  examples: const <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'show': true,
      'mode': 'ascend',
      'frameIntervalMs': 100,
      'frames': <Object?>['&6Fresh', '&cbread', '[FF0000]', 'today'],
    },
  ],
  print: _played,
  refuses: (JsonMap json) => guiRefuses(DocumentKind.textAnimation, json),
  unseen: const <String, String>{'text animation.revision': 'counts the edits'},
);
