import 'package:animus_editor/host/slots.dart' show StagePoint;
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:block_stage/block_stage.dart' show Figure, ScreenPoint, StageThing, Vector3;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

void main() {
  late DrawnStages drawn;
  setUp(() => drawn = DrawnStages());

  Future<TestPage> openNpc(JsonMap more, {JsonMap files = const <String, Object?>{}}) => TestPage.open(
        files: filesOf(<String, Object?>{'npcs/town/guard.json': npcOf('guard', 'Guard', more: <String, Object?>{'group': 'town', ...more}), ...files}),
        at: '/npc/town%2Fguard',
        slots: drawn.slots,
      );

  StageController stage() => drawn.stage('Preview of Guard');
  bool has(String key) => stage().stage.things.any((StageThing each) => each.key == key);
  Vector3 placeOf(String key) => (stage().stage[key]! as Figure).place.translation;

  Future<void> pick(TestPage page, String item) async {
    await page.openMenu('More for the view');
    await page.pick(item);
    page.driver.press('Escape');
    await page.settle();
  }

  group('The player beside', () {
    test('Comes by itself for a dwarf and a giant, and goes on demand', () async {
      for (final (double scale, String tall) in const <(double, String)>[(0.25, '0.45 blocks'), (3, '5.4 blocks')]) {
        final TestPage page = await openNpc(<String, Object?>{'attributes': <String, Object?>{'minecraft:scale': scale}});
        expect(has('beside'), isTrue);
        page.driver.text(tall).mustExist();
        await pick(page, 'Player beside');
        expect(has('beside'), isFalse);
        page.driver.mustBeSound();
        await page.close();
      }
    });

    test('Is not there for a player until somebody asks', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      expect(has('beside'), isFalse);
      page.driver.text(RegExp('blocks')).mustBeGone();
      await pick(page, 'Player beside');
      expect(placeOf('beside').x - placeOf('npc').x, closeTo(1.2, 1e-9));
      await page.close();
    });
  });

  test('The hit box and the reach of a click show on demand', () async {
    final TestPage page = await openNpc(const <String, Object?>{});
    expect(has('marks/hit/box'), isFalse);
    await pick(page, 'Hit box');
    expect(has('marks/hit/box') && has('marks/hit/reach'), isTrue);
    await page.close();
  });

  test('An NPC that gives a quest has its mark', () async {
    final TestPage page = await openNpc(const <String, Object?>{}, files: const <String, Object?>{
      'quests/town/lost-ring.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:lost-ring', 'title': 'Lost ring', 'givers': <String>['guard'], 'stages': <Object?>[]},
    });
    expect(has('marks/quest'), isTrue);
    await page.close();
  });

  group('An NPC that rides another', () {
    test('Sits on it where that one is', () async {
      final TestPage page = await openNpc(<String, Object?>{
        'modules': <String, Object?>{
          'animus:mount': <String, Object?>{'vehicle': 'humpy'},
        },
      }, files: <String, Object?>{
        'npcs/town/humpy.json': npcOf('humpy', '&6Humpy', more: const <String, Object?>{
          'group': 'town',
          'type': 'minecraft:camel',
          'position': <String, Object?>{'world': 'world', 'x': 40.5, 'y': 70, 'z': 8.5, 'yaw': 90, 'pitch': 0},
        }),
      });
      page.driver.text('Rides Humpy').mustExist();
      expect(placeOf('npc') - placeOf('mount'), const Vector3(0, 2.375, 0));
      page.driver.role('slider', 'Facing').mustBeGone();
      page.driver.mustBeSound();
      await page.close();
    });

    test('Sits on a body like the entity that it looks for', () async {
      final TestPage page = await openNpc(const <String, Object?>{
        'modules': <String, Object?>{
          'animus:mount': <String, Object?>{'entity': 'minecraft:horse'},
        },
      });
      page.driver.text('Rides Horse').mustExist();
      expect(has('mount'), isTrue);
      await page.close();
    });
  });

  group('The handle of the facing', () {
    test('Turns the NPC while its place is open, in one step', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      await drawn.measure(page, 'Preview of Guard');
      final PageFind handle = page.driver.role('slider', 'Facing');
      handle.mustExist();
      final double before = stage().camera.eye.yaw;
      // From the ground before the figure to the ground at its side.
      final ScreenPoint from = stage().locate(placeOf('npc') + const Vector3(0, 0.02, 0.75))!, to = stage().locate(placeOf('npc') + const Vector3(-3, 0.02, 0))!;
      handle.drag(to.x - from.x, to.y - from.y);
      await page.settle();
      expect(asMap(asMap(page.editor.store.document(DocumentKind.npc, 'town/guard')!.json)['position'])['yaw'], closeTo(90, 2));
      expect(stage().camera.eye.yaw, before, reason: 'the view rests');
      page.driver.press('Control+z');
      await page.settle();
      expect(asMap(asMap(page.editor.store.document(DocumentKind.npc, 'town/guard')!.json)['position'])['yaw'], 0);
      page.driver.tab('Look').tap();
      await page.settle();
      handle.mustBeGone();
      expect(has('marks/facing'), isFalse);
      page.driver.mustBeSound();
      await page.close();
    });

    test('Turns with the arrow keys', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      await drawn.measure(page, 'Preview of Guard');
      page.driver.role('slider', 'Facing').focus();
      page.driver.press('ArrowRight');
      page.driver.press('Shift+ArrowRight');
      await page.settle();
      expect(asMap(asMap(page.editor.store.document(DocumentKind.npc, 'town/guard')!.json)['position'])['yaw'], 16);
      await page.close();
    });
  });

  group('The rings of its distances', () {
    const JsonMap looks = <String, Object?>{
      'modules': <String, Object?>{'animus:look-close': <String, Object?>{'enabled': true, 'range': 6}},
      'bossBar': <String, Object?>{},
    };
    double? range(TestPage page) => asDouble(asMap(asMap(asMap(page.editor.store.document(DocumentKind.npc, 'town/guard')!.json)['modules'])['animus:look-close'])['range']);

    test('Show on demand, and a drag changes the file in one step', () async {
      final TestPage page = await openNpc(looks);
      await drawn.measure(page, 'Preview of Guard');
      final PageFind handle = page.driver.role('slider', 'Look range');
      handle.mustBeGone();
      await pick(page, 'Range');
      expect(has('marks/Look range') && has('marks/Boss bar range'), isTrue);
      page.driver.text('Boss bar range 64').mustExist();
      // The block of the boss bar is there without a range in it.
      page.driver.role('slider', 'Boss bar range').mustExist();
      handle.drag(0, 30);
      await page.settle();
      expect(range(page), lessThan(6));
      page.driver.text('Look range ${range(page)}'.replaceFirst('.0', '')).mustExist();
      page.driver.press('Control+z');
      await page.settle();
      expect(range(page), 6);
      page.driver.mustBeSound();
      await page.close();
    });

    test('Have a handle in a narrow picture too', () async {
      final TestPage page = await openNpc(looks);
      await drawn.measure(page, 'Preview of Guard', width: 340, height: 720);
      await pick(page, 'Range');
      page.driver.role('slider', 'Look range').mustExist();
      page.driver.role('slider', 'Boss bar range').mustExist();
      await page.close();
    });

    test('Go with the arrow keys', () async {
      final TestPage page = await openNpc(looks);
      await drawn.measure(page, 'Preview of Guard');
      await pick(page, 'Range');
      page.driver.role('slider', 'Look range').focus();
      page.driver.press('ArrowRight');
      page.driver.press('Shift+ArrowRight');
      await page.settle();
      expect(range(page), 7.5);
      await page.close();
    });

    test('Show while their field has the focus', () async {
      final TestPage page = await openNpc(looks);
      await drawn.measure(page, 'Preview of Guard');
      page.driver.tab('Movement').tap();
      await page.settle();
      final PageFind field = page.driver.field('Range');
      field.focus();
      await page.settle();
      expect(has('marks/Look range'), isTrue);
      expect(has('marks/Boss bar range'), isFalse);
      page.driver.role('slider', 'Look range').mustExist();
      page.driver.tab('Movement').focus();
      await page.settle();
      expect(has('marks/Look range'), isFalse);
      await page.close();
    });
  });

  test('An item in its slot turns the view to where it is worn', () async {
    final TestPage page = await openNpc(const <String, Object?>{
      'equipment': <String, Object?>{
        'main_hand': <String, Object?>{'id': 'minecraft:iron_sword', 'count': 1},
        'chest': <String, Object?>{'id': 'minecraft:elytra', 'count': 1},
      },
    });
    page.driver.tab('Look').tap();
    await page.settle();
    expect(stage().camera.eye.yaw, closeTo(160, 1e-6));
    await page.press('Main hand, Iron sword');
    expect(stage().camera.eye.yaw, closeTo(225, 1e-6));
    await page.press('Head, empty');
    expect(stage().camera.eye.yaw, closeTo(225, 1e-6));
    await page.press('Chest, Elytra');
    expect(stage().camera.eye.yaw, closeTo(340, 1e-6));
    await page.close();
  });

  group('A click on the NPC', () {
    const JsonMap greeting = <String, Object?>{
      'behaviors/town/greet.json': <String, Object?>{
        'schemaVersion': 1,
        'revision': 1,
        'id': 'town:greet',
        'entry': 'main',
        'triggers': <Object?>[
          <String, Object?>{'id': 'click', 'event': 'interaction', 'action': 'interact', 'routine': 'main'},
        ],
        'routines': <String, Object?>{
          'main': <String, Object?>{
            'type': 'sequence',
            'steps': <Object?>[
              <String, Object?>{
                'type': 'action',
                'capability': 'animus:animate',
                'arguments': <String, Object?>{'animation': 'swing'},
              },
              <String, Object?>{
                'type': 'action',
                'capability': 'animus:say',
                'arguments': <String, Object?>{'text': 'Hello there', 'bubbleTicks': 60},
              },
              <String, Object?>{
                'type': 'action',
                'capability': 'animus:choices',
                'arguments': <String, Object?>{
                  'id': 'way',
                  'prompt': 'Do you know the way?',
                  'options': <Object?>[
                    <String, Object?>{'id': 'yes', 'text': 'Yes'},
                  ],
                },
              },
            ],
          },
        },
      },
    };

    ScreenPoint middle() => stage().locate(placeOf('npc') + const Vector3(0, 0.9, 0))!;
    void clickIt(TestPage page) => page.driver.run(() => drawn.view('Preview of Guard').onPick!(StagePoint(middle().x, middle().y)));
    bool points() => drawn.view('Preview of Guard').onPoint!(StagePoint(middle().x, middle().y));

    test('Does nothing where nobody answers', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      await drawn.measure(page, 'Preview of Guard');
      expect(points(), isFalse);
      clickIt(page);
      await page.settle();
      page.driver.role('group', 'Playback').mustBeGone();
      await page.close();
    });

    test('Plays what its behavior does, with the words and the answers', () async {
      final TestPage page = await openNpc(const <String, Object?>{
        'behaviors': <String>['town:greet'],
      }, files: greeting);
      await drawn.measure(page, 'Preview of Guard');
      page.driver.role('group', 'Playback').mustBeGone();
      expect(points(), isTrue);
      clickIt(page);
      await page.settle();
      page.driver.role('group', 'Playback').mustExist();
      page.driver.role('slider', RegExp('Time')).focus();
      page.driver.press('End');
      await page.settle();
      page.driver.text(RegExp('Hello there')).mustExist();
      page.driver.button('Yes').mustExist();
      page.driver.mustBeSound();
      await page.close();
    });

    test('Opens its shop and closes it with Escape', () async {
      final TestPage page = await openNpc(const <String, Object?>{
        'modules': <String, Object?>{
          'animus:shop': <String, Object?>{'shop': 'town:bakery'},
        },
      }, files: const <String, Object?>{
        'shops/town/bakery.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:bakery', 'title': 'Bakery', 'categories': <Object?>[]},
      });
      await drawn.measure(page, 'Preview of Guard');
      clickIt(page);
      await page.settle();
      page.driver.role('dialog', 'Window').mustExist();
      page.driver.mustBeSound();
      page.driver.role('dialog', 'Window').focus();
      page.driver.press('Escape');
      await page.settle();
      page.driver.role('dialog', 'Window').mustBeGone();
      await page.close();
    });

    test('Hits it with the second button until it falls', () async {
      final TestPage page = await openNpc(const <String, Object?>{
        'modules': <String, Object?>{
          'animus:health': <String, Object?>{'killable': true, 'maximumHealth': 1, 'showHealth': true, 'respawn': <String, Object?>{'delayTicks': 60}},
        },
      });
      await drawn.measure(page, 'Preview of Guard');
      clickIt(page);
      await page.settle();
      page.driver.role('group', 'Playback').mustBeGone();
      page.driver.run(() => drawn.view('Preview of Guard').onSecond!(StagePoint(middle().x, middle().y)));
      await page.settle();
      page.driver.role('group', 'Playback').mustExist();
      page.driver.text('Returns after 3 s').mustExist();
      page.driver.role('slider', 'Facing').mustBeGone();
      page.driver.role('slider', RegExp('Time')).focus();
      page.driver.press('End');
      await page.settle();
      page.driver.role('slider', 'Facing').mustExist();
      page.driver.mustBeSound();
      await page.close();
    });

    test('Puts the player on it, and off again', () async {
      final TestPage page = await openNpc(const <String, Object?>{
        'type': 'minecraft:horse',
        'modules': <String, Object?>{
          'animus:riding': <String, Object?>{'enabled': true},
        },
      });
      await drawn.measure(page, 'Preview of Guard');
      expect(has('beside'), isFalse);
      clickIt(page);
      await page.settle();
      expect(placeOf('beside').y, greaterThan(0.5));
      clickIt(page);
      await page.settle();
      expect(has('beside'), isFalse);
      await page.close();
    });
  });
}
