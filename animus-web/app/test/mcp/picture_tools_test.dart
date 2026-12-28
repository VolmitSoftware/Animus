import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/host/page_pictures.dart';
import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/logic/offline/new_documents.dart' show skinImagePath;
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:block_stage/block_stage.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../live_session_test.dart' show MiniServer;
import '../screens/stage/stage_page.dart' show filesOf, npcOf, townOf;
import '../screens/trade/town.dart';
import '../support/live_page.dart';
import '../support/memory_host.dart';
import '../support/page.dart';
import '../support/test_link.dart';
import '../support/test_pictures.dart';

const String _greeter = 'npcs/examples/greeter.json';
final String _skin = 'ab' * 32;

/// A grey picture of [side] pixels.
Future<Uint8List> _plain(int side) => MemoryHost().encodeImage(Pixels(side, side, Uint8List(side * side * 4)..fillRange(0, side * side * 4, 200)));

void main() {
  late TestPage page;

  TestPictures drawn() => page.host.pictures;

  /// What was drawn for [path].
  Future<(Json, DrawnStage)> stageOf(String path, [Json more = const <String, Object?>{}]) async {
    final Json answer = await page.call('render', <String, Object?>{'path': path, ...more});
    return (answer, drawn().stages.last);
  }

  Future<(Json, ScreenSheet)> windowOf(String path, [Json more = const <String, Object?>{}]) async {
    final Json answer = await page.call('render', <String, Object?>{'path': path, ...more});
    return (answer, drawn().screens.last.sheet);
  }

  group('a town', () {
    setUpAll(() async {
      final Uint8List skin = await _plain(64), torso = await _plain(2);
      page = await TestPage.open(
        at: '/npc/examples%2Fgreeter',
        files: <String, Uint8List>{
          ...townFiles(),
          ...townOf('rig_editor'),
          'npcs/town/torn.json': utf8.encode('{"name": '),
          skinImagePath(_skin): skin,
          'pack/assets/animus/textures/item/golem/torso.png': torso,
          ...filesOf(<String, Object?>{
            'npcs/town/wearer.json': npcOf('town/wearer', 'Wearer', more: <String, Object?>{'group': 'town', 'groups': <String>['crew']}),
            'groups/crew.json': <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'crew', 'values': <String, Object?>{'rig': <String, Object?>{'id': 'town:golem'}}},
            'npcs/town/tailor.json': npcOf('town/tailor', 'Tailor', more: <String, Object?>{'group': 'town', 'skin': _skin}),
            'skins/$_skin.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': _skin, 'textureRaw': '', 'textureSignature': ''},
            'pack/assets/animus/items/golem/torso.json': <String, Object?>{'model': <String, Object?>{'type': 'minecraft:model', 'model': 'animus:item/golem/torso'}},
            'pack/assets/animus/models/item/golem/torso.json': <String, Object?>{
              'textures': <String, Object?>{'0': 'animus:item/golem/torso'},
              'elements': <Object?>[
                <String, Object?>{
                  'from': <int>[0, 0, 0],
                  'to': <int>[16, 16, 16],
                  'faces': <String, Object?>{'north': <String, Object?>{'uv': <int>[0, 0, 16, 16], 'texture': '#0'}},
                },
              ],
            },
            'groups/nobody.json': <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'nobody', 'values': <String, Object?>{'type': 'minecraft:pig'}},
            'routes/round.json': <String, Object?>{
              'schemaVersion': 1,
              'revision': 1,
              'points': <Object?>[<String, Object?>{'x': 100, 'y': 70, 'z': 5}, <String, Object?>{'x': 108, 'y': 66, 'z': 9}],
            },
            'routes/empty.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'points': <Object?>[]},
          }),
        },
      );
      await page.allow(Access.read);
    });

    tearDownAll(() => page.close());

    test('should take what shows on the page', () async {
      expect(await page.refusal('viewport'), startsWith('No stage, window or map shows.'));
      drawn().onPage = PagePicture(TestPictures.png, 640, 360, missing: const <String>{'entity/pig/pig'});
      final Json seen = await page.call('viewport');
      expect(seen, allOf(containsPair('png', base64Encode(TestPictures.png)), containsPair('width', 640), containsPair('height', 360), containsPair('file', _greeter)));
      expect(seen['notes'], <String>['Texture entity/pig/pig did not arrive in time.']);
    });

    test('should draw an NPC and leave the page as it is', () async {
      final Json before = await page.call('views');
      final (Json answer, DrawnStage stage) = await stageOf(_greeter);
      expect(answer, allOf(containsPair('path', _greeter), containsPair('width', 960), containsPair('height', 720), containsPair('png', base64Encode(TestPictures.png))));
      expect(answer['skin'], startsWith('none, so players see the default skin'));
      expect(stage.things.keys, containsAll(<String>['npc', 'npc/name']));
      expect(stage.dayTime, 6000);
      expect(await page.call('views'), before);
    });

    test('should look from where it is told', () async {
      final (_, DrawnStage front) = await stageOf(_greeter);
      final (_, DrawnStage other) = await stageOf(_greeter, <String, Object?>{'turn': 90, 'tilt': 40, 'zoom': 2, 'time': 18000, 'width': 400, 'height': 400});
      expect((other.eye.yaw - front.eye.yaw) % 360, closeTo(90, .01));
      expect(other.eye.pitch, closeTo(40, .01));
      expect(other.dayTime, 18000);
      final (_, DrawnStage same) = await stageOf(_greeter, <String, Object?>{'turn': 90, 'tilt': 40, 'width': 400, 'height': 400});
      const Vector3 middle = Vector3(0, 1, 0);
      expect((other.eye.place - middle).length, lessThan((same.eye.place - middle).length * .8));
    });

    test('should put a player beside it', () async {
      final (_, DrawnStage alone) = await stageOf(_greeter);
      final (_, DrawnStage both) = await stageOf(_greeter, <String, Object?>{'player': true});
      expect(alone.things.keys, isNot(contains('beside')));
      expect(both.things.keys, contains('beside'));
    });

    test('should draw a rig in an animation at a tick', () async {
      final (Json rest, DrawnStage still) = await stageOf('rigs/town/golem.json');
      expect(rest['animations'], contains('town:golem/walk'));
      final (Json walks, DrawnStage early) = await stageOf('rigs/town/golem.json', <String, Object?>{'animation': 'town:golem/walk', 'tick': 5});
      expect(walks, allOf(containsPair('animation', 'town:golem/walk'), containsPair('tick', 5), isNot(contains('skin'))));
      final (Json own, DrawnStage late) = await stageOf('animations/town/golem/walk.json', <String, Object?>{'tick': 12});
      expect(own, containsPair('animation', 'town:golem/walk'));
      final List<String> poses = <String>[for (final DrawnStage each in <DrawnStage>[still, early, late]) _pose(each)];
      expect(poses.toSet(), hasLength(3));
      expect(await page.refusal('render', <String, Object?>{'path': 'rigs/town/golem.json', 'animation': 'town:golem/fly'}), startsWith('No animation town:golem/fly for this rig. There are town:golem/'));
    });

    test('should wait for skins and pictures of the workspace', () async {
      final (Json tailor, DrawnStage worn) = await stageOf('npcs/town/tailor.json');
      expect(tailor['skin'], startsWith('the PNG kept in this workspace'));
      expect(worn.textures.values.whereType<Pixels>().map((Pixels each) => each.width), contains(64));
      final (Json _, DrawnStage golem) = await stageOf('rigs/town/golem.json');
      expect(golem.textures['file:pack/assets/animus/textures/item/golem/torso.png']?.width, 2);
    });

    test('should draw a trait group on who wears it, or on a plain body', () async {
      final (Json worn, DrawnStage wearer) = await stageOf('groups/crew.json');
      expect(worn, containsPair('wornBy', 'npcs/town/wearer.json'));
      expect(wearer.things.keys, contains('npc/name'));
      final (Json alone, DrawnStage _) = await stageOf('groups/nobody.json');
      expect(alone, isNot(contains('wornBy')));
    });

    test('should draw a hologram, with a player or not', () async {
      final (Json _, DrawnStage with_) = await stageOf('gui/holograms/town/welcome.json');
      expect(with_.things.keys, containsAll(<String>['visit/text', 'player']));
      final (Json _, DrawnStage without) = await stageOf('gui/holograms/town/welcome.json', <String, Object?>{'player': false});
      expect(without.things.keys, isNot(contains('player')));
    });

    test('should draw a menu as its player sees it, or from beside', () async {
      final (Json _, DrawnStage own) = await stageOf('gui/menus/town/hub.json');
      expect(own.eye.place.y, closeTo(1.62, .01));
      expect(own.things.keys, isNot(contains('player')));
      final (Json _, DrawnStage beside) = await stageOf('gui/menus/town/hub.json', <String, Object?>{'turn': 40});
      expect(beside.things.keys, contains('player'));
      expect((beside.eye.place - own.eye.place).length, greaterThan(1));
    });

    test('should draw a route from above, with its lowest point on the ground', () async {
      final (Json _, DrawnStage stage) = await stageOf('routes/round.json');
      expect(stage.things.keys, containsAll(<String>['route/points', 'numbers/0', 'numbers/1']));
      expect((stage.things['numbers/1']! as WorldText).place.y, closeTo(.2, .01));
      expect(stage.eye.pitch, greaterThan(25));
      final List<ScreenPoint> ends = <ScreenPoint>[for (final String key in <String>['numbers/0', 'numbers/1']) stage.frame.locate((stage.things[key]! as WorldText).place)!];
      expect((ends.first.x + ends.last.x) / 2, closeTo(480, 60));
      expect((ends.first.y + ends.last.y) / 2, closeTo(360, 60));
      expect(await page.refusal('render', <String, Object?>{'path': 'routes/empty.json'}), 'routes/empty.json has no point with a place yet.');
    });

    test('should draw a chest GUI with the words of a slot', () async {
      final (Json answer, ScreenSheet plain) = await windowOf('gui/inventories/town/board.json');
      expect(answer, allOf(containsPair('width', 960), containsPair('height', 720)));
      expect(plain.tip, isNull);
      final int slot = plain.spots.firstWhere((ScreenSpot each) => each.label.isNotEmpty).id as int;
      final (Json _, ScreenSheet told) = await windowOf('gui/inventories/town/board.json', <String, Object?>{'slot': slot});
      expect(told.tip, isNotNull);
    });

    test('should draw a page and a mode of a shop', () async {
      final (Json first, ScreenSheet buys) = await windowOf('shops/town/market.json');
      expect(first, containsPair('title', startsWith('Market')));
      final (Json _, ScreenSheet sells) = await windowOf('shops/town/market.json', <String, Object?>{'mode': 'sell'});
      List<String> items(ScreenSheet sheet) => <String>[for (final ScreenMark mark in sheet.marks) if (mark is ItemMark) mark.item.key];
      expect(items(buys), contains('bread'));
      expect(items(sells), allOf(contains('wheat'), isNot(contains('bread'))));
      expect(await page.refusal('render', <String, Object?>{'path': 'shops/town/market.json', 'page': '9'}), matches(r'^No page 9\. There (is|are) \d+\.$'));
    });

    test('should say what cannot be drawn', () async {
      expect(await page.refusal('render', <String, Object?>{'path': 'behaviors/greeter/greeter.json'}), 'A behavior has no picture. animus_test tells what it does.');
      expect(await page.refusal('render', <String, Object?>{'path': 'packs/shop/pack.json'}), 'packs/shop/pack.json has no picture.');
      expect(await page.refusal('render', <String, Object?>{'path': 'npcs/town/torn.json'}), 'npcs/town/torn.json cannot be drawn before its text is valid JSON.');
      expect(await page.refusal('render', <String, Object?>{'path': _greeter, 'slot': 3}), 'slot is for shops and chest GUIs.');
      expect(await page.refusal('render', <String, Object?>{'path': 'shops/town/market.json', 'turn': 3}), 'turn is not for shops and chest GUIs.');
      drawn().draws = false;
      addTearDown(() => drawn().draws = true);
      expect(await page.refusal('render', <String, Object?>{'path': _greeter}), 'This browser cannot draw 3D. Ask the person to turn on hardware acceleration.');
    });

    test('should name what did not arrive', () async {
      drawn().missing = const <String>{'entity/pig/pig'};
      addTearDown(() => drawn().missing = const <String>{});
      final (Json answer, DrawnStage _) = await stageOf(_greeter);
      expect(answer['notes'], contains('Texture entity/pig/pig did not arrive in time.'));
    });
  });

  test('should read what an NPC wears, and ask the server for no skin', () async {
    final LivePage live = await LivePage.open(
      at: '/npc/town%2Fbaker',
      fill: (MiniServer server) => server
        ..put(DocumentKind.npc, 'town/baker', npcJson('baker', 'Baker'))
        ..put(DocumentKind.npc, 'town/guard', <String, Object?>{
          ...npcJson('guard', 'Notch'),
          'groups': <String>['crew'],
          'modules': <String, Object?>{'animus:skin': <String, Object?>{'fromName': true}},
        })
        ..put(DocumentKind.group, 'crew', <String, Object?>{'schemaVersion': 2, 'id': 'crew', 'values': <String, Object?>{'glowing': true}}),
    );
    page = live.page;
    addTearDown(live.close);
    await page.allow(Access.read);
    live.network.sent.clear();
    final (Json answer, DrawnStage stage) = await stageOf('npcs/town/guard.json');
    expect(stage.things.keys, contains('npc'));
    expect(page.editor.store.document(DocumentKind.group, 'crew'), isNotNull);
    expect(answer['notes'], contains('The skin of the account Notch is only in the preview of the editor.'));
    expect(<String>{for (final (ConnectionPath _, ApiRequest request) in live.network.sent) request.method}, isNot(contains('POST')));
  });
}

/// Where the parts of the rig on [stage] are.
String _pose(DrawnStage stage) => <String>[
      for (final StageThing each in stage.things.values)
        if (each is Figure) for (final FigurePart part in each.parts) '${part.name} ${(each.place * part.matrix).storage}',
    ].join('\n');
