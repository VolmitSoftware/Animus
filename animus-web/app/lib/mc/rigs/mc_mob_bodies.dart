/// The living bodies drawn from the generated layers
/// (`mc_vanilla_layers.dart`): which layers each type stacks, with which
/// texture, tint and pose for its body settings, as each type's renderer and
/// render layers draw it in the 26.4 client. Texture ids are jar paths under
/// `textures/` without `.png`.
library;

import 'package:block_stage/block_stage.dart';

import 'mc_mob_body.dart';
import 'mc_rig.dart';

/// `EnergySwirlLayer` adds its grey swirl to what is behind it; the
/// preview, which only blends, draws it half see-through.
const double _swirl = 0.5;

const List<String> mcClimates = <String>['temperate', 'warm', 'cold'];
const List<String> mcCatVariants = <String>[
  'tabby', 'black', 'red', 'siamese', 'british_shorthair', 'calico', 'persian', 'ragdoll', 'white', 'jellie', 'all_black', //
];
const List<String> mcWolfVariants = <String>['pale', 'spotted', 'snowy', 'black', 'ashen', 'rusty', 'woods', 'chestnut', 'striped'];
const List<String> mcParrotVariants = <String>['red_blue', 'blue', 'green', 'yellow_blue', 'gray'];
const List<String> mcAxolotlVariants = <String>['lucy', 'wild', 'gold', 'cyan', 'blue'];
const List<String> mcRabbitTypes = <String>['brown', 'white', 'black', 'white_splotched', 'gold', 'salt', 'evil'];
const List<String> mcVillagerTypes = <String>['plains', 'desert', 'jungle', 'savanna', 'snow', 'swamp', 'taiga'];
const List<String> mcVillagerProfessions = <String>[
  'none', 'armorer', 'butcher', 'cartographer', 'cleric', 'farmer', 'fisherman', 'fletcher', 'leatherworker', 'librarian', //
  'mason', 'nitwit', 'shepherd', 'toolsmith', 'weaponsmith',
];
const List<String> mcVillagerLevels = <String>['novice', 'apprentice', 'journeyman', 'expert', 'master'];
const List<String> _levelBadges = <String>['stone', 'iron', 'gold', 'emerald', 'diamond'];
const List<String> mcPandaGenes = <String>['normal', 'lazy', 'worried', 'playful', 'brown', 'weak', 'aggressive'];
const List<String> mcTropicalPatterns = <String>[
  'kob', 'sunstreak', 'snooper', 'dasher', 'brinely', 'spotty', 'flopper', 'stripey', 'glitter', 'blockfish', 'betty', 'clayfish', //
];
/// Coats in the order of the settings; the first is what a body shows without one.
const List<String> mcHorseColors = <String>['white', 'creamy', 'chestnut', 'brown', 'black', 'gray', 'dark_brown'];
const List<String> mcHorseMarkings = <String>['none', 'white', 'white_field', 'white_dots', 'black_dots'];
const List<String> mcLlamaVariants = <String>['creamy', 'white', 'brown', 'gray'];
const List<String> mcFrogVariants = <String>['temperate', 'warm', 'cold'];
const List<String> mcMooshroomVariants = <String>['red', 'brown'];
const List<String> mcCopperWeather = <String>['unaffected', 'exposed', 'weathered', 'oxidized'];

/// Hats drawn by a villager's clothes (`.png.mcmeta` `villager.hat`).
const Set<String> _fullHats = <String>{'desert', 'snow', 'farmer', 'fisherman', 'fletcher', 'librarian', 'shepherd'};

/// `Panda.getVariant`: the main gene shows unless it is recessive and the
/// hidden gene differs.
String mcPandaLook(String main, String hidden) {
  const Set<String> recessive = <String>{'brown', 'weak'};
  if (!recessive.contains(main)) return main;
  return main == hidden ? main : 'normal';
}

String mcPandaTexture(String gene) => gene == 'normal' ? 'entity/panda/panda' : 'entity/panda/panda_$gene';

