import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/npc/npc_armor.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:animus_editor/mc/rigs/mc_trims.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart' show FigurePart, Glint;
import 'package:test/test.dart';

import 'support/memory_host.dart';
import 'support/pictures.dart';
import 'support/small_pack.dart';

Pixels _row(List<int> argb) => Pixels(
      argb.length,
      1,
      Uint8List.fromList(<int>[
        for (final int colour in argb) ...<int>[colour >> 16 & 0xFF, colour >> 8 & 0xFF, colour & 0xFF, colour >> 24 & 0xFF],
      ]),
    );

String? _trim(String id, String? components) {
  final NpcItem item = NpcItem(id: 'minecraft:$id', components: components);
  final McArmorPiece piece = mcArmorPiece(item)!;
  return mcTrimTexture(item, material: piece.material, legs: piece.slot == NpcSlot.legs);
}

void main() {
  test('should name the pattern and the colours a trim is drawn in', () {
    expect(_trim('iron_chestplate', '[trim={material:"minecraft:gold",pattern:"minecraft:coast"}]'), 'trims/entity/humanoid/coast*gold');
    expect(_trim('leather_leggings', "[trim={pattern:'minecraft:rib', material:'minecraft:redstone'},dyed_color=255]"), 'trims/entity/humanoid_leggings/rib*redstone');
    expect(_trim('golden_boots', '[trim={material:gold,pattern:coast}]'), 'trims/entity/humanoid/coast*gold_darker', reason: 'gold on gold');
    expect(_trim('diamond_boots', '[trim={material:amethyst,pattern:coast}]'), 'trims/entity/humanoid/coast*amethyst');
  });

  test('should leave out a trim that the client has no picture for', () {
    expect(_trim('iron_boots', null), isNull);
    expect(_trim('iron_boots', '[trim={material:"minecraft:gold"}]'), isNull);
    expect(_trim('iron_boots', '[trim={material:"pack:tin",pattern:"minecraft:coast"}]'), isNull);
    expect(_trim('iron_boots', '[trim={material:"minecraft:gold",pattern:"pack:own"}]'), isNull);
  });

  test('should take every picture a trim is made of into the pack', () {
    for (final String pattern in mcTrimPatterns) {
      for (final String component in <String>['iron_boots', 'iron_leggings']) {
        final McTrimPictures made = mcTrimPictures(_trim(component, '[trim={material:iron,pattern:$pattern}]')!)!;
        expect(mcEntityTextureIds, containsAll(<String>[made.pattern, made.from, made.to]));
      }
    }
    expect(mcTrimPictures('entity/cow'), isNull);
  });

  test('should put the colours of the material where the grey ones are and leave the rest', () {
    final Pixels pattern = _row(<int>[0x00000000, 0xFFE0E0E0, 0x80606060, 0xFF123456]);
    final Pixels made = mcRecoloured(pattern, from: _row(<int>[0xFFE0E0E0, 0xFF606060]), to: _row(<int>[0xFFFFDD00, 0xFF884400]));
    expect(made.rgba, _row(<int>[0x00000000, 0xFFFFDD00, 0x80884400, 0xFF123456]).rgba);
  });

  test('should read a trim from the pictures of the pack', () async {
    final MemoryHost host = MemoryHost();
    const String id = 'trims/entity/humanoid/coast*gold';
    final McTrimPictures made = mcTrimPictures(id)!;
    host.files.files.addAll(await smallPack(entities: <String, String>{for (final String each in <String>[made.pattern, made.from, made.to]) each: '$each.png'}));
    host.files.files.addAll(<String, Object>{
      '$packFolder/${made.pattern}.png': await host.encodeImage(_row(<int>[0xFF808080])),
      '$packFolder/${made.from}.png': await host.encodeImage(_row(<int>[0xFF808080])),
      '$packFolder/${made.to}.png': await host.encodeImage(_row(<int>[0xFFFFDD00])),
    });
    final ModelPack pack = ModelPack(host.files, host.decodeImage);
    await pack.load();
    expect(pack.has(id), isTrue);
    expect(pack.has('trims/entity/humanoid/coast*lapis'), isFalse);
    await pack.ensure(id);
    expect(pack.texture(id)!.rgba, <int>[0xFF, 0xDD, 0x00, 0xFF]);
  });

  test('should draw the trim over the armour and the glint over both', () {
    final Map<String, FigurePart> worn = under(
      still(body('minecraft:player', <String, Object?>{
        'equipment': <String, Object?>{
          'chest': <String, Object?>{'id': 'minecraft:iron_chestplate', 'components': '[trim={material:lapis,pattern:eye},enchantments={sharpness:1}]'},
        },
      })),
      'equipment:chest',
    );
    expect(worn['body']!.glint, Glint.none);
    expect(worn['trim:body']!.texture, 'trims/entity/humanoid/eye*lapis');
    expect(worn['trim:body']!.glint, Glint.armour);
  });

  test('should leave the armour of the young without a trim', () {
    final Map<String, FigurePart> worn = under(
      still(body('minecraft:zombie', <String, Object?>{
        'baby': true,
        'equipment': <String, Object?>{
          'chest': <String, Object?>{'id': 'minecraft:iron_chestplate', 'components': '[trim={material:lapis,pattern:eye}]'},
        },
      })),
      'equipment:chest',
    );
    expect(worn, isNotEmpty);
    expect(worn.keys.where((String name) => name.startsWith('trim')), isEmpty);
  });
}
