import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/skin_edits.dart';
import 'package:animus_editor/logic/offline/new_documents.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../../support/fake_transport.dart';
import '../../support/live_page.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';
import 'cast.dart';

/// A picture of one color.
Future<Uint8List> _png(int red, int green, int blue, {int width = 64, int height = 64}) => MemoryHost().encodeImage(Pixels(
      width,
      height,
      Uint8List.fromList(<int>[
        for (int at = 0; at < width * height; at++) ...<int>[red, green, blue, 255],
      ]),
    ));

void main() {
  late TestPage page;
  late Uint8List redPng, bluePng;
  late ({String id, String source}) red, blue, plain;

  setUpAll(() async {
    redPng = await _png(200, 0, 0);
    bluePng = await _png(0, 0, 200);
    red = newSkin(slim: false, image: redPng, label: 'Red');
    blue = newSkin(slim: true, image: bluePng, label: 'Blue');
    plain = newSkin(slim: false, image: redPng);
  });

  tearDown(() => page.close());

  Map<String, Uint8List> town({String? worn, String? other}) => <String, Uint8List>{
        ...filesOf(<String, Object?>{
          'npcs/town/guard.json': npcOf('guard', more: <String, Object?>{'skin': ?worn}),
          'npcs/town/baker.json': npcOf('baker', more: <String, Object?>{'skin': ?other}),
        }),
        for (final ({String id, String source}) each in <({String id, String source})>[red, blue, plain]) newDocumentPath(DocumentKind.skin, each.id): utf8.encode(each.source),
        skinImagePath(red.id): redPng,
        skinImagePath(blue.id): bluePng,
        skinImagePath(plain.id): redPng,
      };

  Future<void> guard({String? worn, String? other, double width = 1440}) async => page = await TestPage.open(files: town(worn: worn, other: other), at: '/npc/town%2Fguard?tab=basics', width: width);

  Future<void> skin(String id, {String? worn, String? other, double width = 1440}) async => page = await TestPage.open(files: town(worn: worn, other: other), at: '/skin/$id?tab=skin', width: width);

  bool? slimOf(String skin) => skinInfoOf(page.editor.store.document(DocumentKind.skin, skin)!)?.slim;
  JsonMap skinOf(String npc) => asMap(page.json(DocumentKind.skin, '${page.npc(npc)['skin']}'));
  PageFind chooser() => page.driver.dialog('Choose a skin');

  Future<void> choose(String name) async {
    chooser().button(RegExp('^$name')).tap();
    await page.settle();
    chooser().button('Wear').tap();
    await page.settle();
  }

  group('The chooser', () {
    test('should give a saved skin, and take it off again', () async {
      await guard(worn: red.id);
      page.driver.role('group', 'Skin').text('Red').mustExist();
      await page.press('Change the skin');
      chooser().button(RegExp('^Red.*Worn now')).mustExist();
      await choose('Blue');
      chooser().mustBeGone();
      expect(page.guard['skin'], blue.id);
      await page.press('Take the skin off');
      expect(page.guard.containsKey('skin'), isFalse);
      page.driver.role('group', 'Skin').text(RegExp('^Default: ')).mustExist();
      await page.undo();
      await page.undo();
      expect(page.guard['skin'], red.id);
    });

    test('should be used by keyboard alone', () async {
      await guard();
      await page.press('Change the skin');
      page.driver.focused.edit('blu');
      await page.settle();
      page.driver.focused.press('Enter');
      await page.settle();
      expect(page.guard['skin'], blue.id);
      await page.press('Change the skin');
      page.driver.focused.press('ArrowDown');
      await page.settle();
      page.driver.focused.press('Escape');
      await page.settle();
      chooser().mustBeGone();
      expect(page.guard['skin'], blue.id, reason: 'only Enter or Wear takes a skin');
    });

    test('should make a skin of a built-in one, in one step', () async {
      await guard();
      final Set<String> before = page.skinIds;
      await page.press('Change the skin');
      chooser().role('radio', 'Built-in').tap();
      await page.settle();
      await choose('Guard');
      await page.waitFor(() => page.guard['skin'] != null);
      expect(skinOf('town/guard')['label'], 'Guard');
      expect(page.skinIds.difference(before), <Object?>{page.guard['skin']});
      await page.undo();
      expect(page.guard.containsKey('skin'), isFalse);
      expect(page.skinIds, before);
    });

    test('should wear a picture from this computer', () async {
      await guard();
      await page.press('Change the skin');
      page.driver.desk.picks.add(<PageFile>[PageFile.memory('knight.png', await _png(0, 200, 0))]);
      chooser().button('Upload PNG').tap();
      await page.settle();
      chooser().button(RegExp('^knight.png.*Uploaded')).mustExist();
      expect(page.guard.containsKey('skin'), isFalse, reason: 'it is only on the figure');
      chooser().button('Wear').tap();
      await page.settle();
      expect(skinOf('town/guard')['label'], 'knight');
      expect(page.editor.store.workspace!.resources.keys, contains(skinImagePath('${page.guard['skin']}')));
    });

    test('should give a picture and a built-in skin the arms that were picked', () async {
      await guard(worn: red.id);
      await page.press('Change the skin');
      expect(chooser().role('radio', 'Slim').isDisabled, isTrue, reason: 'a saved skin has its own');
      chooser().role('radio', 'Built-in').tap();
      await page.settle();
      chooser().button(RegExp('^Guard')).tap();
      chooser().role('radio', 'Slim').tap();
      await page.settle();
      page.driver.role('group', 'Preview of Guard').mustExist();
      chooser().button('Wear').tap();
      await page.waitFor(() => page.guard['skin'] != red.id);
      expect(slimOf('${page.guard['skin']}'), isTrue);

      final Set<String> before = page.skinIds;
      await page.go('/new/skin');
      page.driver.desk.picks.add(<PageFile>[PageFile.memory('alex.png', await _png(0, 200, 0))]);
      await page.press('Upload PNG');
      page.driver.dialog('New skin').role('radio', 'Slim').tap();
      await page.settle();
      page.driver.role('group', 'Preview of alex.png').mustExist();
      page.driver.dialog('New skin').button('Add').tap();
      await page.waitFor(() => page.skinIds.length > before.length);
      expect(slimOf(page.skinIds.difference(before).single), isTrue);
    });

    test('should say why a picture is no skin', () async {
      await guard();
      await page.press('Change the skin');
      page.driver.desk.picks.add(<PageFile>[PageFile.memory('photo.png', await _png(0, 0, 0, width: 20, height: 10))]);
      chooser().button('Upload PNG').tap();
      await page.settle();
      chooser().role('alert').text(RegExp('64')).mustExist();
      chooser().button(RegExp('^photo.png')).mustBeGone();
    });

    test('should read a picture from an address', () async {
      await guard();
      await page.press('Change the skin');
      page.host.skins[Uri.parse('https://skins.example/captain.png')] = await _png(9, 9, 9);
      await page.typeIn('PNG address', 'https://skins.example/none.png', enter: false);
      await page.press('Load, PNG address');
      chooser().role('alert').mustExist();
      await page.typeIn('PNG address', 'https://skins.example/captain.png');
      chooser().role('alert').mustBeGone();
      chooser().button(RegExp('^captain.png')).mustExist();
      chooser().button('Wear').tap();
      await page.settle();
      expect(skinOf('town/guard')['label'], 'captain');
    });

    test('should take the id of a skin that only the server has', () async {
      await guard();
      await page.press('Change the skin');
      await page.typeIn('Skin id', 'abc', enter: false);
      page.driver.text(RegExp('^A skin id has 64 characters')).mustExist();
      expect(page.driver.button('Wear, Skin id').isDisabled, isTrue);
      await page.typeIn('Skin id', 'A' * 64);
      expect(page.guard['skin'], 'a' * 64);
    });

    /// What the services answer for the account Notch and the skin 01a9991d.
    void answers() {
      final String textures = base64Encode(utf8.encode(jsonEncode(<String, Object?>{
        'textures': <String, Object?>{
          'SKIN': <String, Object?>{'url': 'http://textures.minecraft.net/texture/abc'},
        },
      })));
      final JsonMap signed = <String, Object?>{'name': 'textures', 'value': textures, 'signature': 'c2ln'};
      page.host.skins.addAll(<Uri, Uint8List>{
        Uri.parse('https://playerdb.co/api/player/minecraft/notch'): utf8.encode(jsonEncode(<String, Object?>{
          'data': <String, Object?>{
            'player': <String, Object?>{
              'username': 'Notch',
              'properties': <Object?>[signed],
            },
          },
        })),
        Uri.parse('https://api.mineskin.org/v2/skins/01a9991d'): utf8.encode(jsonEncode(<String, Object?>{
          'skin': <String, Object?>{
            'texture': <String, Object?>{'data': signed},
          },
        })),
      });
    }

    test('should wear the skin of a player without a server', () async {
      await guard();
      answers();
      await page.press('Change the skin');
      await page.typeIn('Player name', 'notch');
      expect(skinOf('town/guard')['player'], 'Notch');
      expect(skinOf('town/guard')['signature'], 'c2ln');
    });

    test('should wear the skin of a MineSkin link without a server', () async {
      await guard();
      answers();
      await page.press('Change the skin');
      await page.typeIn('MineSkin', 'https://minesk.in/01a9991d');
      expect(skinOf('town/guard')['signature'], 'c2ln');
    });

    test('should say that nobody has the name, and change nothing', () async {
      await guard();
      await page.press('Change the skin');
      await page.typeIn('Player name', 'nobody');
      chooser().role('alert').text('No Minecraft account called "nobody" was found.').mustExist();
      expect(page.guard.containsKey('skin'), isFalse);
    });

    test('should fit a phone', () async {
      await guard(width: 390);
      await page.press('Change the skin');
      page.driver.mustBeSound();
      await choose('Red');
      expect(page.guard['skin'], red.id);
    });
  });

  group('On a paired server', () {
    late LivePage live;
    late JsonMap answer;

    /// What the server hands back for [source], as the real one names it.
    JsonMap signed(JsonMap source) => <String, Object?>{'id': sha256.convert(utf8.encode(prettyJson(source))).toString(), 'source': source};

    Future<void> pair() async {
      live = await LivePage.open(at: '/npc/town%2Fguard', features: const <String, Object?>{'skins.find': <String, Object?>{'available': true}});
      page = live.page;
      final FakeHandler known = live.network.handler;
      live.network.handler = (ApiRequest request) async => request.path.startsWith('/v1/skins/sign') ? ApiResponse(request.method == 'POST' ? 202 : 200, request.method == 'POST' ? <String, Object?>{'job': 'd' * 32, 'state': 'signing'} : <String, Object?>{'job': 'd' * 32, ...answer}) : await known(request);
    }

    test('should sign a picture before it is worn', () async {
      answer = <String, Object?>{'state': 'signed', 'skin': signed(<String, Object?>{'textureRaw': 'e30=', 'signature': 'c2ln', 'label': 'knight'})};
      await pair();
      await page.press('Change the skin');
      page.driver.desk.picks.add(<PageFile>[PageFile.memory('knight.png', redPng)]);
      chooser().button('Upload PNG').tap();
      await page.settle();
      chooser().button('Wear').tap();
      await page.settle(const Duration(milliseconds: 80));
      chooser().role('status').text(RegExp('^Signing')).mustExist();
      await page.waitFor(() => page.guard['skin'] != null);
      expect(skinOf('town/guard')['signature'], 'c2ln');
      final Object? sent = live.network.sent.firstWhere(((ConnectionPath, ApiRequest) each) => each.$2.path == '/v1/skins/sign').$2.body;
      expect(asMap(sent), <String, Object?>{'image': base64Encode(redPng), 'slim': false, 'label': 'knight'});
    });

    test('should say why MineSkin refused, and change nothing', () async {
      answer = <String, Object?>{'state': 'failed', 'message': 'MineSkin is busy'};
      await pair();
      await page.press('Change the skin');
      await page.typeIn('Player name', 'Notch');
      await page.waitFor(() => page.driver.role('alert').exists);
      chooser().role('alert').text('MineSkin is busy').mustExist();
      expect(page.guard.containsKey('skin'), isFalse);
    });

    test('should go on when the chooser is left', () async {
      answer = <String, Object?>{'state': 'signed', 'skin': signed(<String, Object?>{'textureRaw': 'e30=', 'signature': 'c2ln', 'label': 'Notch', 'player': 'Notch'})};
      await pair();
      await page.press('Change the skin');
      chooser().field('Player name')
        ..edit('Notch')
        ..press('Enter');
      await page.settle(const Duration(milliseconds: 80));
      await page.press('Continue in background');
      chooser().mustBeGone();
      await page.waitFor(() => page.guard['skin'] != null);
      await page.settle();
      expect(skinOf('town/guard')['player'], 'Notch');
      page.driver.text('Guard wears a new skin').mustExist();
    });
  });

  test('should give thin arms to one NPC alone', () async {
    await guard(worn: red.id, other: red.id);
    await page.group('Skin options');
    page.driver.role('radiogroup', 'Arms').role('radio', 'Slim').tap();
    await page.settle();
    expect(page.guard['skin'], isNot(red.id));
    expect(page.npc('town/baker')['skin'], red.id);
    expect(page.skinIds, contains(red.id));
    await page.undo();
    expect(page.guard['skin'], red.id);
  });

  group('The page of a skin', () {
    test('should be called by who wears it until it has a label, which moves them along', () async {
      await skin(plain.id, worn: plain.id, other: plain.id);
      page.driver.role('heading', RegExp('^Worn by ')).first.mustExist();
      await page.typeIn('Label', 'Town watch');
      final String now = '${page.guard['skin']}';
      expect(now, isNot(plain.id));
      expect(page.npc('town/baker')['skin'], now);
      expect(page.skinIds, isNot(contains(plain.id)));
      expect(page.address, startsWith('/skin/$now'));
      page.driver.role('heading', 'Town watch').mustExist();
      expect(page.editor.store.workspace!.resources.keys, contains(skinImagePath(now)));
      await page.undo();
      expect(page.guard['skin'], plain.id);
    });

    test('should change the arms of everyone who wears it', () async {
      await skin(red.id, worn: red.id, other: red.id);
      page.driver.role('radiogroup', 'Arms').role('radio', 'Slim').tap();
      await page.settle();
      expect(page.guard['skin'], isNot(red.id));
      expect(page.npc('town/baker')['skin'], page.guard['skin']);
      page.driver.text('Changed the arms of 2 NPCs').mustExist();
    });

    test('should refuse a label that the server would not take', () async {
      await skin(red.id);
      await page.typeIn('Label', 'x' * 65);
      page.driver.text('At most 64 letters, this has 65').mustExist();
      expect(page.skinIds, contains(red.id));
    });

    test('should lead to those who wear it', () async {
      await skin(red.id, worn: red.id);
      page.driver.role('group', 'Worn by').link(RegExp('^Guard')).tap();
      await page.settle();
      expect(page.address, startsWith('/npc/town%2Fguard'));
    });

    test('should fit a phone', () async {
      await skin(red.id, worn: red.id, width: 390);
      page.driver.field('Label').mustExist();
      page.driver.mustBeSound();
    });
  });
}
