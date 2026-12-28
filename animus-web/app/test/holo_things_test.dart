import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:animus_editor/logic/gui/holo_piece.dart';
import 'package:animus_editor/logic/gui/hologram_layout.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/mc/gui/holo_things.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/figure_models.dart';

const Map<String, Object?> _head = <String, Object?>{
  'chest': <String, Object?>{
    'model': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:block/sand', 'model': <String, Object?>{'type': 'minecraft:chest', 'texture': 'minecraft:normal'}},
  },
  'player_head': <String, Object?>{
    'model': <String, Object?>{'type': 'minecraft:special', 'base': 'minecraft:block/sand', 'model': <String, Object?>{'type': 'minecraft:player_head'}},
  },
};

HoloPicture picture(Map<String, HoloPiece> pieces, {String? Function(String player)? headSkin}) => holoPicture(pieces, key: 'holo', models: testModels(items: _head), headSkin: headSkin);

HoloPicture hologram(JsonMap json) {
  final GuiValues values = GuiValues.sample();
  return picture(hologramPieces(json, hologramShown(json, values), values, at: const Place(0, 2, 0)).pieces);
}

T only<T extends StageThing>(HoloPicture picture) => picture.things.whereType<T>().single;

/// The box that the parts of [figure] fill in the world, seen from the south.
Bounds3 boxOf(Figure figure) =>
    figure.parts.map((FigurePart part) => (figure.place * part.matrix).applyBounds(part.mesh.bounds)).reduce((Bounds3 a, Bounds3 b) => a.union(b));

