// The preview draws mobs from the model pack the extraction tool writes from
// a client jar with the editor's own texture list. A pack extracted before
// the list named the mob textures drew villagers white.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/zip.dart';
import 'package:animus_editor/mc/assets/mc_pack_manifest.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart';
import 'package:animus_editor/mc/rigs/mc_mob_bodies.dart';
import 'package:animus_editor/mc/rigs/mc_mob_body.dart';
import 'package:animus_editor/mc/rigs/mc_rigs.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

import '../tool/mc_extract/jar_assets.dart';
import '../tool/mc_extract/pack_writer.dart';

/// The textures a desert farmer villager at master level draws with.
List<String> villagerTextures() => <String>[
      for (final McMobLayer layer in mcMobBody('minecraft:villager', const <String, Object?>{'type': 'desert', 'profession': 'farmer', 'level': 'master'})!.layers) layer.texture,
    ];

/// The pack under [folder], or null when none was extracted there.
McPackManifest? packAt(String folder) {
  final File file = File('$folder/pack.json');
  if (!file.existsSync()) return null;
  return McPackManifest.fromJson(jsonDecode(file.readAsStringSync()) as Map<String, Object?>);
}

void main() {
  test('a villager finds its body, biome, job and badge textures in an extracted pack', () async {
    final Uint8List png = Uint8List.fromList(img.encodePng(img.Image(width: 16, height: 16)));
    final Uint8List jar = writeZip(<String, Uint8List>{
      for (final String id in <String>['block/stone', 'item/apple', ...mcEntityTextureIds]) 'assets/minecraft/textures/$id.png': png,
    });
    final Directory out = Directory.systemTemp.createTempSync('animus-pack-');
    addTearDown(() => out.deleteSync(recursive: true));
    await PackWriter(
      jar: JarAssets.fromBytes(jar),
      version: '26.4.1',
      jarSha256: '0',
      generatedAt: '2026-11-13T00:00:00Z',
      entityTextures: mcEntityTextureIds,
    ).write(out);
    final McPackManifest pack = packAt(out.path)!;

    final List<String> textures = villagerTextures();
    expect(textures, containsAll(<String>['entity/villager/villager', 'entity/villager/type/desert', 'entity/villager/profession/farmer', 'entity/villager/profession_level/diamond']));
    for (final String id in textures) {
      final String? path = pack.entityTextures[id];
      expect(path, isNotNull, reason: id);
      expect(File('${out.path}/$path').existsSync(), isTrue, reason: id);
    }
  });

  test('a texture of an atlas ends inside its own texels, so no line of its neighbour shows', () {
    const McAtlas atlas = McAtlas(image: 'items.png', width: 64, height: 32, entries: <String, McAtlasEntry>{
      'item/barrier': McAtlasEntry(id: 'item/barrier', x: 16, y: 0, width: 16, height: 32, frames: 2),
    });
    final McUvRect uv = atlas.uv('item/barrier')!;
    expect(<int>[(uv.u0 * 64).floor(), (uv.v0 * 32).floor(), (uv.u1 * 64).floor(), (uv.v1 * 32).floor()], <int>[16, 0, 31, 15]);
  });

  final McPackManifest? local = packAt('../web/web/assets/mc/26.4.1');
  test('the pack extracted in this checkout carries every texture the editor draws', () {
    final List<String> missing = <String>[for (final String id in mcEntityTextureIds) if (!local!.entityTextures.containsKey(id)) id];
    expect(missing, isEmpty,
        reason: '../web/web/assets/mc/26.4.1 is older than the texture list; extract it again with '
            'dart run tool/extract_minecraft_world_assets.dart --jar=<26.4.1 client jar> --version=26.4.1');
  }, skip: local == null ? 'no model pack extracted in ../web/web/assets/mc/26.4.1' : false);
}
