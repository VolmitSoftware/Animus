import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/assets/mc_pack_manifest.dart';

import 'memory_host.dart';

const String packFolder = 'assets/mc/$mcPackVersion';

/// The files of a pack whose sheets hold one picture each, called [block] and
/// [item], or nothing. [entities] are its other textures and their files.
Future<Map<String, Object>> smallPack({
  String? block,
  String? item,
  List<int> blockColour = const <int>[0, 0, 0, 0],
  List<int> itemColour = const <int>[0, 0, 0, 0],
  Map<String, String> entities = const <String, String>{},
}) async {
  Future<Uint8List> picture(List<int> colour) => MemoryHost().encodeImage(Pixels(2, 2, Uint8List.fromList(<int>[for (int pixel = 0; pixel < 4; pixel++) ...colour])));
  Map<String, Object?> sheet(String image, String? texture) => <String, Object?>{
        'image': image,
        'width': 2,
        'height': 2,
        'entries': <String, Object?>{
          ?texture: <String, Object?>{'x': 0, 'y': 0, 'w': 2, 'h': 2},
        },
      };
  return <String, Object>{
    '$packFolder/pack.json': <String, Object?>{
      'version': mcPackVersion,
      'jarSha256': '',
      'generatedAt': '',
      'blocks': sheet('blocks.png', block),
      'items': sheet('items.png', item),
      'entityTextures': entities,
      'counts': <String, Object?>{},
      'spriteFallbacks': <Object?>[],
    },
    '$packFolder/models.json': <String, Object?>{},
    '$packFolder/effects/font.json': <String, Object?>{'width': 32, 'height': 32, 'spaces': <String, Object?>{' ': 4}, 'groups': <Object?>[]},
    '$packFolder/effects/particles.json': <String, Object?>{'width': 8, 'height': 8, 'sprites': <String, Object?>{}, 'types': <String, Object?>{}},
    '$packFolder/blocks.png': await picture(blockColour),
    '$packFolder/items.png': await picture(itemColour),
  };
}
