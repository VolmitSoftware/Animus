import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/logic/npc/npc_appearance.dart' show traitsFor;
import 'package:animus_editor/mc/rigs/mc_baby_bodies.dart';
import 'package:animus_editor/mc/rigs/mc_body_sizes.g.dart';
import 'package:animus_editor/mc/rigs/mc_mob_bodies.dart';
import 'package:animus_editor/mc/rigs/mc_mob_body.dart';
import 'package:animus_editor/mc/rigs/mc_mob_textures.dart';
import 'package:animus_editor/mc/rigs/mc_mob_worn.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:animus_editor/mc/rigs/mc_vanilla_layers.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/figure_models.dart';
import 'support/pictures.dart';

/// Settings a body needs before it shows anything.
const Map<String, Map<String, Object?>> _needs = <String, Map<String, Object?>>{
  'minecraft:block_display': <String, Object?>{'blockDisplay': <String, Object?>{'block': 'minecraft:oak_stairs[facing=east]'}},
  'minecraft:item_display': <String, Object?>{'itemDisplay': <String, Object?>{'item': <String, Object?>{'id': 'minecraft:diamond_sword'}}},
  'minecraft:text_display': <String, Object?>{'textDisplay': <String, Object?>{'text': '&aHello'}},
  'minecraft:item': <String, Object?>{'droppedItem': <String, Object?>{'item': <String, Object?>{'id': 'minecraft:apple'}}},
};

NpcPicture picture(String type, [Map<String, Object?> extra = const <String, Object?>{}]) => still(
      body(type, <String, Object?>{
        'nameplate': <String, Object?>{'visible': false},
        ...?_needs[type],
        ...extra,
      }),
      models: testModels(),
    );

/// The layers of [type] with its own [settings].
List<McMobLayer> layersOf(String type, [Map<String, Object?> settings = const <String, Object?>{}]) => mcMobBody('minecraft:$type', settings)!.layers;

