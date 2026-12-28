/// The mobs the client's layers draw, and every picture they take.
library;

import 'mc_baby_bodies.dart';
import 'mc_mob_bodies.dart';
import 'mc_mob_body.dart';

/// The mob bodies [mcMobBody] draws.
const List<String> mcMobBodyTypes = <String>[
  'minecraft:horse', 'minecraft:turtle', 'minecraft:frog', 'minecraft:llama', 'minecraft:armadillo', //
  'minecraft:allay', 'minecraft:axolotl', 'minecraft:bat', 'minecraft:bee', 'minecraft:blaze', 'minecraft:bogged', 'minecraft:breeze', //
  'minecraft:camel', 'minecraft:camel_husk', 'minecraft:cat', 'minecraft:cave_spider', 'minecraft:chicken', 'minecraft:cod', //
  'minecraft:copper_golem', 'minecraft:cow', 'minecraft:creaking', 'minecraft:creeper', 'minecraft:dolphin', 'minecraft:donkey', //
  'minecraft:drowned', 'minecraft:elder_guardian', 'minecraft:enderman', 'minecraft:endermite', 'minecraft:evoker', 'minecraft:fox', //
  'minecraft:frostbite', 'minecraft:ghast', 'minecraft:giant', 'minecraft:glow_squid', 'minecraft:goat', 'minecraft:guardian', 'minecraft:happy_ghast', //
  'minecraft:hoglin', 'minecraft:husk', 'minecraft:illusioner', 'minecraft:iron_golem', 'minecraft:magma_cube', 'minecraft:mooshroom', //
  'minecraft:mule', 'minecraft:nautilus', 'minecraft:ocelot', 'minecraft:panda', 'minecraft:parched', 'minecraft:parrot', //
  'minecraft:phantom', 'minecraft:pig', 'minecraft:piglin', 'minecraft:piglin_brute', 'minecraft:pillager', 'minecraft:polar_bear', //
  'minecraft:pufferfish', 'minecraft:rabbit', 'minecraft:ravager', 'minecraft:salmon', 'minecraft:sheep', 'minecraft:shulker', //
  'minecraft:silverfish', 'minecraft:skeleton', 'minecraft:skeleton_horse', 'minecraft:slime', 'minecraft:sniffer', 'minecraft:snow_golem', //
  'minecraft:spider', 'minecraft:squid', 'minecraft:stray', 'minecraft:strider', 'minecraft:sulfur_cube', 'minecraft:tadpole', //
  'minecraft:trader_llama', 'minecraft:tropical_fish', 'minecraft:vex', 'minecraft:villager', 'minecraft:vindicator', //
  'minecraft:wandering_trader', 'minecraft:warden', 'minecraft:witch', 'minecraft:wither', 'minecraft:wither_skeleton', 'minecraft:wolf', //
  'minecraft:zoglin', 'minecraft:zombie', 'minecraft:zombie_horse', 'minecraft:zombie_nautilus', 'minecraft:zombie_villager', //
  'minecraft:zombified_piglin',
];

/// Every texture a mob body may bind, for the extraction tool.
final List<String> mcMobTextureIds = () {
  final Set<String> ids = <String>{};
  void addBody(String type, Map<String, Object?> settings) {
    for (final McMobLayer layer in <McMobLayer>[...mcMobBody(type, settings)!.layers, ...?mcBabyBody(type, settings)?.layers]) {
      ids.add(layer.texture);
    }
  }

  const Map<String, Map<String, List<Object>>> choices = <String, Map<String, List<Object>>>{
    'minecraft:axolotl': <String, List<Object>>{'variant': mcAxolotlVariants},
    'minecraft:cat': <String, List<Object>>{'variant': mcCatVariants, 'collar': <String>['red']},
    'minecraft:chicken': <String, List<Object>>{'variant': mcClimates},
    'minecraft:copper_golem': <String, List<Object>>{'weather': mcCopperWeather},
    'minecraft:cow': <String, List<Object>>{'variant': mcClimates},
    'minecraft:creeper': <String, List<Object>>{'powered': <bool>[true]},
    'minecraft:horse': <String, List<Object>>{'color': mcHorseColors, 'markings': mcHorseMarkings},
    'minecraft:llama': <String, List<Object>>{'variant': mcLlamaVariants},
    'minecraft:frog': <String, List<Object>>{'variant': mcFrogVariants},
    'minecraft:fox': <String, List<Object>>{'type': <String>['red', 'snow']},
    'minecraft:mooshroom': <String, List<Object>>{'variant': mcMooshroomVariants},
    'minecraft:panda': <String, List<Object>>{'mainGene': mcPandaGenes},
    'minecraft:parrot': <String, List<Object>>{'variant': mcParrotVariants},
    'minecraft:pig': <String, List<Object>>{'variant': mcClimates},
    'minecraft:rabbit': <String, List<Object>>{'type': mcRabbitTypes},
    'minecraft:sheep': <String, List<Object>>{'color': <String>['red']},
    'minecraft:shulker': <String, List<Object>>{'color': mcDyes},
    'minecraft:tropical_fish': <String, List<Object>>{'pattern': mcTropicalPatterns},
    'minecraft:vex': <String, List<Object>>{'charging': <bool>[true]},
    'minecraft:villager': <String, List<Object>>{'type': mcVillagerTypes, 'profession': mcVillagerProfessions, 'level': mcVillagerLevels},
    'minecraft:zombie_villager': <String, List<Object>>{'type': mcVillagerTypes, 'profession': mcVillagerProfessions, 'level': mcVillagerLevels},
    'minecraft:wither': <String, List<Object>>{'invulnerableTicks': <int>[100], 'armored': <bool>[true]},
    'minecraft:wolf': <String, List<Object>>{'variant': mcWolfVariants, 'collar': <String>['red'], 'angry': <bool>[true]},
  };
  for (final String type in mcMobBodyTypes) {
    addBody(type, const <String, Object?>{});
    for (final MapEntry<String, List<Object>> setting in (choices[type] ?? const <String, List<Object>>{}).entries) {
      for (final Object value in setting.value) {
        addBody(type, <String, Object?>{setting.key: value});
      }
    }
  }
  // Every level badge and profession together with a tame wolf of each coat.
  for (final String level in mcVillagerLevels) {
    addBody('minecraft:villager', <String, Object?>{'profession': 'farmer', 'level': level});
    addBody('minecraft:zombie_villager', <String, Object?>{'profession': 'farmer', 'level': level});
  }
  for (final String variant in mcWolfVariants) {
    addBody('minecraft:wolf', <String, Object?>{'variant': variant, 'collar': 'red'});
    addBody('minecraft:wolf', <String, Object?>{'variant': variant, 'angry': true});
  }
  for (final String type in <String>['red', 'snow']) {
    addBody('minecraft:fox', <String, Object?>{'type': type, 'sleeping': true});
  }
  for (final String pattern in mcTropicalPatterns) {
    addBody('minecraft:tropical_fish', <String, Object?>{'pattern': pattern});
  }
  for (final bool angry in <bool>[false, true]) {
    for (final bool nectar in <bool>[false, true]) {
      addBody('minecraft:bee', <String, Object?>{'angry': angry, 'nectar': nectar});
    }
  }
  return ids.toList()..sort();
}();
