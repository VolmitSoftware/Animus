import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/theatre/event_effects.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

const Vector3 at = Vector3(1, 2, 3);

List<StageThing> of(String kind, Map<String, Object?> values, {int seed = 1}) => eventEffects(StageEvent(20, '', kind, values), key: 'e', at: at, seed: seed);
List<ParticleBirth> births(ParticleSource source, int tick) => source.births(tick);

void main() {
  test('should mark a sound with notes for ten ticks at its source', () {
    final ParticleSource note = of('play-sound', const <String, Object?>{'sound': 'minecraft:ui.button.click'}).single as ParticleSource;
    expect(<Object?>[note.key, note.type, note.until], <Object?>['e', 'note', 30]);
    expect(births(note, 20).single.place, at);
    expect(births(note, 19), isEmpty);
    expect(births(note, 31), isEmpty);
  });

  test('should send the particles of a step in one tick, as many and as far apart as it says', () {
    final ParticleSource flames =
        of('spawn-particle', const <String, Object?>{'particle': 'minecraft:flame', 'count': 40, 'spread': 2}).single as ParticleSource;
    expect(flames.type, 'minecraft:flame');
    expect(births(flames, 20), hasLength(40));
    expect(births(flames, 21), isEmpty);
    expect(
      births(flames, 20).map((ParticleBirth each) => each.place).toList(),
      births(flames, 20).map((ParticleBirth each) => each.place).toList(),
      reason: 'the same roll each time',
    );
    expect(births(flames, 20).any((ParticleBirth each) => each.place.distanceTo(at) > 1.5), isTrue);
    final ParticleSource still = of('spawn-particle', const <String, Object?>{'particle': 'minecraft:heart', 'count': 3, 'spread': 0}).single as ParticleSource;
    expect(births(still, 20).every((ParticleBirth each) => each.place == at), isTrue);
  });

  test('should let the particles of a behavior fly, and those of a window hang', () {
    ParticleBirth first(Map<String, Object?> more) =>
        births(of('spawn-particle', <String, Object?>{'particle': 'minecraft:flame', 'count': 1, ...more}).single as ParticleSource, 20).single;
    expect(first(const <String, Object?>{}).speed.length, greaterThan(0));
    expect(first(const <String, Object?>{'speed': 0}).speed, Vector3.zero);
  });

  test('should throw sparks off a body for three ticks at a critical hit', () {
    final ParticleSource sparks = of('animate', const <String, Object?>{'animation': 'crit'}).single as ParticleSource;
    expect(sparks.type, 'crit');
    expect((of('animate', const <String, Object?>{'animation': 'magic_crit'}).single as ParticleSource).type, 'enchanted_hit');
    expect(<bool>[for (int tick = 19; tick < 24; tick++) births(sparks, tick).isNotEmpty], <bool>[false, true, true, true, false]);
    expect(births(sparks, 21).every((ParticleBirth each) => (each.place - at).length <= .5), isTrue);
    expect(of('animate', const <String, Object?>{'animation': 'swing'}), isEmpty);
  });

  test('should show an explosion as the client does for its power', () {
    String type(num power) => (of('explode', <String, Object?>{'power': power}).single as ParticleSource).type;
    expect(<String>[type(1), type(2), type(4)], <String>['explosion', 'explosion_emitter', 'explosion_emitter']);
  });

  test('should leave out what another NPC does, and show it at the player who sees it', () {
    final NpcTheatre theatre = NpcTheatre(const <String, Object?>{}, npc: 'one');
    int shown(String npc, [Map<String, Object?> more = const <String, Object?>{}]) => effectsAt(
      21,
      <StageEvent>[
        StageEvent(20, npc, 'spawn-particle', <String, Object?>{'particle': 'minecraft:heart', ...more}),
      ],
      key: 'fx',
      theatre: theatre,
      feet: Place.zero,
      size: const Vector3(.6, 1.8, .6),
      viewer: const Place(0, 1.6, 3),
    ).length;
    expect(
      <int>[
        shown('one'),
        shown('two'),
        shown('two', const <String, Object?>{'atPlayer': 'p'}),
      ],
      <int>[1, 0, 1],
    );
  });

  test('should leave everything else to the page', () {
    expect(of('message', const <String, Object?>{'text': 'hi'}), isEmpty);
  });
}