void main() {
  group('every body a definition can name', () {
    test('should show something without a note about a missing model', () {
      expect(mcPresentedBodyTypes, isNotEmpty);
      for (final String type in mcPresentedBodyTypes) {
        final NpcPicture drawn = picture(type);
        expect(drawn.presentable, isTrue, reason: type);
        expect(drawn.things.isNotEmpty || drawn.undrawn.isNotEmpty || drawn.waits, isTrue, reason: type);
        expect(drawn.notes.where((String note) => note.contains('no model')), isEmpty, reason: type);
      }
    });

    test('should use textures that the pack carries', () {
      for (final String type in mcPresentedBodyTypes) {
        for (final Figure figure in picture(type).things.whereType<Figure>()) {
          for (final FigurePart part in figure.parts) {
            expect(part.mesh.isEmpty, isFalse, reason: '$type ${part.name}');
            if (part.texture.startsWith('entity/') || part.texture.startsWith('painting/')) expect(mcEntityTextureIds, contains(part.texture), reason: '$type ${part.name}');
          }
        }
      }
    });

    test('should stand on the ground and reach about the height of the hit box', () {
      const Set<String> floating = <String>{
        'minecraft:bat', 'minecraft:bee', 'minecraft:allay', 'minecraft:vex', 'minecraft:ghast', 'minecraft:happy_ghast', 'minecraft:phantom', //
        'minecraft:squid', 'minecraft:glow_squid', 'minecraft:blaze', 'minecraft:breeze', 'minecraft:pufferfish', 'minecraft:guardian', //
        'minecraft:elder_guardian', 'minecraft:end_crystal', 'minecraft:ender_dragon', 'minecraft:wither', 'minecraft:tadpole', //
        'minecraft:cod', 'minecraft:salmon', 'minecraft:tropical_fish', 'minecraft:dolphin', 'minecraft:nautilus', 'minecraft:zombie_nautilus',
      };
      for (final String type in mcMobBodyTypes) {
        if (floating.contains(type)) continue;
        final NpcPicture drawn = picture(type);
        final Bounds3 box = boxOf(drawn, bare(drawn));
        expect(box.min.y, closeTo(0, 0.13), reason: type);
        expect(box.max.y, greaterThan(0.2), reason: type);
        expect(box.max.y, lessThan(drawn.height * 1.6 + 0.2), reason: type);
      }
    });

    test('should have every layer and second pose generated', () {
      final Map<String, Map<String, Object?>> settings = <String, Map<String, Object?>>{
        'minecraft:cat': <String, Object?>{'sitting': true, 'lying': true, 'collar': 'red'},
        'minecraft:wolf': <String, Object?>{'sitting': true, 'interested': true, 'angry': true, 'collar': 'blue'},
        'minecraft:fox': <String, Object?>{'sitting': true, 'crouching': true, 'interested': true, 'pouncing': true, 'sleeping': true, 'faceplanted': true},
        'minecraft:panda': <String, Object?>{'sitting': true, 'rolling': true, 'sneezing': true, 'eating': true},
        'minecraft:parrot': <String, Object?>{'sitting': true},
        'minecraft:axolotl': <String, Object?>{'playingDead': true},
        'minecraft:goat': <String, Object?>{'leftHorn': 'hidden', 'rightHorn': 'hidden'},
        'minecraft:polar_bear': <String, Object?>{'standing': true},
        'minecraft:bee': <String, Object?>{'stung': true},
        'minecraft:vex': <String, Object?>{'charging': true},
        'minecraft:evoker': <String, Object?>{'spell': 'fangs'},
        'minecraft:bat': <String, Object?>{'resting': true},
        'minecraft:enderman': <String, Object?>{'angry': true},
        'minecraft:piglin': <String, Object?>{'dancing': true},
        'minecraft:allay': <String, Object?>{'dancing': true},
        'minecraft:camel': <String, Object?>{'sitting': true, 'dashing': true},
        'minecraft:donkey': <String, Object?>{'chest': true},
        'minecraft:mule': <String, Object?>{'chest': true},
        'minecraft:llama': <String, Object?>{'chest': true},
        'minecraft:armadillo': <String, Object?>{'state': 'rolling'},
        'minecraft:sniffer': <String, Object?>{'state': 'digging'},
      };
      for (final String type in mcMobBodyTypes) {
        final Map<String, Object?> asked = settings[type] ?? const <String, Object?>{};
        for (final McMobLayer layer in <McMobLayer>[...mcMobBody(type, asked)!.layers, ...?mcBabyBody(type, asked)?.layers]) {
          expect(mcVanilla.names, contains(layer.layer), reason: type);
          for (final String pose in layer.poses) {
            // The mood of a wolf is in its picture, and a young panda rolls whole.
            if (pose == 'angry' && layer.layer.startsWith('wolf') || pose == 'rolling' && layer.layer.startsWith('panda_baby') || pose == 'idling' || pose == 'idle') continue;
            expect(mcVanilla.pose('${layer.layer}@$pose'), isNotNull, reason: type);
          }
        }
      }
      for (final (String, String) saddle in mcMobSaddles.values) {
        expect(mcVanilla.names, contains(saddle.$1));
      }
    });
  });

  group('body settings', () {
    test('should colour the wool of a sheep, and shear it', () {
      final List<McMobLayer> red = layersOf('sheep', <String, Object?>{'color': 'red'});
      expect(red[2].texture, 'entity/sheep/sheep_wool');
      expect(red[2].tint, mcWoolTint('red'));
      expect(red[1].texture, 'entity/sheep/sheep_wool_undercoat');
      expect(layersOf('sheep', <String, Object?>{'sheared': true}).map((McMobLayer layer) => layer.texture), isNot(contains('entity/sheep/sheep_wool')));
      expect(mcWoolTint('white'), 0xFFE6E6E6);
    });

    test('should size slimes and phantoms', () {
      double top(int size) {
        final NpcPicture slime = picture('minecraft:slime', <String, Object?>{'slime': <String, Object?>{'size': size}});
        return boxOf(slime, bare(slime)).max.y;
      }

      expect(top(4), closeTo(top(1) * 4, 0.05));
      expect(mcMobBody('minecraft:phantom', <String, Object?>{'size': 10})!.scale, 2.5);
    });

    test('should give a tropical fish its shape, pattern and two colours', () {
      final List<McMobLayer> fish = layersOf('tropical_fish', <String, Object?>{'pattern': 'glitter', 'baseColor': 'blue', 'patternColor': 'yellow'});
      expect(fish.first.layer, 'tropical_fish_large#main');
      expect(fish.first.tint, mcDyeTint('blue'));
      expect(fish.last.texture, 'entity/fish/tropical_b_pattern_3');
      expect(fish.last.tint, mcDyeTint('yellow'));
    });

    test('should dress a villager by biome, job and level; a full hat hides the hat of the biome', () {
      final List<McMobLayer> farmer = layersOf('villager', <String, Object?>{'type': 'desert', 'profession': 'farmer', 'level': 'master'});
      expect(farmer.map((McMobLayer layer) => layer.texture).skip(1), <String>['entity/villager/type/desert', 'entity/villager/profession/farmer', 'entity/villager/profession_level/diamond']);
      expect(farmer[1].layer, startsWith('villager_no_hat'));
      expect(layersOf('villager').map((McMobLayer layer) => layer.texture).skip(1), <String>['entity/villager/type/plains']);
    });

    test('should pose a sitting cat, and load the chests of a donkey', () {
      Set<String> names(NpcPicture picture) => <String>{for (final FigurePart part in bare(picture)) part.name};
      final NpcPicture standing = picture('minecraft:cat'), sitting = picture('minecraft:cat', <String, Object?>{'cat': <String, Object?>{'sitting': true}});
      expect(boxOf(sitting, bare(sitting)).max.y, isNot(closeTo(boxOf(standing, bare(standing)).max.y, 0.01)));
      expect(names(picture('minecraft:donkey')), isNot(contains('left_chest')));
      expect(names(picture('minecraft:donkey', <String, Object?>{'donkey': <String, Object?>{'chest': true}})), contains('left_chest'));
    });

    test('should pick the texture of colours, coats and genes', () {
      const List<(String, Map<String, Object?>, String)> cases = <(String, Map<String, Object?>, String)>[
        ('shulker', <String, Object?>{'color': 'lime'}, 'entity/shulker/shulker_lime'),
        ('wolf', <String, Object?>{'variant': 'ashen', 'collar': 'red'}, 'entity/wolf/wolf_ashen_tame'),
        ('rabbit', <String, Object?>{'type': 'evil'}, 'entity/rabbit/rabbit_caerbannog'),
        ('parrot', <String, Object?>{'variant': 'gray'}, 'entity/parrot/parrot_grey'),
        ('panda', <String, Object?>{'mainGene': 'brown', 'hiddenGene': 'brown'}, 'entity/panda/panda_brown'),
        ('panda', <String, Object?>{'mainGene': 'brown'}, 'entity/panda/panda'),
      ];
      for (final (String type, Map<String, Object?> settings, String texture) in cases) {
        expect(layersOf(type, settings).first.texture, texture);
      }
      expect(layersOf('cow', <String, Object?>{'variant': 'cold'}).first.layer, 'cold_cow#main');
      expect(layersOf('creeper', <String, Object?>{'powered': true}).last.texture, 'entity/creeper/creeper_armor');
    });

    test('should put a pumpkin on a snow golem and mushrooms on a mooshroom', () {
      List<String> blocks(String type, [Map<String, Object?> settings = const <String, Object?>{}]) => <String>[for (final McMobBlock block in mcMobBody('minecraft:$type', settings)!.blocks) block.blockKey];
      expect(blocks('snow_golem'), <String>['carved_pumpkin']);
      expect(blocks('snow_golem', <String, Object?>{'pumpkin': 'hidden'}), isEmpty);
      expect(blocks('mooshroom', <String, Object?>{'variant': 'brown'}).toSet(), <String>{'brown_mushroom'});
      final NpcPicture golem = picture('minecraft:snow_golem');
      final Bounds3 pumpkin = boxOf(golem, figureOf(golem).parts.where((FigurePart part) => part.name.startsWith('body:block:0')));
      expect(pumpkin.max.y, closeTo((20 + 5.5) / 16 + 0.3125, 1e-6));
    });

    test('should let humanoid mobs hold items and wear armour on their own layers', () {
      final NpcPicture zombie = picture('minecraft:zombie', <String, Object?>{
        'equipment': <String, Object?>{
          'main_hand': <String, Object?>{'id': 'minecraft:iron_sword'},
          'head': <String, Object?>{'id': 'minecraft:golden_helmet'},
        },
      });
      expect(figureOf(zombie).parts.map((FigurePart part) => part.name), contains('equipment:main_hand'));
      expect(under(zombie, 'equipment:head').values.map((FigurePart part) => part.texture).toSet(), <String>{'entity/equipment/humanoid/gold'});
      expect(zombie.notes, isEmpty);
      final NpcPicture pig = picture('minecraft:pig', <String, Object?>{'equipment': <String, Object?>{'saddle': <String, Object?>{'id': 'minecraft:saddle'}}});
      expect(under(pig, 'equipment:saddle').values.map((FigurePart part) => part.texture).toSet(), <String>{'entity/equipment/pig_saddle/saddle'});
    });
  });

  group('objects', () {
    test('should hang a painting as big as its art on the side it faces', () {
      final NpcPicture painting = picture('minecraft:painting', <String, Object?>{'painting': <String, Object?>{'variant': 'minecraft:pointer', 'facing': 'east'}});
      expect(figureOf(painting).parts.map((FigurePart part) => part.texture), contains('painting/pointer'));
      final Vector3 size = boxOf(painting, figureOf(painting).parts).size;
      expect(size.x, closeTo(1 / 16, 1e-6));
      expect(size.y, closeTo(4, 1e-6));
      expect(size.z, closeTo(4, 1e-6));
      expect(picture('minecraft:painting', <String, Object?>{'painting': <String, Object?>{'variant': 'mod:art'}}).notes.single, contains('Art (mod)'));
    });

    test('should turn the item of a frame by eighths', () {
      Matrix4 item(int rotation) => figureOf(picture('minecraft:item_frame', <String, Object?>{
            'itemFrame': <String, Object?>{'item': <String, Object?>{'id': 'minecraft:iron_sword'}, 'rotation': rotation},
          })).parts.singleWhere((FigurePart part) => part.name == 'item').matrix;
      Vector3 up(int rotation) => (item(rotation).apply(const Vector3(0, 1, 0)) - item(rotation).translation).normalized;
      expect(up(0).dot(up(2)), closeTo(0, 1e-9));
    });

    test('should show a falling block as sand until it has another', () {
      final NpcPicture sand = picture('minecraft:falling_block'), pumpkin = picture('minecraft:falling_block', <String, Object?>{'fallingBlock': <String, Object?>{'block': 'minecraft:carved_pumpkin'}});
      expect(sand.undrawn, isEmpty);
      expect(figureOf(sand).parts.single.mesh, isNot(same(figureOf(pumpkin).parts.single.mesh)));
      expect(boxOf(sand, figureOf(sand).parts).size.y, closeTo(1, 1e-6));
    });
  });

  group('what mobs have on', () {
    NpcPicture dressed(String type, String slot, Map<String, Object?> item, [Map<String, Object?> extra = const <String, Object?>{}]) =>
        picture('minecraft:$type', <String, Object?>{'equipment': <String, Object?>{slot: item}, ...extra});
    Set<String> textures(NpcPicture picture, String name) => under(picture, name).values.map((FigurePart part) => part.texture).toSet();
    const String red = '[dyed_color=11546150]';

    test('should dye the armour of a wolf over the plain one', () {
      final NpcPicture plain = dressed('wolf', 'body', <String, Object?>{'id': 'minecraft:wolf_armor'}), dyed = dressed('wolf', 'body', <String, Object?>{'id': 'minecraft:wolf_armor', 'components': red});
      expect(textures(plain, 'equipment:body'), <String>{'entity/equipment/wolf_body/armadillo_scute'});
      expect(under(plain, 'equipment:body:overlay'), isEmpty);
      expect(under(dyed, 'equipment:body')['body']!.texture, 'entity/equipment/wolf_body/armadillo_scute');
      expect(under(dyed, 'equipment:body:overlay')['body']!.tint, 0xFFB02E26);
    });

    test('should dress a horse in leather of its colour, and the undead ones too', () {
      final NpcPicture horse = dressed('horse', 'body', <String, Object?>{'id': 'minecraft:leather_horse_armor', 'components': red});
      expect(under(horse, 'equipment:body')['body']!.tint, 0xFFB02E26);
      expect(under(horse, 'equipment:body:overlay')['body']!.texture, 'entity/equipment/horse_body/leather_overlay');
      expect(textures(dressed('skeleton_horse', 'body', <String, Object?>{'id': 'minecraft:iron_horse_armor'}), 'equipment:body'), <String>{'entity/equipment/horse_body/iron'});
    });

    test("should put a carpet in the place of what a trader's llama has on its back", () {
      Set<String> of(NpcPicture llama) => figureOf(llama).parts.map((FigurePart part) => part.texture).where((String id) => id.contains('llama_body')).toSet();
      expect(of(picture('minecraft:trader_llama')), <String>{'entity/equipment/llama_body/trader_llama'});
      expect(of(dressed('trader_llama', 'body', <String, Object?>{'id': 'minecraft:red_carpet'})), <String>{'entity/equipment/llama_body/red'});
      expect(of(dressed('llama', 'body', <String, Object?>{'id': 'minecraft:red_carpet'})), <String>{'entity/equipment/llama_body/red'});
    });

    test('should load a llama with chests and roll an armadillo up', () {
      Set<String> names(NpcPicture picture) => <String>{for (final FigurePart part in bare(picture)) part.name};
      expect(names(picture('minecraft:llama')), isNot(contains('left_chest')));
      expect(names(picture('minecraft:llama', <String, Object?>{'llama': <String, Object?>{'chest': true}})), containsAll(<String>['left_chest', 'right_chest']));
      expect(names(picture('minecraft:armadillo')), allOf(contains('body'), isNot(contains('cube'))));
      final NpcPicture ball = picture('minecraft:armadillo', <String, Object?>{'armadillo': <String, Object?>{'state': 'scared'}});
      expect(names(ball), allOf(contains('cube'), contains('head_cube'), isNot(contains('body')), isNot(contains('tail'))));
      expect(ball.notes, isEmpty);
    });

    test('should hold an item where the client does: crossed arms, a mouth, hands', () {
      Vector3 held(String type, {bool baby = false}) {
        final NpcPicture drawn = dressed(type, 'main_hand', <String, Object?>{'id': 'minecraft:iron_sword'}, <String, Object?>{'baby': baby});
        return boxOf(drawn, figureOf(drawn).parts.where((FigurePart part) => part.name == 'equipment:main_hand')).center;
      }

      // A villager has it before the chest, a fox in front of its nose.
      expect(held('villager').z, greaterThan(0.2));
      expect(held('villager').y, inInclusiveRange(0.8, 1.3));
      expect(held('fox').y, lessThan(0.6));
      expect(held('fox').z, greaterThan(0.4));
      expect(held('pillager').x, lessThan(-0.1));
      expect(held('zombie', baby: true).y, lessThan(held('zombie').y - 0.4));
      // Nothing of it shows on a body the client holds nothing with.
      for (final String type in <String>['pig', 'iron_golem', 'vindicator', 'evoker']) {
        expect(dressed(type, 'main_hand', <String, Object?>{'id': 'minecraft:iron_sword'}).notes.single, contains('Iron sword'), reason: type);
      }
    });

    test('should spread the wings of whoever wears them on the back', () {
      final NpcPicture zombie = dressed('zombie', 'chest', <String, Object?>{'id': 'minecraft:elytra'});
      expect(under(zombie, 'equipment:chest').keys, <String>['left_wing', 'right_wing']);
      expect(textures(zombie, 'equipment:chest'), <String>{'entity/equipment/wings/elytra'});
      expect(boxOf(zombie, under(zombie, 'equipment:chest').values).center.z, lessThan(-0.1));
    });
  });

  group('babies', () {
    final List<String> babies = <String>[for (final String type in mcPresentedBodyTypes) if (traitsFor(type).contains('baby')) type];
    NpcPicture baby(String type, [Map<String, Object?> extra = const <String, Object?>{}]) => picture(type, <String, Object?>{'baby': true, ...extra});

    test('should offer a baby for every body the server makes one of', () {
      expect(babies.length, 46);
      expect(babies.where((String type) => !mcBabySizes.containsKey(type)), isEmpty);
      expect(babies, isNot(contains('minecraft:creeper')));
      expect(babies, isNot(contains('minecraft:zombified_piglin')));
    });

    test('should draw a body of its own with the hit box of a baby', () {
      const Set<String> grown = <String>{'minecraft:frog', 'minecraft:parrot', 'minecraft:wandering_trader', 'minecraft:camel_husk', 'minecraft:zombie_nautilus'};
      for (final String type in babies) {
        final NpcPicture young = baby(type), old = picture(type);
        expect(young.notes, isEmpty, reason: type);
        expect(young.height, closeTo(mcBabySizes[type]!.height, 1e-9), reason: type);
        expect(young.height, lessThan(old.height), reason: type);
        final String texture = figureOf(young).parts.first.texture;
        expect(mcEntityTextureIds, contains(texture), reason: type);
        if (grown.contains(type)) {
          expect(texture, figureOf(old).parts.first.texture, reason: type);
        } else {
          expect(texture, anyOf(endsWith('_baby'), endsWith('snifflet')), reason: type);
          expect(boxOf(young, bare(young)).size.length, lessThan(boxOf(old, bare(old)).size.length), reason: type);
        }
      }
    });

    test('should wear the armour of a baby, and no saddle', () {
      final NpcPicture zombie = baby('minecraft:zombie', <String, Object?>{
        'equipment': <String, Object?>{
          'head': <String, Object?>{'id': 'minecraft:golden_helmet'},
          'legs': <String, Object?>{'id': 'minecraft:leather_leggings'},
        },
      });
      expect(under(zombie, 'equipment:head').values.map((FigurePart part) => part.texture).toSet(), <String>{'entity/equipment/humanoid_baby/gold'});
      expect(under(zombie, 'equipment:legs:overlay').values.map((FigurePart part) => part.texture).toSet(), <String>{'entity/equipment/humanoid_baby/leather_overlay'});
      expect(baby('minecraft:pig', <String, Object?>{'equipment': <String, Object?>{'saddle': <String, Object?>{'id': 'minecraft:saddle'}}}).notes.single, contains('Saddle'));
    });

    test('should show where a young villager lives and not its job', () {
      final List<McMobLayer> layers = mcBabyBody('minecraft:villager', const <String, Object?>{'type': 'snow', 'profession': 'farmer', 'level': 'master'})!.layers;
      expect(layers.map((McMobLayer layer) => layer.texture), <String>['entity/villager/villager_baby', 'entity/villager/baby/snow']);
      expect(layers.last.layer, 'villager_baby_no_hat#main');
    });
  });

  group('disguise', () {
    test('should draw the vanilla body a disguise names', () {
      final NpcLook look = lookOf(<String, Object?>{'type': 'minecraft:player', 'name': 'Hidden', 'disguise': 'zombie setBaby true', 'sheep': <String, Object?>{'color': 'red'}});
      expect(look.type, 'minecraft:zombie');
      expect(look.disguise, 'zombie setBaby true');
      expect(body('minecraft:cow', <String, Object?>{'disguise': 'MUSHROOM_COW'}).type, 'minecraft:mooshroom');
      final NpcLook sheep = body('minecraft:cow', <String, Object?>{'disguise': 'sheep', 'sheep': <String, Object?>{'color': 'red'}});
      expect(sheep.settings['color'], 'red');
      expect(still(sheep).notes.single, contains('disguise'));
    });

    test('should keep the body under a disguise of its own and say so', () {
      final NpcLook look = body('minecraft:cow', <String, Object?>{'disguise': 'my_custom_thing'});
      expect(look.type, 'minecraft:cow');
      expect(still(look).notes.single, contains('my_custom_thing'));
    });
  });
}
