import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/npc/placeholder_skins.dart';
import 'package:test/test.dart';

const String _folder = '../web/web/$placeholderSkinBase';

void main() {
  group('placeholder index', () {
    test('should match the built-in list in the committed index.json', () {
      expect(File('$_folder/index.json').readAsStringSync(), placeholderIndexJson(placeholderSkins), reason: 'run dart run tool/generate_placeholder_skins.dart');
    });

    test('should list every look in both arm models with a 64x64 PNG on disk', () {
      expect(placeholderLooks.length, 8);
      for (final PlaceholderLook look in placeholderLooks) {
        for (final bool slim in <bool>[false, true]) {
          final PlaceholderSkin skin = placeholderSkinFor(look, slim: slim);
          expect(skin.arms, slim ? 'slim' : 'classic');
          final Uint8List png = File('$_folder/${skin.file}').readAsBytesSync();
          final ByteData header = ByteData.sublistView(png);
          expect(png.sublist(1, 4), 'PNG'.codeUnits, reason: skin.file);
          expect(header.getUint32(16), 64, reason: '${skin.file} width');
          expect(header.getUint32(20), 64, reason: '${skin.file} height');
        }
      }
    });
  });
}