String mcHorseTexture(Map<String, Object?> settings) => 'entity/horse/horse_${mcChoice(settings, 'color', mcHorseColors).replaceAll('_', '')}';

/// The markings over a horse's coat, or null for none.
String? mcHorseMarkingsTexture(Map<String, Object?> settings) {
  final String markings = mcChoice(settings, 'markings', mcHorseMarkings);
  return markings == 'none' ? null : 'entity/horse/horse_markings_${markings.replaceAll('_', '')}';
}

/// The state an armadillo rests in: one that unrolls stands again after a second.
String mcArmadilloState(Map<String, Object?> settings) => mcChoice(settings, 'state', const <String>['idle', 'rolling', 'scared', 'unrolling']);

String mcRabbitTexture(String type) => switch (type) {
      'evil' => 'entity/rabbit/rabbit_caerbannog',
      _ => 'entity/rabbit/rabbit_$type',
    };

/// The coat of a wolf in the mood it is in.
String mcWolfTexture(String variant, {required bool tame, required bool angry}) {
  final String base = variant == 'pale' ? 'entity/wolf/wolf' : 'entity/wolf/wolf_$variant';
  return angry ? '${base}_angry' : (tame ? '${base}_tame' : base);
}

String _copperSuffix(String weather) => weather == 'unaffected' ? '' : '_$weather';

/// The hat of the land a villager lives in, which most hats of a trade hide.
bool mcTypeHat(Map<String, Object?> settings) {
  final String profession = mcChoice(settings, 'profession', mcVillagerProfessions);
  return !_fullHats.contains(profession) && !(profession == 'butcher' && _fullHats.contains(mcChoice(settings, 'type', mcVillagerTypes)));
}

String mcSnifferState(Map<String, Object?> settings) =>
    mcChoice(settings, 'state', const <String>['idling', 'feeling_happy', 'scenting', 'sniffing', 'searching', 'digging', 'rising']);

/// The horns a goat has lost, as poses of its layer.
List<String> mcGoatHorns(Map<String, Object?> settings) => <String>[
      if (settings['leftHorn'] == 'hidden') 'leftHornless',
      if (settings['rightHorn'] == 'hidden') 'rightHornless',
    ];

/// The villager clothes over [prefix]'s base (`villager` or
/// `zombie_villager`), as `VillagerProfessionLayer` stacks them.
List<McMobLayer> _clothes(String prefix, String layer, String noHatLayer, Map<String, Object?> settings) {
  final String type = mcChoice(settings, 'type', mcVillagerTypes);
  final String profession = mcChoice(settings, 'profession', mcVillagerProfessions);
  final String level = mcChoice(settings, 'level', mcVillagerLevels);
  return <McMobLayer>[
    McMobLayer(mcTypeHat(settings) ? layer : noHatLayer, 'entity/$prefix/type/$type'),
    if (profession != 'none') McMobLayer(layer, 'entity/$prefix/profession/$profession'),
    if (profession != 'none' && profession != 'nitwit') McMobLayer(layer, 'entity/$prefix/profession_level/${_levelBadges[mcVillagerLevels.indexOf(level)]}'),
  ];
}

