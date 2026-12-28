/// The ways an NPC goes: routes and recordings.
library;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/route_run.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/logic/recording/recording_facts.dart' show eventText;
import 'package:animus_editor/logic/recording/recording_model.dart';
import 'package:animus_editor/logic/recording/recording_play.dart';
import 'package:animus_editor/mc/npc/route_lines.dart';
import 'package:block_stage/block_stage.dart' show Eye, Vector3;

import 'settings_walk.dart';
import 'world_seen.dart';

/// A plain at height 64 with a step to climb at x 3, water from x 7 to 9 and
/// steps down from x 13 on.
final class WayLand implements VoxelWorld {
  const WayLand();

  static const Voxel _water = Voxel(<VoxelBox>[], fluid: VoxelFluid.water);

  @override
  Voxel? at(int x, int y, int z) {
    final int top = x >= 3 && x <= 4
        ? 65
        : x >= 13
        ? 62
        : 64;
    if (x >= 7 && x <= 9 && z.abs() <= 6 && y >= 61) return y < 64 ? _water : Voxel.air;
    return y < top ? Voxel.solid : Voxel.air;
  }

  @override
  bool loaded(int fromX, int fromZ, int toX, int toZ) => true;
}

const Eye _above = Eye(Vector3(4, 60, 4), yaw: 180, pitch: 80);
const Vector3 _ground = Vector3(0, 64, 0);

String _at(Place place) => '${place.x.toStringAsFixed(3)} ${place.y.toStringAsFixed(3)} ${place.z.toStringAsFixed(3)}';

/// Where [run] is and how it looks, every fifth tick up to [until].
Iterable<String> runSeen(RouteRun run, {int until = 2000}) sync* {
  run.plan(until: until);
  for (int tick = 0; tick <= run.known; tick += 5) {
    final BodyMotion motion = run.at(tick.toDouble(), mob: false);
    yield '$tick ${_at(motion.place)} ${motion.headYaw.toStringAsFixed(1)} ${motion.headPitch.toStringAsFixed(1)} ${motion.pose.name} ${motion.gait.name} '
        '${motion.swing?.share} ${run.wornAt(tick.toDouble())}';
  }
  yield '${run.length} ${run.back}';
  for (final BlockedLeg each in run.blocked) {
    yield 'no way at ${each.tick} to ${each.arrival} ${each.missing} ${each.jumped}';
  }
}

String _routeSeen(JsonMap json) => <String>[
  stageSeen(routeLines(RouteSpec(json), _ground), eye: _above),
  ...runSeen(RouteRun(json, from: wayFrom(json), land: const WayLand(), recording: recordingOf)),
].join('\n');

/// The recordings that the routes play.
Recording? recordingOf(String id) => _recordings[id];

/// Where somebody begins the way along [route].
Place wayFrom(JsonMap route) => RouteSpec(route).placed.firstOrNull?.y == 62 ? const Place(8.5, 62, -4.5) : const Place(.5, 64, .5);

JsonMap _point(num x, num y, num z, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'x': x, 'y': y, 'z': z, ...more};

JsonMap _route(JsonMap more) => <String, Object?>{'schemaVersion': 1, 'waitTicks': 5, ...more};

JsonMap recordingExample(String id) => <String, Object?>{
  'schemaVersion': 1,
  'revision': 1,
  'id': id,
  'recordedBy': '6b1e52a0-7d3c-4c55-9a5d-0f2f7a4f1c22',
  'world': 'world',
  'origin': <String, Object?>{'x': 1.5, 'y': 64, 'z': id == 'long' ? 4.5 : 2.5, 'yaw': 0, 'pitch': 0},
  'sampleTicks': 5,
  'durationTicks': 40,
  'speed': 1,
  'playback': 'loop',
  'description': 'Around the well',
  'tags': <Object?>['well'],
  'frames': <Object?>[
    <num>[0, 0, 0, 0, 0, 0, 1],
    <num>[20, 0, 0, 4, 90, 10, 3],
    <num>[40, -4, 0, 4, 0, 0, 1],
  ],
  'events': <Object?>[
    <String, Object?>{'tick': 5, 'type': 'swing'},
    <String, Object?>{
      'tick': 10,
      'type': 'equipment',
      'slot': 'main_hand',
      'item': <String, Object?>{'id': 'minecraft:torch', 'count': 1, 'components': '[enchantment_glint_override=true]'},
    },
    <String, Object?>{'tick': 15, 'type': 'use', 'x': 1, 'y': 64, 'z': 6, 'block': 'minecraft:oak_door'},
  ],
};

final Map<String, Recording?> _recordings = <String, Recording?>{
  for (final String id in const <String>['round', 'long']) id: Recording.parse(recordingExample(id)),
};

