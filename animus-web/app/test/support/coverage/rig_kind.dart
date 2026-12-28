import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/rig_show.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/logic/rig_sampler.dart' hide Vector3;
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_with_rig.dart';
import 'package:animus_editor/mc/rig/clip_show.dart';
import 'package:animus_editor/mc/theatre/event_effects.dart';
import 'package:animus_editor/screens/rig/event_words.dart' show eventSummary;
import 'package:block_stage/block_stage.dart' show Eye, Vector3;

import '../../fixtures.dart';
import 'settings_walk.dart';
import 'world_seen.dart';

const Eye _front = Eye(Vector3(2, 2, 6), yaw: 160, pitch: 8), _side = Eye(Vector3(-6, 5, 1), yaw: -110, pitch: 30);

/// Somebody in armor, for what hangs on the sockets.
final NpcLook _knight = NpcLook.fromDefinition(<String, Object?>{
  'type': 'minecraft:player',
  'name': '',
  'equipment': <String, Object?>{
    for (final (String slot, String item) in const <(String, String)>[
      ('main_hand', 'iron_sword'), ('off_hand', 'torch'), ('head', 'carved_pumpkin'), ('chest', 'paper'), ('legs', 'stick'), ('feet', 'sand'), //
    ])
      slot: <String, Object?>{'id': 'minecraft:$item'},
  },
});

/// A mount, for the two sockets that nobody else fills.
final NpcLook _mare = NpcLook.fromDefinition(const <String, Object?>{
  'type': 'minecraft:horse',
  'name': '',
  'equipment': <String, Object?>{
    'body': <String, Object?>{'id': 'minecraft:paper'},
    'saddle': <String, Object?>{'id': 'minecraft:stick'},
  },
});

Clip _clipOf(String name) => Clip.fromJson(readFixture('animation/clips/golem-$name.json')! as JsonMap);
final Map<String, Clip> _clips = <String, Clip>{
  for (final Clip clip in <Clip>[_clipOf('walk'), _clipOf('bow'), _clipOf('wave')]) clip.id: clip,
};

String _picture(NpcRig rig, Map<String, BonePose>? bones, double time) {
  final NpcPicture picture = npcWithRig(_knight, const BodyMotion(), models: seenModels, rig: rig, bones: bones, time: time);
  return <Object?>[
    for (final Eye eye in const <Eye>[_front, _side]) stageSeen(picture.things, eye: eye, time: time),
    ...picture.notes,
    ...picture.undrawn,
  ].join('\n');
}

/// The rig at rest, standing and walking.
String _rigSeen(JsonMap json) {
  final NpcRig rig = NpcRig(json);
  if (rig.rig == null) return 'not read';
  return <String>[
    _picture(rig, null, 0),
    stageSeen(
      npcWithRig(_mare, const BodyMotion(), models: seenModels, rig: rig).things,
      eye: _front,
    ),
    for (final bool walks in const <bool>[false, true])
      for (final double tick in const <double>[7, 13])
        _picture(rig, RigShow(rig.rig!, (String id) => _clips[id], walking: (int _) => walks).posesAt(tick), tick),
  ].join('\n');
}

/// The clip on its rig over two rounds, with what its events leave, and the
/// words of its time line.
String _clipSeen(JsonMap json) {
  if (json['rig'] != 'town:golem') return 'without a rig';
  final NpcRig rig = NpcRig(_golem);
  final Clip clip = Clip.fromJson(json);
  final RigShow show = RigShow.clip(rig.rig!, (String id) => id == clip.id ? clip : null, clip.id);
  final List<Object?> out = <Object?>[for (final Object? each in asList(json['events'])) '${asMap(each)['tick']} ${eventSummary(asMap(each))}'];
  for (int tick = 0; tick <= clip.durationTicks * 2 + 4; tick++) {
    out.add(_picture(rig, show.posesAt(tick.toDouble()), tick.toDouble()));
    for (final ClipEvent each in ClipShow(rig.rig!, clip).fires((tick: tick - 1, backwards: false), (tick: tick.toDouble(), backwards: false))) {
      final StageEvent event = StageEvent(0, '', each.capability.replaceFirst('animus:', ''), each.arguments);
      out.add(
        stageSeen(
          eventEffects(event, key: 'event', at: Vector3.zero),
          eye: _front,
          time: 5,
        ),
      );
    }
  }
  return out.join('\n');
}

final JsonMap _golem = readFixture('animation/rigs/golem.json')! as JsonMap;

List<Object?> _at(num x, num y, num z) => <Object?>[x, y, z];

JsonMap _bone(String id, JsonMap visual, {String parent = 'root'}) => <String, Object?>{
  'id': id,
  'parent': parent,
  'pivot': _at(0, 1, 0),
  'rotation': _at(0, 10, 0),
  'visual': visual,
};