/// The body of [type] with its own [settings] (`sheep`, `wolf`, ...), or null
/// when the type is not one of these mobs.
McMobBody? mcMobBody(String type, Map<String, Object?> settings) {
  McMobLayer one(String layer, String texture, {List<String> poses = const <String>[], bool bright = false}) => McMobLayer(layer, texture, poses: poses, bright: bright);
  McMobBody simple(String layer, String texture) => McMobBody(layers: <McMobLayer>[one(layer, texture)]);
  List<String> flags(List<String> keys) => <String>[for (final String key in keys) if (mcFlag(settings, key)) key];

  switch (type) {
    case 'minecraft:allay':
      return McMobBody(layers: <McMobLayer>[one('allay#main', 'entity/allay/allay', poses: flags(<String>['dancing']))]);
    case 'minecraft:armadillo':
      return McMobBody(layers: <McMobLayer>[one('armadillo#main', 'entity/armadillo/armadillo', poses: <String>[mcArmadilloState(settings)])]);
    case 'minecraft:axolotl':
      return McMobBody(
        layers: <McMobLayer>[one('axolotl#main', 'entity/axolotl/axolotl_${mcChoice(settings, 'variant', mcAxolotlVariants)}', poses: flags(<String>['playingDead']))],
      );
    case 'minecraft:bat':
      return McMobBody(layers: <McMobLayer>[one('bat#main', 'entity/bat/bat', poses: flags(<String>['resting']))]);
    case 'minecraft:bee':
      final bool angry = mcFlag(settings, 'angry'), nectar = mcFlag(settings, 'nectar');
      return McMobBody(
        layers: <McMobLayer>[
          one('bee#main', 'entity/bee/bee${angry ? '_angry' : ''}${nectar ? '_nectar' : ''}', poses: <String>[if (mcFlag(settings, 'stung')) 'stung']),
        ],
      );
    case 'minecraft:blaze':
      return simple('blaze#main', 'entity/blaze/blaze');
    case 'minecraft:bogged':
      return McMobBody(
        layers: <McMobLayer>[one('bogged#main', 'entity/skeleton/bogged'), one('bogged#outer', 'entity/skeleton/bogged_overlay')],
        armor: 'bogged',
      );
    case 'minecraft:breeze':
      return McMobBody(
        layers: <McMobLayer>[
          one('breeze#main', 'entity/breeze/breeze'),
          one('breeze#wind', 'entity/breeze/breeze_wind'),
          one('breeze#eyes', 'entity/breeze/breeze_eyes', bright: true),
        ],
      );
    case 'minecraft:camel':
    case 'minecraft:camel_husk':
      return McMobBody(
        layers: <McMobLayer>[
          one('camel#main', type == 'minecraft:camel' ? 'entity/camel/camel' : 'entity/camel/camel_husk', poses: flags(<String>['sitting', 'dashing'])),
        ],
      );
    case 'minecraft:cat':
      final String? collar = settings['collar'] is String && mcDyes.contains(settings['collar']) ? settings['collar']! as String : null;
      final List<String> catPoses = flags(<String>['sitting', 'lying']);
      return McMobBody(
        layers: <McMobLayer>[
          one('cat#main', 'entity/cat/cat_${mcChoice(settings, 'variant', mcCatVariants)}', poses: catPoses),
          if (collar != null) McMobLayer('cat#collar', 'entity/cat/cat_collar', poses: catPoses, tint: mcDyeTint(collar)),
        ],
        frame: catPoses.contains('lying') ? mcLyingCat : null,
      );
    case 'minecraft:cave_spider':
      return McMobBody(layers: <McMobLayer>[one('cave_spider#main', 'entity/spider/cave_spider'), one('cave_spider#main', 'entity/spider/spider_eyes', bright: true)]);
    case 'minecraft:chicken':
      final String climate = mcChoice(settings, 'variant', mcClimates);
      return simple(climate == 'cold' ? 'cold_chicken#main' : 'chicken#main', 'entity/chicken/chicken_$climate');
    case 'minecraft:cod':
      return McMobBody(layers: <McMobLayer>[one('cod#main', 'entity/fish/cod')], frame: _landed(0.1, 0.1, -0.1));
    case 'minecraft:copper_golem':
      final String weather = _copperSuffix(mcChoice(settings, 'weather', mcCopperWeather));
      return McMobBody(
        layers: <McMobLayer>[
          one('copper_golem#main', 'entity/copper_golem/copper_golem$weather'),
          one('copper_golem#main', 'entity/copper_golem/copper_golem_eyes$weather', bright: true),
        ],
      );
    case 'minecraft:cow':
      final String climate = mcChoice(settings, 'variant', mcClimates);
      return simple(climate == 'temperate' ? 'cow#main' : '${climate}_cow#main', 'entity/cow/cow_$climate');
    case 'minecraft:creaking':
      return simple('creaking#main', 'entity/creaking/creaking');
    case 'minecraft:creeper':
      return McMobBody(
        layers: <McMobLayer>[
          one('creeper#main', 'entity/creeper/creeper'),
          if (mcFlag(settings, 'powered')) const McMobLayer('creeper#armor', 'entity/creeper/creeper_armor', tint: 0xFF808080, opacity: _swirl),
        ],
      );
    case 'minecraft:dolphin':
      return simple('dolphin#main', 'entity/dolphin/dolphin');
    case 'minecraft:donkey':
    case 'minecraft:mule':
      final String name = type.substring(10);
      return McMobBody(
        layers: <McMobLayer>[one('$name#main', 'entity/horse/$name', poses: <String>[if (mcFlag(settings, 'chest')) 'chest'])],
      );
    case 'minecraft:drowned':
      return McMobBody(
        layers: <McMobLayer>[one('drowned#main', 'entity/zombie/drowned'), one('drowned#outer', 'entity/zombie/drowned_outer_layer')],
        armor: 'drowned',
      );
    case 'minecraft:elder_guardian':
      return simple('elder_guardian#main', 'entity/guardian/guardian_elder');
    case 'minecraft:enderman':
      final List<String> angry = flags(<String>['angry']);
      return McMobBody(
        layers: <McMobLayer>[one('enderman#main', 'entity/enderman/enderman', poses: angry), one('enderman#main', 'entity/enderman/enderman_eyes', poses: angry, bright: true)],
      );
    case 'minecraft:endermite':
      return simple('endermite#main', 'entity/endermite/endermite');
    case 'minecraft:evoker':
      final bool casting = mcChoice(settings, 'spell', const <String>['none', 'summon_vex', 'fangs', 'wololo', 'disappear', 'blindness']) != 'none';
      return McMobBody(layers: <McMobLayer>[one('evoker#main', 'entity/illager/evoker', poses: <String>[if (casting) 'spell'])]);
    case 'minecraft:fox':
      final bool snow = mcChoice(settings, 'type', const <String>['red', 'snow']) == 'snow';
      final bool sleeping = mcFlag(settings, 'sleeping');
      final List<String> foxPoses = flags(<String>['sitting', 'crouching', 'interested', 'pouncing', 'sleeping', 'faceplanted']);
      return McMobBody(
        layers: <McMobLayer>[one('fox#main', 'entity/fox/fox${snow ? '_snow' : ''}${sleeping ? '_sleep' : ''}', poses: foxPoses)],
      );
    case 'minecraft:frog':
      return simple('frog#main', 'entity/frog/frog_${mcChoice(settings, 'variant', mcFrogVariants)}');
    case 'minecraft:frostbite':
      return McMobBody(
        layers: <McMobLayer>[one('frostbite#main', 'entity/zombie/frostbite'), one('frostbite#outer', 'entity/zombie/frostbite_outer_layer')],
        armor: 'frostbite',
      );
    case 'minecraft:ghast':
      return simple('ghast#main', 'entity/ghast/ghast');
    case 'minecraft:giant':
      return McMobBody(layers: <McMobLayer>[one('giant#main', 'entity/zombie/zombie')], armor: 'giant');
    case 'minecraft:glow_squid':
      return McMobBody(layers: <McMobLayer>[one('glow_squid#main', 'entity/squid/glow_squid')], frame: _squid);
    case 'minecraft:goat':
      return McMobBody(
        layers: <McMobLayer>[
          one('goat#main', 'entity/goat/goat', poses: mcGoatHorns(settings)),
        ],
      );
    case 'minecraft:guardian':
      return simple('guardian#main', 'entity/guardian/guardian');
    case 'minecraft:happy_ghast':
      return simple('happy_ghast#main', 'entity/ghast/happy_ghast');
    case 'minecraft:hoglin':
      return simple('hoglin#main', 'entity/hoglin/hoglin');
    case 'minecraft:horse':
      return McMobBody(layers: <McMobLayer>[one('horse#main', mcHorseTexture(settings)), if (mcHorseMarkingsTexture(settings) case final String markings) one('horse#main', markings)]);
    case 'minecraft:husk':
      return McMobBody(layers: <McMobLayer>[one('husk#main', 'entity/zombie/husk')], armor: 'husk');
    case 'minecraft:illusioner':
      return simple('illusioner#main', 'entity/illager/illusioner');
    case 'minecraft:iron_golem':
      return simple('iron_golem#main', 'entity/iron_golem/iron_golem');
    case 'minecraft:llama':
      return McMobBody(
        layers: <McMobLayer>[one('llama#main', 'entity/llama/llama_${mcChoice(settings, 'variant', mcLlamaVariants)}', poses: <String>[if (mcFlag(settings, 'chest')) 'chest'])],
      );
    case 'minecraft:magma_cube':
      final int size = mcNumber(settings, 'size', 1, 1, 127);
      return McMobBody(layers: <McMobLayer>[one('magma_cube#main', 'entity/slime/magmacube')], growth: size.toDouble(), scale: size.toDouble());
    case 'minecraft:mooshroom':
      final String variant = mcChoice(settings, 'variant', mcMooshroomVariants);
      final String mushroom = '${variant}_mushroom';
      // `MushroomCowMushroomLayer`: two on the back, one on the head.
      final Matrix4 block = Matrix4.rotationY(-48) * Matrix4.scale(-1, -1, 1) * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5));
      return McMobBody(
        layers: <McMobLayer>[one('mooshroom#main', 'entity/cow/mooshroom_$variant')],
        blocks: <McMobBlock>[
          McMobBlock(mushroom, Matrix4.translation(const Vector3(0.2, -0.35, 0.5)) * block),
          McMobBlock(mushroom, Matrix4.translation(const Vector3(0.2, -0.35, 0.5)) * Matrix4.rotationY(42) * Matrix4.translation(const Vector3(0.1, 0, -0.6)) * block),
          McMobBlock(
            mushroom,
            Matrix4.translation(const Vector3(0, -0.7, -0.2)) * Matrix4.rotationY(-78) * Matrix4.scale(-1, -1, 1) * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5)),
            part: 'head',
          ),
        ],
      );
    case 'minecraft:nautilus':
      return simple('nautilus#main', 'entity/nautilus/nautilus');
    case 'minecraft:zombie_nautilus':
      return simple('zombie_nautilus#main', 'entity/nautilus/zombie_nautilus');
    case 'minecraft:ocelot':
      return simple('ocelot#main', 'entity/cat/ocelot');
    case 'minecraft:panda':
      final String gene = mcPandaLook(mcChoice(settings, 'mainGene', mcPandaGenes), mcChoice(settings, 'hiddenGene', mcPandaGenes));
      final List<String> pandaPoses = flags(<String>['sitting', 'rolling', 'sneezing', 'eating']);
      return McMobBody(
        layers: <McMobLayer>[one('panda#main', mcPandaTexture(gene), poses: pandaPoses)],
        frame: mcPandaFrame(pandaPoses, 0.8),
      );
    case 'minecraft:parched':
      return McMobBody(layers: <McMobLayer>[one('parched#main', 'entity/skeleton/parched')], armor: 'parched');
    case 'minecraft:parrot':
      final String variant = mcChoice(settings, 'variant', mcParrotVariants);
      return McMobBody(
        layers: <McMobLayer>[one('parrot#main', 'entity/parrot/parrot_${variant == 'gray' ? 'grey' : variant}', poses: flags(<String>['sitting']))],
      );
    case 'minecraft:phantom':
      final int size = mcNumber(settings, 'size', 0, 0, 64);
      final double scale = 1 + 0.15 * size;
      return McMobBody(
        layers: <McMobLayer>[one('phantom#main', 'entity/phantom/phantom'), one('phantom#main', 'entity/phantom/phantom_eyes', bright: true)],
        growth: scale,
        scale: scale,
        offsetPx: const Vector3(0, 21, 3),
      );
    case 'minecraft:pig':
      final String climate = mcChoice(settings, 'variant', mcClimates);
      return simple(climate == 'cold' ? 'cold_pig#main' : 'pig#main', 'entity/pig/pig_$climate');
    case 'minecraft:piglin':
      return McMobBody(
        layers: <McMobLayer>[one('piglin#main', 'entity/piglin/piglin', poses: flags(<String>['dancing']))],
        armor: 'piglin',
      );
    case 'minecraft:piglin_brute':
      return McMobBody(layers: <McMobLayer>[one('piglin_brute#main', 'entity/piglin/piglin_brute')], armor: 'piglin_brute');
    case 'minecraft:pillager':
      return simple('pillager#main', 'entity/illager/pillager');
    case 'minecraft:polar_bear':
      return McMobBody(layers: <McMobLayer>[one('polar_bear#main', 'entity/bear/polarbear', poses: flags(<String>['standing']))]);
    case 'minecraft:pufferfish':
      final String puff = mcChoice(settings, 'puff', const <String>['deflated', 'half', 'full']);
      final String layer = switch (puff) {
        'full' => 'pufferfish_big#main',
        'half' => 'pufferfish_medium#main',
        _ => 'pufferfish_small#main',
      };
      // `PufferfishRenderer.setupRotations` bobs it 0.08 up at tick 0.
      return McMobBody(layers: <McMobLayer>[one(layer, 'entity/fish/pufferfish')], frame: Matrix4.translation(const Vector3(0, 0.08, 0)));
    case 'minecraft:rabbit':
      return simple('rabbit#main', mcRabbitTexture(mcChoice(settings, 'type', mcRabbitTypes)));
    case 'minecraft:ravager':
      return simple('ravager#main', 'entity/illager/ravager');
    case 'minecraft:salmon':
      return McMobBody(layers: <McMobLayer>[one('salmon#main', 'entity/fish/salmon')], frame: _landed(0.2, 0.1, 0));
    case 'minecraft:sheep':
      final String color = mcChoice(settings, 'color', mcDyes);
      final bool sheared = mcFlag(settings, 'sheared');
      return McMobBody(
        layers: <McMobLayer>[
          one('sheep#main', 'entity/sheep/sheep'),
          if (color != 'white') McMobLayer('sheep#wool_undercoat', 'entity/sheep/sheep_wool_undercoat', tint: mcWoolTint(color)),
          if (!sheared) McMobLayer('sheep#wool', 'entity/sheep/sheep_wool', tint: mcWoolTint(color)),
        ],
      );
    case 'minecraft:shulker':
      final String? color = settings['color'] is String && mcDyes.contains(settings['color']) ? settings['color']! as String : null;
      return McMobBody(
        layers: <McMobLayer>[one('shulker#main', color == null ? 'entity/shulker/shulker' : 'entity/shulker/shulker_$color')],
        // `ShulkerRenderer.setupRotations` turns it a further half turn.
        frame: Matrix4.rotationY(180),
      );
    case 'minecraft:silverfish':
      return simple('silverfish#main', 'entity/silverfish/silverfish');
    case 'minecraft:skeleton':
      return McMobBody(layers: <McMobLayer>[one('skeleton#main', 'entity/skeleton/skeleton')], armor: 'skeleton');
    case 'minecraft:skeleton_horse':
      return simple('skeleton_horse#main', 'entity/horse/horse_skeleton');
    case 'minecraft:slime':
      final int size = mcNumber(settings, 'size', 1, 1, 127);
      return McMobBody(
        layers: <McMobLayer>[one('slime#main', 'entity/slime/slime'), one('slime#outer', 'entity/slime/slime')],
        growth: size.toDouble(),
        scale: size * 0.999,
      );
    case 'minecraft:sniffer':
      return McMobBody(layers: <McMobLayer>[one('sniffer#main', 'entity/sniffer/sniffer', poses: <String>[mcSnifferState(settings)])]);
    case 'minecraft:snow_golem':
      return McMobBody(
        layers: <McMobLayer>[one('snow_golem#main', 'entity/snow_golem/snow_golem')],
        blocks: <McMobBlock>[
          // `SnowGolemHeadLayer`.
          if (settings['pumpkin'] != 'hidden')
            McMobBlock(
              'carved_pumpkin',
              Matrix4.translation(const Vector3(0, -0.34375, 0))
                  * Matrix4.rotationY(180)
                  * Matrix4.scale(0.625, -0.625, -0.625)
                  * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5)),
              part: 'head',
            ),
        ],
      );
    case 'minecraft:spider':
      return McMobBody(layers: <McMobLayer>[one('spider#main', 'entity/spider/spider'), one('spider#main', 'entity/spider/spider_eyes', bright: true)]);
    case 'minecraft:squid':
      return McMobBody(layers: <McMobLayer>[one('squid#main', 'entity/squid/squid')], frame: _squid);
    case 'minecraft:stray':
      return McMobBody(
        layers: <McMobLayer>[one('stray#main', 'entity/skeleton/stray'), one('stray#outer', 'entity/skeleton/stray_overlay')],
        armor: 'stray',
      );
    case 'minecraft:strider':
      return simple('strider#main', 'entity/strider/strider');
    case 'minecraft:sulfur_cube':
      return McMobBody(
        layers: <McMobLayer>[one('sulfur_cube#inner', 'entity/sulfur_cube/sulfur_cube_inner'), one('sulfur_cube#main', 'entity/sulfur_cube/sulfur_cube_outer')],
        // `SulfurCubeRenderer.scale` at the synced size of 1: half the
        // model, lowered 0.98 less a pixel.
        scale: 0.999 * 0.5,
        offsetPx: const Vector3(0, (0.98 - 1 / 16) * 16, 0),
      );
    case 'minecraft:tadpole':
      return simple('tadpole#main', 'entity/tadpole/tadpole');
    case 'minecraft:trader_llama':
      return McMobBody(
        layers: <McMobLayer>[one('trader_llama#main', 'entity/llama/llama_creamy'), one('llama#decor', 'entity/equipment/llama_body/trader_llama')],
      );
    case 'minecraft:tropical_fish':
      final String pattern = mcChoice(settings, 'pattern', mcTropicalPatterns);
      final int index = mcTropicalPatterns.indexOf(pattern);
      final String shape = index < 6 ? 'small' : 'large';
      final String letter = index < 6 ? 'a' : 'b';
      return McMobBody(
        layers: <McMobLayer>[
          McMobLayer('tropical_fish_$shape#main', 'entity/fish/tropical_$letter', tint: mcDyeTint(mcChoice(settings, 'baseColor', mcDyes))),
          McMobLayer(
            'tropical_fish_$shape#pattern',
            'entity/fish/tropical_${letter}_pattern_${index % 6 + 1}',
            tint: mcDyeTint(mcChoice(settings, 'patternColor', mcDyes)),
          ),
        ],
        frame: _landed(0.2, 0.1, 0),
      );
    case 'minecraft:turtle':
      return simple('turtle#main', 'entity/turtle/turtle');
    case 'minecraft:vex':
      final bool charging = mcFlag(settings, 'charging');
      return McMobBody(
        layers: <McMobLayer>[one('vex#main', charging ? 'entity/illager/vex_charging' : 'entity/illager/vex', poses: <String>[if (charging) 'charging'])],
      );
    case 'minecraft:villager':
      return McMobBody(
        layers: <McMobLayer>[one('villager#main', 'entity/villager/villager'), ..._clothes('villager', 'villager#main', 'villager_no_hat#main', settings)],
      );
    case 'minecraft:vindicator':
      return simple('vindicator#main', 'entity/illager/vindicator');
    case 'minecraft:wandering_trader':
      return simple('wandering_trader#main', 'entity/wandering_trader/wandering_trader');
    case 'minecraft:warden':
      return McMobBody(
        layers: <McMobLayer>[one('warden#main', 'entity/warden/warden'), one('warden#bioluminescent', 'entity/warden/warden_bioluminescent_layer', bright: true)],
      );
    case 'minecraft:witch':
      return simple('witch#main', 'entity/witch/witch');
    case 'minecraft:wither':
      final int ticks = mcNumber(settings, 'invulnerableTicks', 0, 0, 1000);
      // `WitherBossRenderer`: twice the model, less while it charges; the
      // blue skin flashes, shown here as it starts.
      final double scale = 2 - (ticks > 0 ? ticks / 220 * 0.5 : 0);
      return McMobBody(
        layers: <McMobLayer>[
          one('wither#main', ticks > 0 ? 'entity/wither/wither_invulnerable' : 'entity/wither/wither'),
          if (mcFlag(settings, 'armored')) const McMobLayer('wither#armor', 'entity/wither/wither_armor', tint: 0xFF808080, opacity: _swirl),
        ],
        scale: scale,
      );
    case 'minecraft:wither_skeleton':
      return McMobBody(layers: <McMobLayer>[one('wither_skeleton#main', 'entity/skeleton/wither_skeleton')], armor: 'wither_skeleton');
    case 'minecraft:wolf':
      final String? collar = settings['collar'] is String && mcDyes.contains(settings['collar']) ? settings['collar']! as String : null;
      final bool angry = mcFlag(settings, 'angry');
      final List<String> wolfPoses = flags(<String>['sitting', 'interested', 'angry']);
      return McMobBody(
        layers: <McMobLayer>[
          one('wolf#main', mcWolfTexture(mcChoice(settings, 'variant', mcWolfVariants), tame: collar != null, angry: angry), poses: wolfPoses),
          if (collar != null) McMobLayer('wolf#main', 'entity/wolf/wolf_collar', poses: wolfPoses, tint: mcDyeTint(collar)),
        ],
      );
    case 'minecraft:zoglin':
      return simple('zoglin#main', 'entity/hoglin/zoglin');
    case 'minecraft:zombie':
      return McMobBody(layers: <McMobLayer>[one('zombie#main', 'entity/zombie/zombie')], armor: 'zombie');
    case 'minecraft:zombie_horse':
      return simple('zombie_horse#main', 'entity/horse/horse_zombie');
    case 'minecraft:zombie_villager':
      return McMobBody(
        layers: <McMobLayer>[
          one('zombie_villager#main', 'entity/zombie_villager/zombie_villager'),
          ..._clothes('zombie_villager', 'zombie_villager#main', 'zombie_villager_no_hat#main', settings),
        ],
        armor: 'zombie_villager',
      );
    case 'minecraft:zombified_piglin':
      return McMobBody(layers: <McMobLayer>[one('zombified_piglin#main', 'entity/piglin/zombified_piglin')], armor: 'zombified_piglin');
  }
  return null;
}

