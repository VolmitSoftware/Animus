import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/assets/mc_pack_manifest.dart';
import 'package:animus_editor/mc/npc/mc_text.dart';
import 'package:animus_editor/services/screen_pack.dart';
import 'package:test/test.dart';

import '../support/hastily.dart';
import '../support/memory_host.dart';

const String _folder = 'assets/mc/$mcPackVersion';

Future<MemoryHost> _site() async {
  final MemoryHost host = MemoryHost();
  final Uint8List picture = await host.encodeImage(Pixels(128, 16, Uint8List(128 * 16 * 4)..fillRange(0, 128 * 16 * 4, 255)));
  host.files.files.addAll(<String, Object>{
    '$_folder/screen/sprites.json': <String, Object?>{
      'widget/button': <Object?>[0, 0, 20, 10, 3, 3, 3, 3],
    },
    '$_folder/screen/sprites.png': picture,
    '$_folder/effects/font.png': picture,
    '$_folder/effects/font.json': <String, Object?>{
      'width': 128,
      'height': 16,
      'spaces': <String, Object?>{' ': 4},
      'groups': <Object?>[
        <String, Object?>{
          'ascent': 7,
          'height': 8,
          'cell': <Object?>[8, 8],
          'chars': 'ab',
          'widths': <Object?>[5, 5],
        },
      ],
    },
  });
  return host;
}

void main() {
  test('should read the pictures and the letters once for the page', () async {
    final MemoryHost host = await _site();
    final ScreenPack pack = ScreenPack.of(host);
    int heard = 0;
    pack.addListener(() => heard++);
    expect(pack.font.width(const <McTextRun>[McTextRun('ab')]), 10);
    await Future.wait(<Future<void>>[pack.load(), ScreenPack.of(host).load()]);
    expect(heard, 1);
    expect(pack.art!.sprites.keys, <String>['widget/button']);
    expect(pack.font.width(const <McTextRun>[McTextRun('ab')]), 12);
    expect(host.files.asked.where((String path) => path.endsWith('sprites.png')), hasLength(1));
  });

  test('should ask again for what did not arrive, and not for what the site lacks', () async {
    await hastily(() async {
      final MemoryHost host = await _site();
      host.files.offline = true;
      final ScreenPack pack = ScreenPack.of(host);
      await pack.load();
      expect((pack.art, pack.failure), (null, ScreenFailure.network));
      host.files.offline = false;
      await until(() => pack.art != null);
      expect(pack.failure, isNull);
    });
    final MemoryHost bare = MemoryHost();
    await ScreenPack.of(bare).load();
    expect(ScreenPack.of(bare).failure, ScreenFailure.missing);
    final int asked = bare.files.asked.length;
    await ScreenPack.of(bare).load();
    expect(bare.files.asked, hasLength(asked));
  });
}
