// The skins of the accounts that player heads name.
import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/parts/gui/head_skins.dart';
import 'package:animus_editor/services/skin_images.dart';
import 'package:animus_editor/state/skin_signing.dart';
import 'package:test/test.dart';

import 'support/hastily.dart';
import 'support/memory_host.dart';
import 'skin_textures_test.dart' show skinDocument;

void main() {
  late SkinImages skins;
  late List<String> asked;
  late HeadSkins heads;

  Future<SignedSkin> sign({
    Uint8List? png,
    String? url,
    String? player,
    String? mineskin,
    required bool slim,
    String? label,
    void Function(String state)? progress,
  }) async {
    asked.add(player!);
    if (player == 'Nobody') throw const SkinSignFailure('No such account.');
    return SignedSkin('id', jsonEncode(skinDocument()));
  }

  setUp(() {
    final MemoryHost host = MemoryHost();
    skins = SkinImages(host);
    asked = <String>[];
    heads = HeadSkins(skins, () => sign);
  });

  test('should show the skin of a name that the page already has', () async {
    expect(heads.known('Zombie_Fan'), isNull);
    await skins.keep('name:zombie_fan', await MemoryHost().encodeImage(Pixels(64, 64, Uint8List(64 * 64 * 4))), 'a test');
    expect(heads.known('Zombie_Fan')?.textureId, 'skin:name:zombie_fan');
    expect(heads.of('Zombie_Fan'), same(heads.known('Zombie_Fan')));
    expect(asked, isEmpty);
  });

  test(
    'should ask the server once for the name that stays',
    () => hastily(() async {
      heads.of('Zom');
      await Future<void>.value();
      heads.of('Zombie');
      await Future<void>.value();
      heads.of('Zombie');
      await until(() => asked.isNotEmpty);
      heads.of('Zombie');
      await Future<void>.delayed(Duration.zero);
      expect(asked, <String>['Zombie']);
      expect(skins.textures.stateOf('name:zombie'), isNotNull);
    }),
  );

  test(
    'should ask for every head of one window',
    () => hastily(() async {
      void draw() => <String>['Ann', 'Ben', 'Cem'].forEach(heads.of);
      draw();
      await Future<void>.value();
      draw();
      await until(() => asked.length == 3);
      expect(asked.toSet(), <String>{'Ann', 'Ben', 'Cem'});
    }),
  );

  test(
    'should leave the sample player, words that are no account and an account that failed',
    () => hastily(() async {
      heads
        ..of('Steve')
        ..of('{{ viewer.name }}')
        ..of('Nobody');
      await until(() => asked.isNotEmpty);
      heads.of('Nobody');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(asked, <String>['Nobody']);
    }),
  );
}
