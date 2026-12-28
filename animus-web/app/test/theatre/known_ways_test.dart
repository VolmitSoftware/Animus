import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/dry_run.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/npc/npc_look.dart' show NpcPose;
import 'package:animus_editor/mc/theatre/known_ways.dart';
import 'package:animus_editor/mc/theatre/npc_actor.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

const JsonMap _npc = <String, Object?>{
  'type': 'minecraft:player',
  'position': <String, Object?>{'x': 0, 'y': 64, 'z': 0, 'yaw': 0},
  'anchors': <String, Object?>{
    'door': <String, Object?>{'x': 3, 'y': 64, 'z': 0, 'yaw': 90},
  },
};

JsonMap _point(num x, num z) => <String, Object?>{'x': x, 'y': 64, 'z': z};

final Map<String, JsonMap> _files = <String, JsonMap>{
  'route line': <String, Object?>{
    'speed': 2,
    'points': <Object?>[_point(2, 0), _point(2, 4)],
  },
  'route round': <String, Object?>{
    'speed': 2,
    'loop': true,
    'points': <Object?>[_point(4, 0), _point(4, 4), _point(0, 0)],
  },
  'recording dance': const <String, Object?>{
    'playback': 'once',
    'durationTicks': 40,
    'origin': <String, Object?>{'x': 2, 'y': 64, 'z': 0},
    'frames': <Object?>[
      <Object?>[0, 0, 0, 0, 90, 10, 1],
      <Object?>[20, 0, 0, 0, 90, 10, 3],
      <Object?>[40, 1, 0, 0, 180, 0, 1],
    ],
    'events': <Object?>[
      <String, Object?>{'tick': 5, 'type': 'swing'},
      <String, Object?>{
        'tick': 10,
        'type': 'equipment',
        'slot': 'main_hand',
        'item': <String, Object?>{'id': 'minecraft:torch', 'count': 1},
      },
    ],
  },
};

final KnownWays _ways = KnownWays(_npc, find: (DocumentKind kind, String id) => _files['${kind.name} $id']);

TheatreWay _way(String kind, JsonMap values, {Place from = const Place(0, 64, 0)}) => _ways.way(StageEvent(0, '', kind, values), from)!;

void main() {
  test('should tell the dry run where the NPC and its anchors are and how long its ways last', () {
    final DryRunAround around = _ways.around;
    expect(around.npc, <double>[0, 64, 0]);
    expect(around.anchors!['door']!.at, <double>[3, 64, 0]);
    expect(around.anchors!['door']!.yaw, 90);
    expect(around.lasts!(DocumentKind.route, 'line'), 20 + 20 + 20 + 40);
    expect(around.lasts!(DocumentKind.route, 'round'), isNull);
    expect(around.lasts!(DocumentKind.recording, 'dance'), 50);
    expect(around.lasts!(DocumentKind.route, 'gone'), isNull);
  });

  test('should walk a route from point to point with its waits and stay at its end', () {
    final TheatreWay line = _way('navigate', const <String, Object?>{'route': 'line'});
    expect(line.at(20), const Place(0, 64, 0));
    expect(line.at(30).x, closeTo(1, 1e-9));
    expect(line.at(70).z, closeTo(1, 1e-9));
    expect(line.at(500), const Place(2, 64, 4));
  });

  test('should go to the first point of a loop, however near another one is', () {
    final TheatreWay round = _way('navigate', const <String, Object?>{'route': 'round'}, from: const Place(4, 64, 5));
    expect(round.at(20 + 50), const Place(4, 64, 0));
    expect(round.at(20 + 50 + 20 + 40), const Place(4, 64, 4));
    expect(round.at(5000).y, 64);
    expect(round.lasts, isNull);
  });

  test('should show the style of the way', () {
    _files['route quiet'] = <String, Object?>{
      'style': 'sneak',
      'points': <Object?>[_point(9, 0)],
    };
    final NpcTheatre theatre = NpcTheatre(_npc, ways: _ways.way)..apply(const StageEvent(0, '', 'navigate', <String, Object?>{'route': 'quiet'}));
    expect(theatre.at(40).pose, NpcPose.sneaking);
  });

  test('should play a recording after the walk to its first frame', () {
    final NpcTheatre theatre = NpcTheatre(_npc, ways: _ways.way)..apply(const StageEvent(0, '', 'play-recording', <String, Object?>{'recording': 'dance'}));
    expect(theatre.placeAt(5), const Place(1, 64, 0));
    expect(theatre.recordedAt(9.5), isNull);
    expect(theatre.at(17).swing, const ArmSwing(2 / 6));
    expect(asMap(theatre.at(17).definition['equipment']), isEmpty);
    expect(asMap(asMap(theatre.at(22).definition['equipment'])['main_hand'])['id'], 'minecraft:torch');
    expect(identical(theatre.at(22).definition, theatre.at(23).definition), isTrue);
    expect(theatre.at(32).pose, NpcPose.sneaking);
    expect(theatre.placeAt(50), const Place(3, 64, 0));
    expect(theatre.arrives(most: 400), 50);
    final ActorStand stand = NpcActor(theatre).at(29, clock: 29, idles: false, viewer: const Place(0, 1.6, 3), tall: 1.8, mob: false);
    expect(wrapDegrees(stand.head), closeTo(90, .1));
    expect(stand.pitch, closeTo(10, .1));
  });
}