void main() {
  test('should stand every row of text in one text on the anchor, with the style of the document', () {
    final WorldText text = only(hologram(<String, Object?>{
      'yaw': 30,
      'pitch': 10,
      'lines': <Object?>['&6&lWelcome', 'Second', null],
      'style': <String, Object?>{
        'billboard': 'vertical', 'shadow': true, 'seeThrough': false, 'textAlignment': 'left', 'backgroundArgb': '#80112233', 'textOpacity': 128, //
        'lineWidth': 120, 'viewRange': 0.5, 'blockLight': 7, 'skyLight': 3, 'scaleX': 2, 'scaleY': 3,
      },
    }));
    expect(text.key, 'holo/text');
    expect(text.place, const Vector3(0, 2, 0));
    expect(text.text, 'Welcome\nSecond\n');
    expect(text.rows.first.single.bold, isTrue);
    expect(text.rows[1].single.bold, isTrue, reason: 'one text carries its style into the next row');
    expect(<Object?>[text.billboard, text.yaw, text.pitch, text.align, text.plate, text.shadow, text.seeThrough, text.lineWidth], <Object?>[Billboard.vertical, 30, 10, TextAlign.left, 0x80112233, true, false, 120]);
    expect(text.opacity, closeTo(128 / 255, 1e-9));
    expect(text.range, 32);
    expect(text.light, const StageLight(3, 7));
    expect(text.transform!.axisX.length, closeTo(2, 1e-9));
    expect(text.transform!.axisY.length, closeTo(3, 1e-9));
  });

  test('should draw the opacities as the client does', () {
    expect(displayOpacity(0), 1);
    expect(displayOpacity(3), 1);
    expect(displayOpacity(20), 0);
    expect(displayOpacity(255), 1);
  });

  test('should draw a block line as large as its scale and centred on its rows', () {
    final Figure block = only(hologram(<String, Object?>{'lines': <Object?>[<String, Object?>{'block': 'minecraft:sand', 'scale': 0.5}]}));
    final Bounds3 box = boxOf(block);
    expect(box.max.x - box.min.x, closeTo(0.5, 1e-6));
    expect((box.min.y + box.max.y) / 2, closeTo(2.25, 1e-6), reason: 'half a block takes two rows');
    expect(block.billboard, Billboard.fixed);
  });

  test('should draw a chest as its item, turned as its state says', () {
    Bounds3 lock(String state) {
      final HoloPicture shown = picture(<String, HoloPiece>{'one': HoloBlock(Place.zero, state, style: HoloStyle.menu)});
      expect(shown.undrawn, isEmpty);
      final Figure chest = only(shown);
      expect(boxOf(chest).size.x, closeTo(.875, .13));
      return chest.parts.map((FigurePart part) => (chest.place * part.matrix).applyBounds(part.mesh.bounds)).reduce((Bounds3 a, Bounds3 b) => a.size.x * a.size.y * a.size.z < b.size.x * b.size.y * b.size.z ? a : b);
    }

    expect(lock('minecraft:chest').max.z, lessThan(.1), reason: 'a chest faces north');
    expect(lock('chest[facing=south]').min.z, greaterThan(.9));
    expect(lock('chest[facing=east,type=single]').min.x, greaterThan(.9));
  });

  test('should turn an item line to the viewer and lift it off the text', () {
    final Figure item = only(hologram(<String, Object?>{'lines': <Object?>[<String, Object?>{'item': <String, Object?>{'type': 'item', 'item': 'minecraft:sand'}}]}));
    expect(item.billboard, Billboard.center);
    final Bounds3 box = item.parts.map((FigurePart part) => part.matrix.applyBounds(part.mesh.bounds)).reduce((Bounds3 a, Bounds3 b) => a.union(b));
    expect((box.min.z + box.max.z) / 2, closeTo(0.52, 1e-6));
  });

  test('should shimmer what is enchanted and dye what is dyed', () {
    HoloPicture item(String id, {String? components}) =>
        picture(<String, HoloPiece>{'one': HoloItem(Place.zero, WindowItem(id, components: components), style: HoloStyle.menu)});
    expect(only<Figure>(item('minecraft:iron_sword', components: '[enchantments={sharpness:1}]')).parts.first.glint, Glint.item);
    expect(only<Figure>(item('minecraft:iron_sword')).parts.first.glint, Glint.none);
  });

  test('should show a mob of a line as the plain mob', () {
    final HoloPicture shown = hologram(<String, Object?>{'yaw': 90, 'lines': <Object?>[<String, Object?>{'entity': 'pig'}]});
    final Figure pig = only(shown);
    expect(pig.key, 'holo/line:0');
    expect(pig.parts, isNotEmpty);
    expect(pig.place.translation.y, closeTo(2, 1e-9), reason: 'a mob of one block has its feet at the foot of its rows');
  });

  test('should say what the game would not draw either', () {
    final HoloPicture shown = hologram(<String, Object?>{'lines': <Object?>[<String, Object?>{'entity': 'minecraft:not_a_mob'}, <String, Object?>{'item': <String, Object?>{'item': 'minecraft:nothing_like_it'}}]});
    expect(shown.notes, hasLength(1));
    expect(shown.undrawn.single.item, 'nothing_like_it');
  });

  test('should put the round shadow and the outline where the style asks for them', () {
    const HoloStyle style = HoloStyle(shadowRadius: 0.5, shadowStrength: 0.8, glow: 0x123456);
    final HoloPicture text = picture(<String, HoloPiece>{'t': const HoloText(Place(0, 1, 0), 'Hi', style: style)});
    final Figure under = text.things.whereType<Figure>().single;
    expect(<Object?>[under.key, under.shadow, under.shadowStrength], <Object?>['holo/t/shadow', 0.5, 0.8]);
    final Figure block = only(picture(<String, HoloPiece>{'b': const HoloBlock(Place(0, 1, 0), 'minecraft:sand', style: style)}));
    expect(<Object?>[block.shadow, block.glow], <Object?>[0.5, 0xFF123456]);
  });

  test('should give the head of an account its skin once it is known', () {
    const HoloItem head = HoloItem(Place.zero, WindowItem('minecraft:player_head', head: 'Notch'), style: HoloStyle.menu, pose: HoloItemPose.head);
    final HoloPicture plain = picture(<String, HoloPiece>{'h': head}), known = picture(<String, HoloPiece>{'h': head}, headSkin: (String player) => player == 'Notch' ? 'skin:x' : null);
    expect(only<Figure>(plain).parts, isNotEmpty);
    expect(only<Figure>(plain).parts.first.texture, isNot('skin:x'));
    expect(only<Figure>(known).parts.map((FigurePart part) => part.texture).toSet(), <String>{'skin:x'});
  });

  test('should take presses on its boxes without drawing them', () {
    final HoloPicture shown = hologram(<String, Object?>{'lines': <Object?>['a', 'b'], 'actions': <Object?>[<String, Object?>{'type': 'stop'}]});
    final Figure box = only(shown);
    expect(box.key, 'holo/hitbox');
    expect(box.parts, isEmpty);
    expect(box.press!.max.x - box.press!.min.x, closeTo(1.2, 1e-9));
  });

  test('should glide to a new place in the ticks of the piece', () {
    final HoloGlide glide = HoloGlide();
    HoloPiece at(double x, {int ticks = 4}) => HoloText(Place(x, 0, 0), 'a', style: HoloStyle.menu, ticks: ticks);
    Place shown(HoloPiece piece, double tick) => glide.at(<String, HoloPiece>{'a': piece}, tick)['a']!.at;
    expect(shown(at(0), 0).x, 0);
    expect(shown(at(8), 10).x, 0);
    expect(shown(at(8), 12).x, 4);
    expect(glide.moves(12), isTrue);
    expect(shown(at(8), 14).x, 8);
    expect(glide.moves(14), isFalse);
    expect(shown(at(0, ticks: 0), 15).x, 0);
  });
}