/// `CodRenderer` and the other fish out of water lie on their side.
Matrix4 _landed(double x, double y, double z) => mcClientFrame(Matrix4.translation(Vector3(x, y, z)) * Matrix4.rotationZ(90));

/// `CatRenderer.setupRotations` once it lies.
final Matrix4 mcLyingCat = mcClientFrame(Matrix4.translation(const Vector3(0.4, 0.15, 0.1)) * Matrix4.rotationZ(90));

/// `PandaRenderer.setupRotations`: sitting tips the body up on its haunches,
/// rolling is drawn a quarter through its roll about a middle [middle] up.
Matrix4? mcPandaFrame(List<String> poses, double middle) {
  final bool rolls = poses.contains('rolling'), sits = poses.contains('sitting') || poses.contains('eating');
  if (!rolls && !sits) return null;
  return mcClientFrame((rolls ? Matrix4.translation(Vector3(0, middle + 0.2, 0)) * Matrix4.rotationX(-90) : Matrix4.identity()) *
      (sits ? Matrix4.translation(const Vector3(0, 0.8, 0)) * Matrix4.rotationX(90) * Matrix4.translation(const Vector3(0, -1, 0)) : Matrix4.identity()));
}

/// `SquidRenderer.setupRotations` out of water, where `Squid.aiStep` tips the
/// body over to -90 degrees about its middle.
Matrix4 mcSquidFrame(double middle, double down) =>
    mcClientFrame(Matrix4.translation(Vector3(0, middle, 0)) * Matrix4.rotationX(-90) * Matrix4.translation(Vector3(0, down, 0)));
final Matrix4 _squid = mcSquidFrame(0.5, -1.2);
