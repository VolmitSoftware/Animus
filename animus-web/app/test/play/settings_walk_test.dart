import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:test/test.dart';

import '../support/coverage/settings_walk.dart';

const JsonMap _schema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'properties': <String, Object?>{
    'version': <String, Object?>{'const': 1},
    'title': <String, Object?>{'type': 'string'},
    'log': <String, Object?>{'type': 'boolean'},
    'steps': <String, Object?>{
      'type': 'array',
      'items': <String, Object?>{r'$ref': r'#/$defs/step'},
    },
  },
  r'$defs': <String, Object?>{
    'step': <String, Object?>{
      'type': 'object',
      'required': <Object?>['type'],
      'properties': <String, Object?>{
        'type': <String, Object?>{
          'enum': <Object?>['say', 'wait', 'nod'],
        },
      },
      'allOf': <Object?>[
        <String, Object?>{
          'if': <String, Object?>{
            'properties': <String, Object?>{
              'type': <String, Object?>{'const': 'wait'},
            },
          },
          'then': <String, Object?>{
            'properties': <String, Object?>{
              'ticks': <String, Object?>{'type': 'integer', 'minimum': 1},
              'why': true,
            },
          },
        },
      ],
    },
  },
};

SettingsSeen _walk(
  String Function(JsonMap json) print, {
  Map<String, String> unseen = const <String, String>{},
  Map<String, List<Object?>> samples = const <String, List<Object?>>{},
}) => walkSettings(
  SeenKind(
    'talk',
    schema: 'talk',
    schemas: const <String, JsonMap>{'talk': _schema},
    examples: const <JsonMap>[
      <String, Object?>{
        'version': 1,
        'title': 'Hello',
        'steps': <Object?>[
          <String, Object?>{'type': 'say'},
          <String, Object?>{'type': 'wait', 'ticks': 5},
        ],
      },
    ],
    print: print,
    unseen: unseen,
    samples: samples,
  ),
);

void main() {
  test('should name what changes the print, by the block that has it', () {
    final SettingsSeen all = _walk(
      (JsonMap json) => '$json',
      samples: const <String, List<Object?>>{
        'step wait.why': <Object?>['tired'],
      },
    );
    expect(all.missing, isEmpty);
    expect(all.seen, <String>{'talk.title', 'talk.log', 'talk.steps', 'step.type=say', 'step.type=wait', 'step.type=nod', 'step wait.ticks', 'step wait.why'});
  });

  test('should name what changes nothing, and each value that looks like another', () {
    final SettingsSeen some = _walk((JsonMap json) => '${json['title']} ${asList(json['steps']).map((Object? each) => asMap(each)['type'] == 'say')}');
    expect(some.missing.keys, <String>{'talk.log', 'step wait.ticks', 'step wait.why', 'step.type=wait', 'step.type=nod'});
    expect(some.missing['step.type=nod'], 'looks like wait');
    expect(some.missing['step wait.why'], 'no valid value to try');
  });

  test('should let the short list pass, and name what stands on it for nothing', () {
    final SettingsSeen listed = _walk(
      (JsonMap json) => '${json['title']} ${json['steps']}',
      unseen: const <String, String>{'*.log': 'goes to a file', '*.why': 'a note', 'talk.title': 'seen after all'},
    );
    expect(listed.missing, isEmpty);
    expect(listed.stale, <String>{'talk.title'});
  });
}
