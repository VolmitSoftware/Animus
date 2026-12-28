import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/motion/body_motion.dart';
import '../assets/mc_tint.dart' show mcOpaque;
import 'npc_look.dart';
import 'npc_picture.dart' show vectorOf;

/// The colours of `SpellcasterIllager.IllagerSpell`.
const Map<String, int> _colours = <String, int>{'summon_vex': 0xB2B2CC, 'fangs': 0x664C59, 'wololo': 0xB27F33, 'disappear': 0x4C4CCC, 'blindness': 0x191933};

/// What rises from the hands of an evoker that casts a spell.
List<StageThing> spellSparks(String key, NpcLook look, BodyMotion motion) {
  final int? colour = look.type == 'minecraft:evoker' ? _colours[look.settings['spell']] : null;
  if (colour == null) return const <StageThing>[];
  final Vector3 middle = vectorOf(motion.place) + Vector3(0, 1.8 * look.scale, 0);
  return <StageThing>[
    ParticleSource(
      key,
      type: 'entity_effect',
      look: ParticleLook(colour: mcOpaque(colour)),
      births: (int tick) {
        final double turn = motion.bodyYaw * math.pi / 180 + math.cos(tick * 0.6662) * 0.25;
        final Vector3 hand = Vector3(math.cos(turn), 0, math.sin(turn)) * (0.6 * look.scale);
        return <ParticleBirth>[ParticleBirth(middle + hand), ParticleBirth(middle - hand)];
      },
    ),
  ];
}
