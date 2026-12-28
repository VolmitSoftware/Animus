import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/theatre/npc_actor.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart';
import 'package:test/test.dart';

/// Where the one who watches stands, south of an NPC that looks south.
const Place _viewer = Place(0, 1.6, 4);

NpcActor actor(List<(int, String, JsonMap)> events, {JsonMap more = const <String, Object?>{}}) {
  final NpcTheatre theatre = NpcTheatre(<String, Object?>{
    'type': 'minecraft:player',
    'position': const <String, Object?>{'x': 100, 'y': 70, 'z': 100, 'yaw': 180},
    'poses': const <String, Object?>{
      'west': <String, Object?>{'yaw': 90},
    },
    ...more,
  });
  for (final (int tick, String kind, JsonMap values) in events) {
    theatre.apply(StageEvent(tick, 'n', kind, values));
  }
  return NpcActor(theatre);
}

extension on NpcActor {
  ActorStand now(double script, {double clock = 0, bool idles = false}) => at(script, clock: clock, idles: idles, viewer: _viewer, tall: 1.8, mob: false);
}

void main() {
  test('should stand as its file says while nothing happens', () {
    final ActorStand stand = actor(const <(int, String, JsonMap)>[]).now(30);
    expect(<Object>[stand.place, stand.body, stand.head, stand.pitch, stand.walkSpeed], <Object>[Place.zero, 180.0, 180.0, 0.0, 0.0]);
  });

  test('should turn to the player with its head first and its body after', () {
    final NpcActor turns = actor(const <(int, String, JsonMap)>[
      (5, 'look', <String, Object?>{'player': 'p'}),
    ]);
    expect(turns.now(5).head, 180);
    final ActorStand under = turns.now(7);
    expect(wrapDegrees(under.head).abs(), inExclusiveRange(5, 175), reason: 'the client takes three ticks');
    final ActorStand after = turns.now(40);
    expect(wrapDegrees(after.head), closeTo(0, 1e-6));
    expect(wrapDegrees(after.body).abs(), lessThan(51));
  });

  test('should face the way it walks, with legs that move, and stay at the edge of the stage', () {
    final NpcActor walks = actor(const <(int, String, JsonMap)>[
      (
        0,
        'navigate',
        <String, Object?>{
          'at': <double>[130, 70, 100],
          'speed': 2,
        },
      ),
    ]);
    final ActorStand under = walks.now(16);
    expect(under.place.x, closeTo(1.5, 1e-6));
    expect(wrapDegrees(under.head), closeTo(-90, 1));
    expect(under.walkSpeed, greaterThan(.2));
    final ActorStand there = walks.now(100);
    expect(there.place.x, closeTo(NpcActor.near, 1e-6));
    expect(there.walkSpeed, lessThan(.01));
  });

  test('should know when the last of it can be seen', () {
    NpcActor to(int x) => actor(<(int, String, JsonMap)>[
      (
        10,
        'navigate',
        <String, Object?>{
          'at': <double>[100.0 + x, 70, 100],
          'speed': 2,
        },
      ),
    ]);
    expect(to(2).settles, 31);
    expect(to(200).settles, 51);
    expect(actor(const <(int, String, JsonMap)>[]).settles, 0);
  });

  test('should come back into the picture on its way home', () {
    final NpcActor walks = actor(const <(int, String, JsonMap)>[
      (
        0,
        'navigate',
        <String, Object?>{
          'at': <double>[110, 70, 100],
          'speed': 5,
        },
      ),
      (
        60,
        'navigate',
        <String, Object?>{
          'at': <double>[100, 70, 100],
          'speed': 5,
        },
      ),
    ]);
    expect(walks.now(40).place.x, closeTo(NpcActor.near, 1e-6));
    expect(walks.now(91).place.x, closeTo(2.5, 1e-6));
    expect(walks.now(110).place, Place.zero);
  });

  test('should be the same at a tick whichever way one gets there', () {
    final List<(int, String, JsonMap)> events = <(int, String, JsonMap)>[
      (3, 'pose', const <String, Object?>{'pose': 'west'}),
      (20, 'look', const <String, Object?>{'player': 'p'}),
    ];
    final NpcActor one = actor(events), other = actor(events);
    other
      ..now(80)
      ..now(4);
    expect(one.now(12.5), other.now(12.5));
    expect(wrapDegrees(one.now(12.5).head), closeTo(90, 1e-6));
  });

  test('should go on looking at who is near while the clock of the behavior rests', () {
    final NpcActor looks = actor(
      const <(int, String, JsonMap)>[],
      more: const <String, Object?>{
        'modules': <String, Object?>{
          'animus:look-close': <String, Object?>{'range': 10},
        },
      },
    );
    expect(looks.now(0).head, 180);
    expect(wrapDegrees(looks.now(0, clock: 40, idles: true).head), closeTo(0, 1e-6));
    expect(actor(const <(int, String, JsonMap)>[]).now(0, clock: 40, idles: true).head, 180);
  });

  test('should flinch when it is hit', () {
    final NpcActor hit = actor(const <(int, String, JsonMap)>[
      (10, 'animate', <String, Object?>{'animation': 'hurt'}),
    ]);
    expect(hit.now(9).walkSpeed, 0);
    expect(hit.now(11).walkSpeed, greaterThan(.5));
    expect(hit.now(40).walkSpeed, lessThan(.01));
  });
}