/// Routes with every setting, for the land of [WayLand].
final List<JsonMap> routeExamples = <JsonMap>[
  _route(<String, Object?>{
    'speed': 3,
    'loop': true,
    'points': <Object?>[_point(6, 64, .5), _point(11.5, 64, .5), _point(.5, 64, 9.5)],
  }),
  _route(<String, Object?>{
    'mode': 'swim',
    'points': <Object?>[_point(8.5, 62, 4.5), _point(8.5, 63, -4.5)],
  }),
  _route(<String, Object?>{
    'style': 'walk',
    'points': <Object?>[_point(11.5, 64, .5), _point(16.5, 62, .5)],
  }),
  _route(<String, Object?>{
    'order': 'pingpong',
    'waitTicks': <Object?>[5, 40],
    'jitter': 2,
    'startOffset': 'random',
    'points': <Object?>[
      _point(.5, 64, 5.5, <String, Object?>{
        'waitTicks': <Object?>[10, 20],
        'speed': 4,
        'jitter': 1,
        'style': 'walk',
      }),
      _point(.5, 64, 15.5, <String, Object?>{'waitTicks': 10}),
      _point(9.5, 64, 15.5, <String, Object?>{
        'style': 'walk',
        'teleport': <String, Object?>{'x': 20.5, 'y': 62, 'z': .5, 'yaw': 90, 'pitch': 20, 'world': 'cellar'},
      }),
      _point(11.5, 64, .5, <String, Object?>{'style': 'walk'}),
    ],
  }),
  _route(<String, Object?>{
    'points': <Object?>[
      _point(.5, 64, 5.5, <String, Object?>{
        'next': <Object?>[
          <String, Object?>{'to': 1, 'weight': 1},
          <String, Object?>{'to': 2, 'weight': 3},
        ],
      }),
      _point(.5, 64, 15.5, <String, Object?>{
        'next': <Object?>[
          <String, Object?>{'to': 0},
        ],
      }),
      _point(-9.5, 64, 15.5, <String, Object?>{
        'next': <Object?>[
          <String, Object?>{'to': 0},
        ],
      }),
    ],
  }),
  _route(<String, Object?>{
    'order': 'random',
    'linkDistance': 12,
    'points': <Object?>[
      _point(.5, 64, 5.5, <String, Object?>{'weight': 5}),
      _point(-9.5, 64, 5.5, <String, Object?>{'weight': 1}),
      _point(-9.5, 64, 25.5),
    ],
    'guides': <Object?>[_point(-9.5, 64, 15.5)],
  }),
  _route(<String, Object?>{
    'order': 'wander',
    'wander': <String, Object?>{'radius': 6, 'height': 2},
    'points': <Object?>[_point(.5, 64, .5)],
  }),
  _route(<String, Object?>{
    'points': <Object?>[
      <String, Object?>{'recording': 'round', 'fromTick': 5, 'toTick': 30, 'playback': 'once', 'waitTicks': 10},
      <String, Object?>{
        'recording': 'round',
        'waitTicks': <Object?>[5, 15],
        'next': <Object?>[
          <String, Object?>{'to': 0, 'weight': 1},
          <String, Object?>{'to': 1, 'weight': 3},
        ],
      },
    ],
  }),
];

SeenKind routeKind(Map<String, JsonMap> schemas) => SeenKind(
  'route',
  schema: 'generated/route.schema.json',
  schemas: <String, JsonMap>{'generated/route.schema.json': schemas['generated/route.schema.json']!},
  examples: routeExamples,
  print: _routeSeen,
  samples: const <String, List<Object?>>{
    '*.recording': <Object?>['long'],
    '*.to': <Object?>[0, 1, 2],
  },
  unseen: const <String, String>{'route.seed=*': 'the clock of the stage has its own numbers, and New roll gives others'},
);

/// The way of a recording with its events, and somebody who plays it as it
/// says.
String _recordingSeen(JsonMap json) {
  final Recording recording = Recording.parse(json)!;
  final RecordingShow show = RecordingShow(recording, mode: RecordingMode.of(null, json['playback']));
  return <Object?>[
    recording.world,
    for (final RecordingFrame each in recording.frames) '${each.tick} ${recording.poseAt(each.tick).x} ${recording.poseAt(each.tick).z}',
    for (final RecordingEvent each in recording.events) '${each.tick} ${eventText(each)}',
    for (int tick = 0; tick < 200; tick++) '${show.at(tick).cursor} ${show.at(tick).equipment} ${show.swingAt(tick.toDouble())?.share}',
    for (int tick = 0; tick < 200; tick += 10)
      '${show.at(tick).pose.x} ${show.at(tick).pose.y} ${show.at(tick).pose.z} ${show.at(tick).pose.yaw} ${show.at(tick).pose.pitch} ${show.at(tick).pose.flags}',
  ].join('\n');
}

SeenKind recordingKind(Map<String, JsonMap> schemas) => SeenKind(
  'recording',
  schema: 'recording-v1.schema.json',
  schemas: <String, JsonMap>{'recording-v1.schema.json': schemas['recording-v1.schema.json']!},
  examples: <JsonMap>[recordingExample('round')],
  print: _recordingSeen,
  samples: const <String, List<Object?>>{
    '*.frames': <Object?>[
      <Object?>[
        <Object?>[0, 0, 0, 0, 0, 0, 1],
        <Object?>[40, 1, 0, 1, 0, 0, 1],
      ],
    ],
    '*.block': <Object?>['minecraft:lever'],
    '*.id': <Object?>['minecraft:bow'],
  },
  unseen: const <String, String>{
    'recording.revision': 'counts the edits',
    'recording.id': 'its name in the Library',
    'recording.recordedBy': 'who made it',
    'recording.sampleTicks': 'each frame carries its own tick',
    'recording.description': 'for whoever reads the file',
    'recording.tags': 'to find it in the Library',
    'recording.origin.yaw': 'the first frame says where it looks',
    'recording.origin.pitch': 'the first frame says where it looks',
  },
);
