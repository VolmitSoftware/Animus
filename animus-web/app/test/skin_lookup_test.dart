import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/services/skin_lookup.dart';
import 'package:animus_editor/services/skin_textures.dart';
import 'package:animus_editor/state/skin_signing.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

String _textures({bool skin = true}) => base64Encode(utf8.encode(jsonEncode(<String, Object?>{
      'profileName': 'Notch',
      'textures': <String, Object?>{if (skin) 'SKIN': <String, Object?>{'url': 'http://textures.minecraft.net/texture/abc'}},
    })));

JsonMap _account(String name, String textures) => <String, Object?>{
      'success': true,
      'data': <String, Object?>{
        'player': <String, Object?>{
          'username': name,
          'properties': <Object?>[
            <String, Object?>{'name': 'textures', 'value': textures, 'signature': 'c2ln'},
          ],
        },
      },
    };

void main() {
  final List<Uri> asked = <Uri>[];
  setUp(asked.clear);

  SkinLookup lookup(Object answer) => SkinLookup((Uri address) async {
        asked.add(address);
        if (answer is Exception) throw answer;
        return Uint8List.fromList(utf8.encode(answer is String ? answer : jsonEncode(answer)));
      });

  Matcher fails(String message) => throwsA(isA<SkinSignFailure>().having((SkinSignFailure each) => each.message, 'message', message));

  group('player', () {
    test('should give the signed skin of the account under its own spelling', () async {
      final SignedSkin skin = await lookup(_account('Notch', _textures())).player(' notch ');
      expect(asked, <Uri>[Uri.parse('https://playerdb.co/api/player/minecraft/notch')]);
      expect(jsonDecode(skin.source), <String, Object?>{'textureRaw': _textures(), 'signature': 'c2ln', 'player': 'Notch'});
      expect(skin.id, sha256.convert(utf8.encode(skin.source)).toString());
    });

    test('should ask nobody for a text that is no name', () async {
      for (final String text in <String>['', 'two words', 'a/../b', 'x' * 17, 'Zoë']) {
        await expectLater(lookup('').player(text), fails('A player name has up to 16 letters, digits and underscores.'));
      }
      expect(asked, isEmpty);
    });

    test('should say that nobody has the name', () async {
      for (final int status in <int>[400, 404, 500]) {
        await expectLater(lookup(SkinTextureRefused(status)).player('nobody'), fails('No Minecraft account called "nobody" was found.'));
      }
    });

    test('should say that an account has no skin of its own', () => expectLater(lookup(_account('Alex', _textures(skin: false))).player('Alex'), fails('"Alex" has no skin of its own.')));

    test('should say which site is out of reach, busy or broken', () async {
      await expectLater(lookup(Exception('Failed to fetch')).player('Notch'), fails('playerdb.co cannot be reached.'));
      await expectLater(lookup(const SkinTextureRefused(429)).player('Notch'), fails('playerdb.co is busy. Try again in a minute.'));
      await expectLater(lookup('<html>').player('Notch'), fails('playerdb.co gave an answer that cannot be read.'));
    });
  });

  group('mineSkin', () {
    final JsonMap answer = <String, Object?>{
      'skin': <String, Object?>{
        'texture': <String, Object?>{
          'data': <String, Object?>{'value': _textures(), 'signature': 'c2ln'},
        },
      },
    };

    test('should read links and ids of both kinds', () async {
      const String uuid = 'd6f4a0c3ea324e52bcdba78b2e23122a';
      const Map<String, String> asks = <String, String>{
        'https://mineskin.org/skins/$uuid': uuid,
        'minesk.in/01a9991d': '01a9991d',
        'https://www.mineskin.org/01a9991d?from=list': '01a9991d',
        'D6F4A0C3-EA32-4E52-BCDB-A78B2E23122A': uuid,
        ' 01a9991d ': '01a9991d',
      };
      for (final MapEntry<String, String> each in asks.entries) {
        final SignedSkin skin = await lookup(answer).mineSkin(each.key);
        expect(asked.last, Uri.parse('https://api.mineskin.org/v2/skins/${each.value}'), reason: each.key);
        expect(jsonDecode(skin.source), <String, Object?>{'textureRaw': _textures(), 'signature': 'c2ln'});
      }
    });

    test('should ask nobody for the address of another site', () async {
      for (final String text in <String>['', 'https://example.com/01a9991d', 'abc', '../v2/keys']) {
        await expectLater(lookup(answer).mineSkin(text), fails('This is not a MineSkin link or id.'));
      }
      expect(asked, isEmpty);
    });

    test('should say that the skin does not exist', () => expectLater(lookup(const SkinTextureRefused(404)).mineSkin('01a9991d'), fails('MineSkin has no skin with this id.')));
  });
}
