import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/logic/npc/default_skins.dart';
import 'package:animus_editor/mc/npc/npc_skin_failure.dart';
import 'package:animus_editor/services/skin_images.dart';
import 'package:test/test.dart';

import 'support/hastily.dart';
import 'support/memory_host.dart';

/// Every pixel says where it is: red its column, green its row.
Pixels _chart(int width, int height) {
  final Uint8List rgba = Uint8List(width * height * 4);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      rgba.setAll((y * width + x) * 4, <int>[x, y, 0, 255]);
    }
  }
  return Pixels(width, height, rgba);
}

(int, int) _at(Pixels picture, int x, int y) {
  final int place = (y * picture.width + x) * 4;
  return (picture.rgba[place], picture.rgba[place + 1]);
}

void main() {
  late MemoryHost host;
  late SkinImages skins;

  setUp(() {
    host = MemoryHost();
    skins = SkinImages(host);
  });

  test('should mirror the right leg and arm of a 64x32 skin onto the left', () {
    final Pixels wide = widenLegacySkin(_chart(64, 32));
    expect((wide.width, wide.height), (64, 64));
    expect(_at(wide, 10, 5), (10, 5), reason: 'the old half stays');
    // The front of the right leg (4..7, 20..31) is the front of the left leg (20..23, 52..63), turned round.
    expect(_at(wide, 20, 52), (7, 20));
    expect(_at(wide, 23, 63), (4, 31));
    // The front of the right arm (44..47, 20..31) goes to (36..39, 52..63).
    expect(_at(wide, 36, 52), (47, 20));
    expect(_at(wide, 39, 63), (44, 31));
  });

  test('should keep a skin with its picture and the PNG a workspace stores', () async {
    int heard = 0;
    skins.addListener(() => heard++);
    final LoadedSkin skin = await skins.keep('abc', await host.encodeImage(_chart(64, 64)), 'guard.png');
    expect(skin.source, 'guard.png');
    expect(skin.textureId, 'skin:abc');
    expect(_at((await host.decodeImage(skin.png))!, 9, 40), (9, 40));
    expect(skins.forKey('abc'), same(skin));
    expect(heard, 1);
  });

  test('should refuse pictures of another size and files that are no picture', () async {
    await expectLater(
      skins.keep('a', await host.encodeImage(_chart(32, 32)), 'x.png'),
      throwsA(isA<FormatException>().having((FormatException failure) => failure.message, 'message', 'A skin is 64x64 or 64x32 pixels; this image is 32x32.')),
    );
    await expectLater(skins.keep('a', Uint8List.fromList(<int>[1, 2, 3]), 'notes.txt'), throwsStateError);
    expect(skins.forKey('a'), isNull);
  });

  test('should read the PNG a workspace keeps once', () async {
    final Uint8List png = await host.encodeImage(_chart(64, 64));
    expect(skins.forKeyOrWorkspace('k', png), isNull, reason: 'still being read');
    await Future<void>.delayed(Duration.zero);
    expect(skins.forKeyOrWorkspace('k', png), isNotNull);
    final Uint8List broken = Uint8List.fromList(<int>[0]);
    expect(skins.forKeyOrWorkspace('b', broken), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(skins.forKeyOrWorkspace('b', broken), isNull);
    expect(skins.forKeyOrWorkspace('c', null), isNull);
    expect((skins.missed('b'), skins.missed('k'), skins.missed('c')), (true, false, false));
  });

  test('should say which picture could not be read, until one is kept', () async {
    final DefaultSkin noor = vanillaDefaultSkins.first;
    int heard = 0;
    skins.addListener(() => heard++);
    host.files.offline = true;
    expect(skins.standard(noor), isNull);
    expect(skins.missed(noor.texture), isFalse, reason: 'still being read');
    await Future<void>.delayed(Duration.zero);
    expect((skins.missed(noor.texture), heard), (true, 1));

    await skins.keep(noor.texture, await host.encodeImage(_chart(64, 64)), 'noor.png');
    expect(skins.missed(noor.texture), isFalse);
  });

  test('should ask again by itself for a skin of the game that did not arrive', () async {
    final DefaultSkin noor = vanillaDefaultSkins.first;
    host.files.files[noor.url] = await host.encodeImage(_chart(64, 64));
    await hastily(() async {
      host.files.offline = true;
      skins.standard(noor);
      await until(() => skins.missed(noor.texture));
      host.files.offline = false;
      await until(() => skins.standard(noor) != null);
      expect(skins.missed(noor.texture), isFalse);
    });
  });

  test('should fetch a cape once and leave its size', () async {
    const String address = 'http://textures.minecraft.net/texture/cape';
    host.skins[Uri.parse('https://textures.minecraft.net/texture/cape')] = await host.encodeImage(_chart(64, 32));
    expect(skins.cape(address), isNull, reason: 'still on its way');
    await until(() => skins.cape(address) != null);
    expect((skins.cape(address)!.pixels.width, skins.cape(address)!.pixels.height), (64, 32));
    expect(skins.forKey(skins.cape(address)!.textureId.substring('skin:'.length)), same(skins.cape(address)));
  });

  test('should fetch an address and say what it answered', () async {
    host.skins[Uri.parse('https://skins.example/guard.png')] = await host.encodeImage(_chart(64, 64));
    expect((await skins.fetchUrl('u', ' https://skins.example/guard.png ')).source, 'https://skins.example/guard.png');
    await expectLater(skins.fetchUrl('u', 'guard.png'), throwsA(isA<FormatException>()));
    final Object failure = await skins.fetchUrl('u', 'https://skins.example/gone.png').then<Object>((LoadedSkin skin) => skin, onError: (Object error) => error);
    expect(skinFailureText(failure), contains('HTTP 404'));
  });
}