SeenKind rigKind(Map<String, JsonMap> schemas) => SeenKind(
  'rig',
  schema: 'rig-v1.schema.json',
  schemas: <String, JsonMap>{'rig-v1.schema.json': schemas['rig-v1.schema.json']!},
  examples: <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': 'town:golem',
      'units': 'blocks',
      'body': 'hidden',
      'bones': <Object?>[
        <String, Object?>{'id': 'root', 'pivot': _at(0, 0, 0), 'rotation': _at(0, 0, 0)},
        <String, Object?>{'id': 'torso', 'parent': 'root', 'pivot': _at(0, 1, 0)},
        _bone('head', <String, Object?>{
          'type': 'item',
          'item': <String, Object?>{'id': 'minecraft:carved_pumpkin', 'count': 1, 'components': '[enchantment_glint_override=false]'},
          'itemDisplay': 'head',
          'translation': _at(0, .2, 0),
          'rotation': _at(0, 0, 0),
          'scale': _at(1, 1, 1),
        }, parent: 'torso'),
        _bone('arm', <String, Object?>{'type': 'block', 'block': 'minecraft:sand', 'translation': _at(1, 0, 0)}),
        _bone('blade', const <String, Object?>{
          'type': 'item',
          'item': <String, Object?>{'id': 'minecraft:torch', 'count': 1},
          'itemDisplay': 'ground',
        }),
        _bone('spare', const <String, Object?>{'type': 'none'}),
        _bone('label', <String, Object?>{
          'type': 'text',
          'text': '&6Golem of the old mill',
          'billboard': 'fixed',
          'background': '#40000000',
          'shadow': true,
          'lineWidth': 200,
          'translation': _at(0, 1, 0),
        }),
      ],
      'sockets': const <String, Object?>{
        'main_hand': 'arm',
        'off_hand': 'torso',
        'head': 'head',
        'chest': 'torso',
        'legs': 'torso',
        'feet': 'root',
        'body': 'torso',
        'saddle': 'torso',
      },
      'animations': const <String, Object?>{'idle': 'town:golem/wave', 'walk': 'town:golem/walk'},
    },
  ],
  print: _rigSeen,
  refuses: (JsonMap json) => <String>[if (NpcRig(json).rig == null) 'not read'],
  samples: const <String, List<Object?>>{
    'item.id': <Object?>['minecraft:iron_sword'],
    'item.components': <Object?>['[enchantment_glint_override=true]'],
    'bone.parent': <Object?>['root'],
    'bone.visual.block': <Object?>['minecraft:carved_pumpkin'],
    '*.background': <Object?>['#80FF0000'],
  },
  unseen: const <String, String>{
    'rig.revision': 'counts the edits',
    'item.count': 'one item is drawn whatever the count is',
    'visual.type=none': 'nothing to see',
  },
);

JsonMap _track(String bone, String target, List<Object?> keyframes, {String blend = 'replace'}) => <String, Object?>{
  'bone': bone,
  'target': target,
  'blend': blend,
  'keyframes': keyframes,
};

JsonMap _key(num tick, Object? value, {String easing = 'linear'}) => <String, Object?>{'tick': tick, 'value': value, 'easing': easing};

SeenKind clipKind(Map<String, JsonMap> schemas) => SeenKind(
  'animation',
  schema: 'animation-v1.schema.json',
  schemas: <String, JsonMap>{'animation-v1.schema.json': schemas['animation-v1.schema.json']!},
  examples: <JsonMap>[
    <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': 'town:golem/nod',
      'rig': 'town:golem',
      'durationTicks': 10,
      'loop': 'once',
      'tracks': <Object?>[
        _track('head', 'rotation', <Object?>[_key(0, _at(5, 0, 0)), _key(6, _at(30, 0, 0))], blend: 'add'),
        _track('torso', 'translation', <Object?>[_key(0, _at(0, .1, 0)), _key(8, _at(0, .5, 0))]),
        _track('head', 'scale', <Object?>[_key(0, _at(1, 1, 1)), _key(8, _at(2, 1, 1))]),
        _track('arm', 'visible', <Object?>[_key(0, true, easing: 'hold'), _key(5, false, easing: 'hold')]),
      ],
      'events': const <Object?>[
        <String, Object?>{
          'tick': 3,
          'capability': 'animus:spawn-particle',
          'arguments': <String, Object?>{'particle': 'minecraft:flame', 'count': 4},
        },
      ],
    },
  ],
  print: _clipSeen,
  samples: <String, List<Object?>>{
    'track.bone': const <Object?>['torso', 'root'],
    'event.arguments': const <Object?>[
      <String, Object?>{'particle': 'minecraft:heart', 'count': 9},
    ],
  },
  unseen: const <String, String>{'animation.revision': 'counts the edits', 'animation.id': 'its name in the lists'},
);
