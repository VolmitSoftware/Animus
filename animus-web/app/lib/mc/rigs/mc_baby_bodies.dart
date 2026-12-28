/// The young of the mobs: bodies of their own in the 26.4 client, not smaller
/// ones. A few types have none there and keep the grown body with the hit box
/// of a baby (frog, parrot, wandering trader, camel husk, zombie nautilus).
library;

import 'package:block_stage/block_stage.dart';

import 'mc_mob_bodies.dart';
import 'mc_mob_body.dart';
import 'mc_rig.dart';

/// The young of [type] with its own [settings], or null when the client has no
/// such body.
McMobBody? mcBabyBody(String type, Map<String, Object?> settings) {
  McMobBody simple(String layer, String texture, {List<String> poses = const <String>[]}) => McMobBody(layers: <McMobLayer>[McMobLayer(layer, texture, poses: poses)]);
  List<String> flags(List<String> keys) => <String>[for (final String key in keys) if (mcFlag(settings, key)) key];
  final String climate = mcChoice(settings, 'variant', mcClimates);
  final Object? collar = settings['collar'];
  final int? band = collar is String && mcDyes.contains(collar) ? mcDyeTint(collar) : null;

  switch (type) {
    case 'minecraft:armadillo':
      return simple('armadillo_baby#main', 'entity/armadillo/armadillo_baby', poses: <String>[mcArmadilloState(settings)]);
    case 'minecraft:axolotl':
      return simple('axolotl_baby#main', 'entity/axolotl/axolotl_${mcChoice(settings, 'variant', mcAxolotlVariants)}_baby', poses: flags(<String>['playingDead']));
    case 'minecraft:bee':
      return simple(
        'bee_baby#main',
        'entity/bee/bee${mcFlag(settings, 'angry') ? '_angry' : ''}${mcFlag(settings, 'nectar') ? '_nectar' : ''}_baby',
        poses: flags(<String>['stung']),
      );
    case 'minecraft:camel':
      return simple('camel_baby#main', 'entity/camel/camel_baby', poses: flags(<String>['sitting', 'dashing']));
    case 'minecraft:cat':
      final List<String> poses = flags(<String>['sitting', 'lying']);
      return McMobBody(
        layers: <McMobLayer>[
          McMobLayer('cat_baby#main', 'entity/cat/cat_${mcChoice(settings, 'variant', mcCatVariants)}_baby', poses: poses),
          if (band != null) McMobLayer('cat_baby#collar', 'entity/cat/cat_collar_baby', poses: poses, tint: band),
        ],
        frame: poses.contains('lying') ? mcLyingCat : null,
      );
    case 'minecraft:chicken':
      return simple('chicken_baby#main', 'entity/chicken/chicken_${climate}_baby');
    case 'minecraft:cow':
      return simple('cow_baby#main', 'entity/cow/cow_${climate}_baby');
    case 'minecraft:mooshroom':
      return simple('cow_baby#main', 'entity/cow/mooshroom_${mcChoice(settings, 'variant', mcMooshroomVariants)}_baby');
    case 'minecraft:dolphin':
      return simple('dolphin_baby#main', 'entity/dolphin/dolphin_baby');
    case 'minecraft:donkey':
    case 'minecraft:mule':
      return simple('donkey_baby#main', 'entity/horse/${type.substring(10)}_baby', poses: flags(<String>['chest']));
    case 'minecraft:horse':
      final String? markings = mcHorseMarkingsTexture(settings);
      return McMobBody(
        layers: <McMobLayer>[
          McMobLayer('horse_baby#main', '${mcHorseTexture(settings)}_baby'),
          if (markings != null) McMobLayer('horse_baby#main', '${markings}_baby'),
        ],
      );
    case 'minecraft:skeleton_horse':
      return simple('horse_baby#main', 'entity/horse/horse_skeleton_baby');
    case 'minecraft:zombie_horse':
      return simple('horse_baby#main', 'entity/horse/horse_zombie_baby');
    case 'minecraft:drowned':
      return const McMobBody(
        layers: <McMobLayer>[McMobLayer('drowned_baby#main', 'entity/zombie/drowned_baby'), McMobLayer('drowned_baby#outer', 'entity/zombie/drowned_outer_layer_baby')],
        armor: 'drowned_baby',
      );
    case 'minecraft:fox':
      final String coat = mcChoice(settings, 'type', const <String>['red', 'snow']) == 'snow' ? '_snow' : '';
      return simple(
        'fox_baby#main',
        'entity/fox/fox$coat${mcFlag(settings, 'sleeping') ? '_sleep' : ''}_baby',
        poses: flags(<String>['sitting', 'crouching', 'interested', 'pouncing', 'sleeping', 'faceplanted']),
      );
    case 'minecraft:frostbite':
      return const McMobBody(layers: <McMobLayer>[McMobLayer('frostbite_baby#main', 'entity/zombie/frostbite_baby')], armor: 'frostbite_baby');
    case 'minecraft:goat':
      return simple('goat_baby#main', 'entity/goat/goat_baby', poses: mcGoatHorns(settings));
    case 'minecraft:happy_ghast':
      return simple('happy_ghast_baby#main', 'entity/ghast/happy_ghast_baby');
    case 'minecraft:hoglin':
    case 'minecraft:zoglin':
      return simple('hoglin_baby#main', 'entity/hoglin/${type.substring(10)}_baby');
    case 'minecraft:husk':
    case 'minecraft:zombie':
      return McMobBody(layers: <McMobLayer>[McMobLayer('zombie_baby#main', 'entity/zombie/${type.substring(10)}_baby')], armor: 'zombie_baby');
    case 'minecraft:llama':
      return simple('llama_baby#main', 'entity/llama/llama_${mcChoice(settings, 'variant', mcLlamaVariants)}_baby');
    case 'minecraft:trader_llama':
      return const McMobBody(
        layers: <McMobLayer>[McMobLayer('llama_baby#main', 'entity/llama/llama_creamy_baby'), McMobLayer('llama_baby#decor', 'entity/equipment/llama_body/trader_llama_baby')],
      );
    case 'minecraft:nautilus':
      return simple('nautilus_baby#main', 'entity/nautilus/nautilus_baby');
    case 'minecraft:ocelot':
      return simple('ocelot_baby#main', 'entity/cat/ocelot_baby');
    case 'minecraft:panda':
      final String gene = mcPandaLook(mcChoice(settings, 'mainGene', mcPandaGenes), mcChoice(settings, 'hiddenGene', mcPandaGenes));
      final List<String> poses = flags(<String>['sitting', 'rolling', 'sneezing', 'eating']);
      return McMobBody(
        layers: <McMobLayer>[McMobLayer('panda_baby#main', 'entity/panda/${gene == 'normal' ? '' : '${gene}_'}panda_baby', poses: poses)],
        frame: mcPandaFrame(poses, 0.3),
      );
    case 'minecraft:pig':
      return simple('pig_baby#main', 'entity/pig/pig_${climate}_baby');
    case 'minecraft:piglin':
      return McMobBody(layers: <McMobLayer>[McMobLayer('piglin_baby#main', 'entity/piglin/piglin_baby', poses: flags(<String>['dancing']))], armor: 'piglin_baby');
    case 'minecraft:zombified_piglin':
      return const McMobBody(layers: <McMobLayer>[McMobLayer('zombified_piglin_baby#main', 'entity/piglin/zombified_piglin_baby')], armor: 'zombified_piglin_baby');
    case 'minecraft:polar_bear':
      return simple('polar_bear_baby#main', 'entity/bear/polarbear_baby', poses: flags(<String>['standing']));
    case 'minecraft:rabbit':
      return simple('rabbit_baby#main', '${mcRabbitTexture(mcChoice(settings, 'type', mcRabbitTypes))}_baby');
    case 'minecraft:sheep':
      return McMobBody(
        layers: <McMobLayer>[
          const McMobLayer('sheep_baby#main', 'entity/sheep/sheep_baby'),
          if (!mcFlag(settings, 'sheared')) McMobLayer('sheep_baby#main', 'entity/sheep/sheep_wool_baby', tint: mcWoolTint(mcChoice(settings, 'color', mcDyes))),
        ],
      );
    case 'minecraft:sniffer':
      return simple('sniffer_baby#main', 'entity/sniffer/snifflet', poses: <String>[mcSnifferState(settings)]);
    case 'minecraft:squid':
    case 'minecraft:glow_squid':
      return McMobBody(layers: <McMobLayer>[McMobLayer('squid_baby#main', 'entity/squid/${type.substring(10)}_baby')], frame: _squid);
    case 'minecraft:strider':
      return simple('strider_baby#main', 'entity/strider/strider_baby');
    case 'minecraft:turtle':
      return simple('turtle_baby#main', 'entity/turtle/turtle_baby');
    case 'minecraft:villager':
      return McMobBody(layers: _villager('villager', settings));
    case 'minecraft:zombie_villager':
      return McMobBody(layers: _villager('zombie_villager', settings), armor: 'zombie_villager_baby');
    case 'minecraft:wolf':
      final List<String> poses = flags(<String>['sitting', 'interested', 'angry']);
      return McMobBody(
        layers: <McMobLayer>[
          McMobLayer('wolf_baby#main', '${mcWolfTexture(mcChoice(settings, 'variant', mcWolfVariants), tame: band != null, angry: mcFlag(settings, 'angry'))}_baby', poses: poses),
          if (band != null) McMobLayer('wolf_baby#main', 'entity/wolf/wolf_collar_baby', poses: poses, tint: band),
        ],
      );
  }
  return null;
}

/// `VillagerProfessionLayer`: the young show where they live and no trade.
List<McMobLayer> _villager(String name, Map<String, Object?> settings) => <McMobLayer>[
      McMobLayer('${name}_baby#main', 'entity/$name/${name}_baby'),
      McMobLayer(mcTypeHat(settings) ? '${name}_baby#main' : '${name}_baby_no_hat#main', 'entity/$name/baby/${mcChoice(settings, 'type', mcVillagerTypes)}'),
    ];

final Matrix4 _squid = mcSquidFrame(0.25, -0.6);
