import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/npc/group_model.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_skin.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/figure_models.dart';
import 'support/pictures.dart';

/// The browser check's sample data folder.
Map<String, Object?> sample(String path) => jsonDecode(File('test/fixtures/npc_preview/$path').readAsStringSync()) as Map<String, Object?>;

/// What a stage shows of [picture] from 20 degrees beside its front.
StageFrame frameOf(NpcPicture picture, {double yaw = 160, double pitch = 8}) {
  final Stage stage = Stage()..sky = const StageSky();
  picture.things.forEach(stage.put);
  final OrbitRig rig = OrbitRig(target: const Vector3(0, 1, 0), yaw: yaw, pitch: pitch, distance: 6, fieldOfView: 40);
  return StageFrame.of(stage, eye: rig.eye, time: 0, width: 600, height: 600);
}

void main() {
  group('definition', () {
    test('reads equipment, text, pose and skin the way the server does', () {
      final NpcLook look = NpcLook.fromDefinition(sample('npcs/players/hero.json'));
      expect(look.isPlayer, isTrue);
      expect(look.equipment.keys, NpcSlot.values);
      expect(look.equipment[NpcSlot.mainHand]!.glint, isTrue);
      expect(look.equipment[NpcSlot.chest]!.glint, isTrue);
      expect(look.equipment[NpcSlot.legs]!.dyedColor, 3361970);
      expect(look.skin, hasLength(64));
      expect(look.yawDeg, 30);
      expect(look.nativeName, isTrue);
      expect(look.textLines, <String>['§6§lQuest Giver', '§7Right click to talk']);
    });

    test('refused values fall back: bad items, poses on other bodies, long lines', () {
      final NpcLook look = NpcLook.fromDefinition(<String, Object?>{
        'type': 'minecraft:horse',
        'name': 'Horse',
        'pose': 'crawling',
        'equipment': <String, Object?>{
          'main_hand': <String, Object?>{'id': 'not an id'},
          'tail': <String, Object?>{'id': 'minecraft:stick'},
          'saddle': <String, Object?>{'id': 'minecraft:saddle', 'components': 'no brackets'},
        },
        'hologram': <String, Object?>{'lines': <Object?>['ok', 'x' * 257, 'bad\u0007', 7]},
      });
      expect(look.pose, NpcPose.standing);
      expect(look.equipment.keys, <NpcSlot>[NpcSlot.saddle]);
      expect(look.equipment[NpcSlot.saddle]!.components, isNull);
      expect(look.hologram, <String>['ok']);
    });

    test('living bodies keep sitting, objects stand, players take the GSit poses', () {
      NpcPose pose(String type, String pose) => NpcLook.fromDefinition(<String, Object?>{'type': type, 'name': 'Body', 'pose': pose}).pose;
      expect(pose('minecraft:horse', 'sitting'), NpcPose.sitting);
      expect(pose('minecraft:ender_dragon', 'sitting'), NpcPose.standing);
      expect(pose('minecraft:item_display', 'sitting'), NpcPose.standing);
      expect(pose('minecraft:player', 'bellyflop'), NpcPose.bellyflop);
      expect(pose('minecraft:mannequin', 'spinning'), NpcPose.standing);
    });

    test('names that are long or formatted ride the text display, not the nameplate', () {
      final NpcLook long = NpcLook.fromDefinition(sample('npcs/players/merchant.json'));
      expect(long.nativeName, isFalse);
      expect(long.textLines, <String>['§6The Very Long Named Merchant']);
      final NpcLook hidden = NpcLook.fromDefinition(<String, Object?>{'type': 'minecraft:player', 'name': 'Quiet', 'nameplate': <String, Object?>{'visible': false}});
      expect(hidden.nativeName, isFalse);
      expect(hidden.textLines, isEmpty);
      final NpcLook horse = NpcLook.fromDefinition(<String, Object?>{'type': 'minecraft:horse', 'name': 'Steed'});
      expect(horse.nativeName, isFalse);
      expect(horse.textLines, <String>['Steed']);
    });

    test('components: item_model, glint override, nested values', () {
      const NpcItem item = NpcItem(
        id: 'minecraft:stick',
        components: '[custom_name="a, b",item_model="minecraft:blaze_rod",enchantments={sharpness:1},enchantment_glint_override=false]',
      );
      expect(item.modelKey, 'blaze_rod');
      expect(item.glint, isFalse);
      expect(item.component('custom_name'), '"a, b"');
      expect(const NpcItem(id: 'minecraft:leather_boots', components: '[dyed_color={rgb:255}]').dyedColor, 255);
      expect(const NpcItem(id: 'minecraft:stick').glint, isFalse);
    });

    test('components that are being typed say nothing', () {
      for (final String typed in const <String>['', '[', ']', '[]']) {
        final NpcItem item = NpcItem(id: 'minecraft:stick', components: typed);
        expect(item.component('dyed_color'), isNull);
        expect(item.modelKey, 'stick');
        expect(item.glint, isFalse);
      }
    });

    test('armor stand flags and angles', () {
      final NpcLook look = NpcLook.fromDefinition(sample('npcs/stands/posed.json'));
      final NpcArmorStand stand = look.armorStand!;
      expect(stand.arms, isTrue);
      expect(stand.angles['right_arm'], <double>[-90, 0, 10]);
      expect(stand.angles['left_leg'], <double>[20, 0, -5]);
      expect(NpcArmorStand.parse(<String, Object?>{'head': <Object?>[1, 2, 999]}).angles, isEmpty);
    });

    test('a skin document yields its arm model and texture address', () {
      final Directory skins = Directory('test/fixtures/npc_preview/skins');
      final File file = skins.listSync().whereType<File>().single;
      final NpcSkinInfo info = NpcSkinInfo.fromDocument(jsonDecode(file.readAsStringSync()))!;
      expect(info.slim, isTrue);
      expect(info.textureUrl, startsWith('http://textures.minecraft.net/texture/'));
      expect(info.signed, isFalse);
      expect(NpcSkinInfo.fromDocument(<String, Object?>{'textureRaw': '!!'}), isNull);
    });
  });

  group('picture', () {
    test('should hang every humanoid slot on the figure and say what it cannot draw', () {
      final NpcPicture hero = still(lookOf(sample('npcs/players/hero.json')), skin: NpcSkinChoice.alex, models: testModels());
      final Figure figure = figureOf(hero);
      expect(figure.key, 'npc');
      expect(bare(hero).map((FigurePart part) => part.texture).toSet(), <String>{mcAlexTexture});
      expect(under(hero, 'equipment:head')['head']!.texture, 'entity/equipment/humanoid/iron');
      expect(under(hero, 'equipment:legs')['right_leg']!.texture, 'entity/equipment/humanoid_leggings/leather');
      expect(under(hero, 'equipment:legs')['right_leg']!.tint, 0xFF000000 | 3361970);
      expect(under(hero, 'equipment:legs:overlay'), isNotEmpty);
      expect(under(hero, 'equipment:feet')['left_leg']!.texture, 'entity/equipment/humanoid/gold');
      expect(under(hero, 'equipment:chest')['body']!.glint, Glint.armour);
      expect(figure.parts.map((FigurePart part) => part.name), containsAll(<String>['equipment:main_hand', 'equipment:off_hand']));
      expect(hero.notes, hasLength(2));
      expect(hero.notes.join(' '), allOf(contains('White carpet'), contains('Saddle'), isNot(contains('minecraft:'))));
    });

    test('should draw the arms of a slim skin three pixels wide', () {
      double arm(NpcSkinChoice skin) => figureOf(still(body('minecraft:player'), skin: skin)).parts.singleWhere((FigurePart part) => part.name == 'right_arm').mesh.bounds.size.x * 16;
      expect(arm(NpcSkinChoice.steve), closeTo(4, 1e-6));
      expect(arm(NpcSkinChoice.alex), closeTo(3, 1e-6));
    });

    test('should hold an item in front of the body on its right', () {
      final NpcPicture smith = still(
        body('minecraft:player', <String, Object?>{'equipment': <String, Object?>{'main_hand': <String, Object?>{'id': 'minecraft:iron_sword'}}}),
        models: testModels(),
      );
      final Vector3 sword = boxOf(smith, figureOf(smith).parts.where((FigurePart part) => part.name == 'equipment:main_hand')).center;
      // Facing +Z at yaw 0, the right of the body is -X.
      expect(sword.x, lessThan(-0.25));
      expect(sword.y, inInclusiveRange(0.6, 1.4));
      expect(sword.z, greaterThan(0));
    });

    test('should leave items out until the pack is there and name one without a model', () {
      final NpcLook look = body('minecraft:player', <String, Object?>{'equipment': <String, Object?>{'main_hand': <String, Object?>{'id': 'mod:gadget'}}});
      expect(still(look).undrawn, isEmpty);
      expect(still(look, models: testModels()).undrawn.single.item, 'mod:gadget');
    });

    test('should put the native name half a block over the hit box and the hologram over it', () {
      final NpcPicture hero = still(lookOf(sample('npcs/players/hero.json')));
      final WorldText name = textOf(hero, 'npc/name'), text = textOf(hero, 'npc/text');
      expect(name.tag, isTrue);
      expect(name.text, 'Hero');
      expect(name.place.y, closeTo(1.8 + 0.5, 1e-9));
      expect(text.text, 'Quest Giver\nRight click to talk');
      expect(text.place.y, closeTo(1.8 + 0.55, 1e-9));
      expect(text.lineWidth, 4096);
      expect(text.plate, 0x40000000);
      expect(text.shadow, isFalse);
      expect(text.range, 64);
      expect(textOf(still(lookOf(sample('npcs/animals/horse.json'))), 'npc/text').place.y, closeTo(1.6 + 0.3, 1e-9));
    });

    test('should seat a player and a mannequin 0.6 below their place, texts with them', () {
      final NpcPicture player = still(body('minecraft:player', <String, Object?>{'pose': 'sitting', 'name': 'Sit'}));
      expect(textOf(player, 'npc/name').place.y, closeTo(-0.6 + 1.8 + 0.5, 1e-9));
      final NpcPicture mannequin = still(body('minecraft:mannequin', <String, Object?>{'pose': 'sitting'}));
      expect(textOf(mannequin, 'npc/text').place.y, closeTo(-0.6 + 1.8 + 0.3, 1e-9));
      expect(boxOf(mannequin, bare(mannequin)).min.y, closeTo(boxOf(player, bare(player)).min.y, 1e-6));
      expect(boxOf(player, bare(player)).max.y, lessThan(1.4));
    });

    test('should seat a zombie 0.7 below its place with its legs ahead', () {
      NpcPicture zombie(String pose, {double scale = 1}) => still(body('minecraft:zombie', <String, Object?>{
            'pose': pose,
            'attributes': <String, Object?>{'minecraft:scale': scale},
          }));
      Bounds3 part(NpcPicture picture, String name) => boxOf(picture, bare(picture).where((FigurePart each) => each.name == name));
      for (final double scale in const <double>[1, 2]) {
        final NpcPicture stands = zombie('standing', scale: scale), sits = zombie('sitting', scale: scale);
        expect(part(stands, 'head').max.y - part(sits, 'head').max.y, closeTo(0.7 * scale, 1e-6));
        expect(textOf(stands, 'npc/text').place.y - textOf(sits, 'npc/text').place.y, closeTo(0.7 * scale, 1e-9));
        expect(part(sits, 'right_leg').max.z, greaterThan(0.6 * scale), reason: 'it faces +z');
      }
    });

    test('should keep the legs of a sitting villager, which has no pose for it', () {
      final NpcPicture sits = still(body('minecraft:villager', const <String, Object?>{'pose': 'sitting'}));
      expect(boxOf(sits, bare(sits).where((FigurePart each) => each.name == 'right_leg')).max.z, lessThan(0.3));
    });

    test('should pale the name of a sneaking player and draw it for 32 blocks', () {
      final WorldText name = textOf(still(body('minecraft:player', <String, Object?>{'pose': 'sneaking', 'name': 'Sly'})), 'npc/name');
      expect(name.sneaks, isTrue);
      expect(name.range, 32);
      expect(name.place.y, closeTo(1.5 + 0.5, 1e-9));
    });

    test('should colour the native name as the team', () {
      final WorldText name = textOf(still(body('minecraft:player', <String, Object?>{'teamColor': 'gold', 'name': 'Ann'})), 'npc/name');
      expect(name.rows.single.single, const TextRun('Ann', colour: 0xFFFFAA00));
    });

    test('should say a line above the name', () {
      final NpcLook look = body('minecraft:villager', const <String, Object?>{'name': 'Baker'});
      final NpcPicture talking = npcPicture(look, motionOf(look).copyWith(speech: 'Fresh bread today!'));
      expect(textOf(talking, 'npc/text').text, 'Fresh bread today!\nBaker');
    });

    test('should give each line its own display where the hologram sets a line height', () {
      final NpcPicture spread = still(body('minecraft:villager', <String, Object?>{'hologram': <String, Object?>{'lineHeight': 0.5, 'lines': <Object?>['Top', 'Low']}}));
      final double foot = textOf(spread, 'npc/text/2').place.y;
      expect(textOf(spread, 'npc/text/1').place.y, closeTo(foot + 0.5, 1e-9));
      expect(textOf(spread, 'npc/text/0').place.y, closeTo(foot + 1, 1e-9));
    });

    test('should dress a horse in its saddle, armour, coat and markings', () {
      final NpcPicture horse = still(lookOf(sample('npcs/animals/horse.json')));
      expect(under(horse, 'equipment:saddle').values.first.texture, 'entity/equipment/horse_saddle/saddle');
      expect(under(horse, 'equipment:saddle').keys, isNot(contains('left_saddle_line')));
      expect(under(horse, 'equipment:body').values.first.texture, 'entity/equipment/horse_body/diamond');
      final NpcPicture coat = still(body('minecraft:horse', <String, Object?>{'horse': <String, Object?>{'color': 'dark_brown', 'markings': 'white_dots'}}));
      expect(bare(coat).first.texture, 'entity/horse/horse_darkbrown');
      expect(under(coat, 'body:1').values.first.texture, 'entity/horse/horse_markings_whitedots');
      expect(under(still(body('minecraft:horse')), 'body:1'), isEmpty);
    });

    test('should take the wool and skin from the settings of the own body only', () {
      String texture(String type, Map<String, Object?> extra) => bare(still(body(type, extra))).first.texture;
      expect(texture('minecraft:llama', <String, Object?>{'llama': <String, Object?>{'variant': 'gray'}}), 'entity/llama/llama_gray');
      expect(texture('minecraft:frog', <String, Object?>{'frog': <String, Object?>{'variant': 'cold'}}), 'entity/frog/frog_cold');
      expect(texture('minecraft:frog', <String, Object?>{'frog': <String, Object?>{'variant': 'purple'}}), 'entity/frog/frog_temperate');
      expect(still(body('minecraft:horse', <String, Object?>{'llama': <String, Object?>{'variant': 'gray'}})).notes, isEmpty);
    });

    test('should name equipment a body does not show', () {
      final NpcPicture armadillo = still(body('minecraft:armadillo', <String, Object?>{'equipment': <String, Object?>{'head': <String, Object?>{'id': 'minecraft:iron_helmet'}}}));
      expect(armadillo.notes.single, 'Iron helmet is not drawn on armadillo bodies.');
      expect(under(armadillo, 'equipment:head'), isEmpty);
    });

    test('should hide only the body of an invisible stand', () {
      final NpcPicture ghost = still(body('minecraft:armor_stand', <String, Object?>{
        'armorStand': <String, Object?>{'invisible': true},
        'equipment': <String, Object?>{'head': <String, Object?>{'id': 'minecraft:diamond_helmet'}},
      }));
      expect(figureOf(ghost).parts.map((FigurePart part) => part.name), everyElement(startsWith('equipment:head')));
      expect(figureOf(ghost).pressable, isTrue);
      final Figure faint = figureOf(npcPicture(NpcLook.fromDefinition(const <String, Object?>{'type': 'minecraft:armor_stand', 'armorStand': <String, Object?>{'invisible': true}}), const BodyMotion(), faint: true));
      expect(faint.parts.map((FigurePart part) => part.tint >>> 24).toSet(), <int>{38});
      expect(faint.shadow, 0);
      expect(figureOf(still(body('minecraft:armor_stand', <String, Object?>{'armorStand': <String, Object?>{'marker': true}}))).pressable, isFalse);
    });

    test('should shrink the armour of a small stand with it', () {
      NpcPicture stand(bool small) => still(body('minecraft:armor_stand', <String, Object?>{
            'armorStand': <String, Object?>{'small': small},
            'equipment': <String, Object?>{'feet': <String, Object?>{'id': 'minecraft:iron_boots'}},
          }));
      double wide(NpcPicture picture) => boxOf(picture, under(picture, 'equipment:feet').values).size.x;
      expect(wide(stand(true)), lessThan(wide(stand(false)) * 0.6));
      expect(textOf(stand(true), 'npc/text').place.y, closeTo(0.9875 + 0.3, 1e-3));
    });

    test('should draw a block on the head and no armour in a wrong slot', () {
      final NpcPicture odd = still(
        body('minecraft:player', <String, Object?>{
          'equipment': <String, Object?>{
            'chest': <String, Object?>{'id': 'minecraft:iron_helmet'},
            'head': <String, Object?>{'id': 'minecraft:carved_pumpkin'},
          },
        }),
        models: testModels(),
      );
      expect(under(odd, 'equipment:chest'), isEmpty);
      expect(odd.notes.single, startsWith('Iron helmet is not drawn'));
      expect(figureOf(odd).parts.map((FigurePart part) => part.name), contains('equipment:head'));
    });

    test('should show every sample on a stage, and nothing of an unknown type', () {
      for (final File file in Directory('test/fixtures/npc_preview/npcs').listSync(recursive: true).whereType<File>()) {
        final NpcPicture picture = still(lookOf(jsonDecode(file.readAsStringSync()) as Map<String, Object?>), models: testModels());
        expect(picture.presentable, isTrue, reason: file.path);
        expect(frameOf(picture).find('npc'), isNotNull, reason: file.path);
      }
      expect(still(body('minecraft:marker')).presentable, isFalse);
      expect(still(body('minecraft:marker')).things, isEmpty);
    });

    test('should keep its meshes while only the pose changes', () {
      final NpcLook look = body('minecraft:player');
      Set<Mesh> meshes(BodyMotion motion) => <Mesh>{for (final FigurePart part in figureOf(npcPicture(look, motion)).parts) part.mesh};
      expect(meshes(motionOf(look)), meshes(motionOf(look).copyWith(pose: NpcPose.sneaking, bodyYaw: 90)));
    });

    test('should stand where the motion says and face its yaw', () {
      final NpcLook look = body('minecraft:player');
      final NpcPicture moved = npcPicture(look, motionOf(look).copyWith(place: const Place(3, 1, -2), bodyYaw: 90, headYaw: 90));
      expect(figureOf(moved).place.translation, const Vector3(3, 1, -2));
      // Yaw 90 looks west: the boots point to -X.
      final Vector3 front = figureOf(moved).parts.singleWhere((FigurePart part) => part.name == 'body').matrix.axisZ;
      expect(front.x.abs(), greaterThan(front.z.abs()));
      expect(textOf(moved, 'npc/name').place.y, closeTo(1 + 1.8 + 0.5, 1e-9));
    });

    test('should be red after a hit and lie on its side when dead', () {
      final NpcLook look = body('minecraft:zombie');
      expect(figureOf(npcPicture(look, motionOf(look).copyWith(hurt: 6))).hurt, isTrue);
      final NpcPicture dead = npcPicture(look, motionOf(look).copyWith(death: 20));
      expect(boxOf(dead, bare(dead)).max.y, lessThan(1));
      expect(figureOf(dead).hurt, isTrue);
    });

    test('should cast the shadow of its body', () {
      double shadow(NpcLook look) => figureOf(still(look)).shadow;
      expect(shadow(body('minecraft:player')), 0.5);
      expect(shadow(body('minecraft:cow')), 0.7);
      expect(shadow(body('minecraft:armor_stand')), 0);
      expect(shadow(body('minecraft:slime', <String, Object?>{'slime': <String, Object?>{'size': 4}})), closeTo(1, 1e-9));
      expect(shadow(body('minecraft:cow', <String, Object?>{'attributes': <String, Object?>{'minecraft:scale': 2}})), closeTo(1.4, 1e-9));
    });

    test('should light bodies that glow in the dark', () {
      expect(figureOf(still(body('minecraft:blaze'))).light, StageLight.full);
      expect(figureOf(still(body('minecraft:cow'))).light, isNull);
      expect(under(still(body('minecraft:spider')), 'body:1').values.first.bright, isTrue);
    });

    test('should size the body with its scale attribute and lift its name', () {
      NpcPicture scaled(double scale) => still(body('minecraft:player', <String, Object?>{'name': 'Steve', 'attributes': <String, Object?>{'minecraft:scale': scale}}));
      double top(double scale) => boxOf(scaled(scale), bare(scaled(scale))).max.y;
      expect(top(2), closeTo(top(1) * 2, 1e-6));
      expect(textOf(scaled(2), 'npc/name').place.y, closeTo(3.6 + 0.5, 1e-9));
      expect(textOf(scaled(0.5), 'npc/name').place.y, closeTo(0.9 + 0.5, 1e-9));
    });
  });

  group('player settings', () {
    Set<String> names(NpcPicture picture) => <String>{for (final FigurePart part in figureOf(picture).parts) part.name};

    test('should hide the outer layers a definition hides', () {
      expect(names(still(body('minecraft:player'))), containsAll(<String>['hat', 'jacket', 'left_sleeve', 'right_sleeve', 'left_pants', 'right_pants']));
      final Set<String> shown = names(still(body('minecraft:player', <String, Object?>{'player': <String, Object?>{'hat': 'hidden', 'leftSleeve': 'hidden'}})));
      expect(shown, isNot(contains('hat')));
      expect(shown, isNot(contains('left_sleeve')));
      expect(shown, contains('right_sleeve'));
    });

    test('should show a spectator as a pale head without equipment', () {
      final NpcPicture ghost = still(body('minecraft:player', <String, Object?>{
        'player': <String, Object?>{'gameMode': 'spectator'},
        'equipment': <String, Object?>{'head': <String, Object?>{'id': 'minecraft:iron_helmet'}},
      }));
      expect(names(ghost), <String>{'head', 'hat'});
      expect(figureOf(ghost).parts.first.tint >>> 24, 0x26);
    });

    test('should wear the cape of its skin unless hidden or under an elytra', () {
      const NpcSkinChoice caped = NpcSkinChoice(textureId: mcSteveTexture, slim: false, cape: 'cape:one');
      final NpcPicture plain = still(body('minecraft:player'), skin: caped);
      final Bounds3 cape = boxOf(plain, figureOf(plain).parts.where((FigurePart part) => part.name == 'cape'));
      expect(cape.max.z, lessThan(-0.05), reason: 'it hangs behind the body');
      expect(cape.max.y, closeTo(24 / 16 * 0.9375, 0.05), reason: 'from the shoulders');
      expect(names(still(body('minecraft:player', <String, Object?>{'player': <String, Object?>{'cape': 'hidden'}}), skin: caped)), isNot(contains('cape')));
      expect(names(still(body('minecraft:player', <String, Object?>{'equipment': <String, Object?>{'chest': <String, Object?>{'id': 'minecraft:elytra'}}}), skin: caped)), isNot(contains('cape')));
    });
  });

  group('objects', () {
    test('should turn a display to the viewer only as its billboard says', () {
      NpcPicture shown(String? billboard) => still(
            lookOf(<String, Object?>{
              'type': 'minecraft:item_display',
              'position': <String, Object?>{'world': 'w', 'x': 0, 'y': 0, 'z': 0, 'yaw': 90, 'pitch': 0},
              'itemDisplay': <String, Object?>{'item': <String, Object?>{'id': 'minecraft:iron_sword'}, 'billboard': ?billboard},
            }),
            models: testModels(),
          );
      expect(figureOf(shown(null)).billboard, Billboard.fixed);
      expect(figureOf(shown(null)).place.axisZ.distanceTo(const Vector3(-1, 0, 0)), closeTo(0, 1e-9));
      expect(figureOf(shown('center')).billboard, Billboard.center);
    });

    test('should show a text display with its own style and no name under it', () {
      final NpcPicture sign = still(lookOf(<String, Object?>{
        'type': 'minecraft:text_display',
        'textDisplay': <String, Object?>{'text': '&6Wide\nopen', 'alignment': 'left', 'seeThrough': true, 'lineWidth': 90},
      }));
      final WorldText text = textOf(sign, 'npc/body');
      expect(text.text, 'Wide\nopen');
      expect(text.rows.first.single.colour, 0xFFFFAA00);
      expect(text.align, TextAlign.left);
      expect(text.seeThrough, isTrue);
      expect(text.lineWidth, 90);
      expect(text.billboard, Billboard.fixed);
    });

    test('should show more copies of a bigger stack, bobbing and turning', () {
      NpcPicture dropped(int count, [double time = 0]) =>
          still(body('minecraft:item', <String, Object?>{'droppedItem': <String, Object?>{'item': <String, Object?>{'id': 'minecraft:iron_sword', 'count': count}}}), models: testModels(), time: time);
      int copies(int count) => figureOf(dropped(count)).parts.where((FigurePart part) => RegExp(r'^item(:\d)?$').hasMatch(part.name)).length;
      expect(<int>[for (final int count in <int>[1, 2, 17, 33, 64]) copies(count)], <int>[1, 2, 3, 4, 5]);
      expect(figureOf(dropped(1)).shadow, 0.15);
      expect(figureOf(dropped(1)).shadowStrength, 0.75);
      expect(boxOf(dropped(1), figureOf(dropped(1)).parts).min.y, closeTo(0.1625, 1e-6));
      expect(figureOf(dropped(1, 10)).parts.first.matrix, isNot(figureOf(dropped(1)).parts.first.matrix));
    });

    test('should hang a painting on the side it faces, its art before its back', () {
      final NpcPicture painting = still(body('minecraft:painting', <String, Object?>{'painting': <String, Object?>{'variant': 'minecraft:fighters', 'facing': 'east'}}));
      final Bounds3 box = boxOf(painting, figureOf(painting).parts);
      expect(box.size.z, closeTo(4, 1e-6));
      expect(box.size.y, closeTo(2, 1e-6));
      expect(box.size.x, closeTo(1 / 16, 1e-6));
      expect(figureOf(painting).parts.map((FigurePart part) => part.texture), <String>['painting/fighters', 'painting/back']);
      expect(still(body('minecraft:painting', <String, Object?>{'painting': <String, Object?>{'variant': 'mod:poster'}})).notes.single, contains('not a vanilla painting'));
    });

    test('should float the glass of an end crystal over its base', () {
      NpcPicture crystal([double time = 0]) => still(body('minecraft:end_crystal'), time: time);
      Bounds3 part(NpcPicture picture, String name) => boxOf(picture, figureOf(picture).parts.where((FigurePart part) => part.name == name));
      expect(part(crystal(), 'base').min.y, closeTo(-1, 1e-6));
      expect(part(crystal(), 'cube').center.y, closeTo(0.9, 1e-6));
      expect(part(crystal(8), 'cube').center.y, isNot(closeTo(0.9, 1e-3)));
      expect(figureOf(still(body('minecraft:end_crystal', <String, Object?>{'endCrystal': <String, Object?>{'base': 'hidden'}}))).parts.map((FigurePart part) => part.name), isNot(contains('base')));
    });
  });

  group('armour slots', () {
    const Map<String, String> materials = <String, String>{
      'leather': 'leather', 'chainmail': 'chainmail', 'iron': 'iron', 'golden': 'gold', 'diamond': 'diamond', 'netherite': 'netherite', 'copper': 'copper', //
    };
    const Map<String, (NpcSlot, Set<String>)> pieces = <String, (NpcSlot, Set<String>)>{
      'helmet': (NpcSlot.head, <String>{'head'}),
      'chestplate': (NpcSlot.chest, <String>{'body', 'right_arm', 'left_arm'}),
      'leggings': (NpcSlot.legs, <String>{'body', 'right_leg', 'left_leg'}),
      'boots': (NpcSlot.feet, <String>{'right_leg', 'left_leg'}),
    };

    for (final String type in <String>['minecraft:player', 'minecraft:armor_stand', 'minecraft:zombie']) {
      test('should draw every material and slot on $type as its armour layer', () {
        for (final MapEntry<String, String> material in materials.entries) {
          for (final MapEntry<String, (NpcSlot, Set<String>)> piece in pieces.entries) {
            final (NpcSlot slot, Set<String> parts) = piece.value;
            final String id = 'minecraft:${material.key}_${piece.key}';
            final NpcPicture wearer = still(body(type, <String, Object?>{'equipment': <String, Object?>{slot.key: <String, Object?>{'id': id, 'components': '[dyed_color=16711680]'}}}));
            final Map<String, FigurePart> worn = under(wearer, 'equipment:${slot.key}');
            final bool leather = material.key == 'leather';
            expect(worn.keys.where((String name) => !name.startsWith('overlay') && name != 'hat').toSet(), parts, reason: '$type $id');
            final FigurePart first = worn[parts.first]!;
            expect(first.texture, 'entity/equipment/${slot == NpcSlot.legs ? 'humanoid_leggings' : 'humanoid'}/${material.value}', reason: '$type $id');
            expect(mcEntityTextureIds, contains(first.texture));
            expect(first.tint, leather ? 0xFFFF0000 : 0xFFFFFFFF, reason: '$type $id');
            expect(worn.keys.any((String name) => name.startsWith('overlay:')), leather, reason: '$type $id');
            if (leather) expect(mcEntityTextureIds, contains('${first.texture}_overlay'));
            expect(wearer.notes, isEmpty, reason: '$type $id');
          }
        }
      });
    }

    test('should take a turtle helmet as head armour and no boots in another slot', () {
      final NpcPicture diver = still(body('minecraft:player', <String, Object?>{
        'equipment': <String, Object?>{
          'head': <String, Object?>{'id': 'minecraft:turtle_helmet'},
          'legs': <String, Object?>{'id': 'minecraft:iron_boots'},
        },
      }));
      expect(under(diver, 'equipment:head')['head']!.texture, 'entity/equipment/humanoid/turtle_scute');
      expect(under(diver, 'equipment:legs'), isEmpty);
      expect(diver.notes.single, startsWith('Iron boots is not drawn'));
    });

    test('should close the armour a pixel round the body and half a pixel round the legs', () {
      final NpcPicture worn = still(body('minecraft:player', <String, Object?>{
        'equipment': <String, Object?>{
          'chest': <String, Object?>{'id': 'minecraft:iron_chestplate'},
          'legs': <String, Object?>{'id': 'minecraft:iron_leggings'},
        },
      }));
      double wide(String name) => (name.isEmpty ? figureOf(worn).parts.singleWhere((FigurePart part) => part.name == 'body') : under(worn, name)['body']!).mesh.bounds.size.x * 16;
      expect(wide('equipment:chest') - wide(''), closeTo(2, 1e-6));
      expect(wide('equipment:legs') - wide(''), closeTo(1, 1e-6));
    });
  });

  group('glowing', () {
    int? glow(Map<String, Object?> extra) => figureOf(still(body('minecraft:player', extra))).glow;

    test('should outline a glowing body in its team colour, white without one', () {
      expect(glow(const <String, Object?>{}), isNull);
      expect(glow(const <String, Object?>{'glowing': false, 'teamColor': 'gold'}), isNull);
      expect(glow(const <String, Object?>{'glowing': true}), 0xFFFFFFFF);
      expect(glow(const <String, Object?>{'glowing': true, 'teamColor': 'gold'}), 0xFFFFAA00);
      expect(frameOf(still(body('minecraft:player', const <String, Object?>{'glowing': true}))).glows, isTrue);
    });

    test('should take it from a trait group', () {
      final NpcEffective effective = effectiveNpc(
        <String, Object?>{'type': 'minecraft:player', 'name': 'Ferryman', 'groups': <Object?>['harbor-crew']},
        <String, Map<String, Object?>>{'harbor-crew': <String, Object?>{'values': <String, Object?>{'glowing': true, 'teamColor': 'aqua'}}},
      )!;
      expect(figureOf(still(lookOf(effective.json))).glow, 0xFF55FFFF);
    });
  });
}
