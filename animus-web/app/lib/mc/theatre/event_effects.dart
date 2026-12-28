/// What an event leaves on a stage for a moment: a note for a sound, its
/// particles, an explosion.
library;

import 'package:block_stage/block_stage.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/effect_place.dart';
import '../../logic/motion/place.dart';
import '../../logic/offline/stage_event.dart';
import '../npc/npc_picture.dart' show vectorOf;
import 'npc_actor.dart';
import 'npc_theatre.dart';

/// Ticks that the note over the source of a sound keeps coming.
const int soundMarkTicks = 10;

/// Ticks after which nothing of any effect is left.
const int effectTicks = 120;

/// Ticks after which nothing of [event] is left on the stage.
int effectLength(StageEvent event) => switch (event.kind) {
  'play-sound' => 2 * soundMarkTicks,
  'spawn-particle' || 'explode' => effectTicks,
  'animate' when _sparks(event) != null => effectTicks,
  _ => 0,
};

/// The most particles one step sends.
const int _mostParticles = 64;

/// What Bukkit sends for a behavior, which names no speed.
const double _stepSpeed = 1;

/// Ticks between two notes.
const int _noteEvery = 5;

/// The particles of a critical hit.
String? _sparks(StageEvent event) => switch (event.values['animation']) {
  'crit' => 'crit',
  'magic_crit' => 'enchanted_hit',
  _ => null,
};

/// `TrackingEmitter`: the ticks it lasts and the tries of each, spread through
/// a body and away from its middle.
const int _sparkTicks = 3, _sparkTries = 16;

List<ParticleBirth> _sparksOf(Seeded random, Vector3 middle, Vector3 size) => <ParticleBirth>[
  for (int i = 0; i < _sparkTries; i++)
    if (Vector3(random.nextDouble() * 2 - 1, random.nextDouble() * 2 - 1, random.nextDouble() * 2 - 1) case final Vector3 way when way.length <= 1)
      ParticleBirth(middle + Vector3(way.x * size.x, way.y * size.y, way.z * size.z) * .25, way + const Vector3(0, .2, 0)),
];

/// What [event] shows at [at], under [key]. Empty when it shows nothing there.
/// [size] is that of the body whose middle is there.
List<StageThing> eventEffects(StageEvent event, {required String key, required Vector3 at, Vector3 size = const Vector3(.6, 1.8, .6), int seed = 1}) {
  final int from = event.tick;
  ParticleSource burst(String type, int count, double spread, {double speed = 0}) => ParticleSource(
    key,
    type: type,
    seed: Seeded.of(seed, from).nextBits(),
    until: from + 1,
    births: (int tick) => tick != from
        ? const <ParticleBirth>[]
        : ParticleBirth.burst(Seeded.of(seed, from, count), at, count: count, spread: Vector3(spread, spread, spread), speed: speed),
  );
  switch (event.kind) {
    case 'play-sound':
      return <StageThing>[
        ParticleSource(
          key,
          type: 'note',
          seed: Seeded.of(seed, from).nextBits(),
          until: (from + soundMarkTicks).toDouble(),
          births: (int tick) =>
              tick < from || tick > from + soundMarkTicks || (tick - from) % _noteEvery != 0 ? const <ParticleBirth>[] : <ParticleBirth>[ParticleBirth(at)],
        ),
      ];
    case 'spawn-particle':
      return <StageThing>[
        burst(
          asString(event.values['particle']) ?? '',
          (asInt(event.values['count']) ?? 1).clamp(1, _mostParticles),
          asDouble(event.values['spread']) ?? 0,
          speed: asDouble(event.values['speed']) ?? _stepSpeed,
        ),
      ];
    case 'explode':
      return <StageThing>[burst((asDouble(event.values['power']) ?? 1) < 2 ? 'explosion' : 'explosion_emitter', 1, 0)];
    case 'animate' when _sparks(event) != null:
      return <StageThing>[
        ParticleSource(
          key,
          type: _sparks(event)!,
          seed: Seeded.of(seed, from).nextBits(),
          until: (from + _sparkTicks).toDouble(),
          births: (int tick) => tick < from || tick >= from + _sparkTicks ? const <ParticleBirth>[] : _sparksOf(Seeded.of(seed, tick), at, size),
        ),
      ];
    default:
      return const <StageThing>[];
  }
}

/// What of [events] is left at the tick [now]. [feet] is where the NPC of
/// [theatre] stands and [size] its body; [viewer] is the eye of the player who
/// started them. Without a theatre it is that player who stands there.
List<StageThing> effectsAt(
  double now,
  List<StageEvent> events, {
  required String key,
  required NpcTheatre? theatre,
  required Place feet,
  required Vector3 size,
  required Place viewer,
}) {
  Vector3 source(StageEvent event) {
    if (event.values['atPlayer'] != null && theatre != null) return vectorOf(viewer) - const Vector3(0, .7, 0);
    if (NpcTheatre.placeOf(event.values['at']) case final Place at when theatre != null) {
      final Place away = at - theatre.home;
      return vectorOf(away.length <= NpcActor.near ? away : away * (NpcActor.near / away.length));
    }
    return vectorOf(effectPlace(feet, size.y, height: asDouble(event.values['height'])));
  }

  return <StageThing>[
    for (final (int index, StageEvent event) in events.indexed)
      if (event.tick <= now && event.tick > now - effectLength(event) && (event.values['atPlayer'] != null || (theatre?.isOf(event) ?? true)))
        ...eventEffects(event, key: '$key/$index', at: source(event), size: size),
  ];
}
