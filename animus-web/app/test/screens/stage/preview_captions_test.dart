import 'dart:typed_data';

import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:block_stage/block_stage.dart' show Drawn, DrawnKind, Figure, StageThing;
import 'package:test/test.dart';

import '../../live_session_test.dart' show MiniServer;
import '../../support/live_page.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';
import 'stage_page.dart';

const JsonMap _bakery = <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:bakery', 'title': 'Bakery', 'pages': <Object?>[]};
const JsonMap _menu = <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:hub', 'components': <Object?>[]};

void main() {
  late DrawnStages drawn;
  setUp(() => drawn = DrawnStages());

  Future<TestPage> openNpc(JsonMap more, {JsonMap files = const <String, Object?>{}, bool advanced = false}) => TestPage.open(
        files: filesOf(<String, Object?>{'npcs/town/guard.json': npcOf('guard', 'Guard', more: <String, Object?>{'group': 'town', ...more}), ...files}),
        at: '/npc/town%2Fguard',
        advanced: advanced,
        slots: drawn.slots,
      );

  /// The words of the box under the stage that says what a click does.
  String clicks(TestPage page) => page.driver.role('group', 'On click').words;

  for (final (String name, double width, bool advanced) in pages) {
    for (final (String town, String at, String label) in <(String, String, String)>[
      ('npc_preview', '/npc/players%2Fmerchant', 'Preview of The Very Long Named Merchant'),
      ('npc_preview', '/npc/animals%2Fdragon', 'Preview of Ender'),
      ('preview_look', '/npc/harbor%2Fgiant', 'Preview of Baker'),
      ('gui_editors', '/menu/town:hub', 'Preview of'),
      ('gui_editors', '/hologram/town:welcome', 'Preview of'),
    ]) {
      test('$at shows its figure at $name', () async {
        final TestPage page = await TestPage.open(files: townOf(town), at: at, width: width, advanced: advanced, slots: drawn.slots);
        if (width < 760) {
          page.driver.tab('Preview').tap();
          await page.settle();
        }
        page.driver.role('img', RegExp(label)).mustExist();
        expect(drawn.stage(label).frame.stage.things, isNotEmpty);
        page.driver.mustBeSound();
        await page.close();
      });
    }
  }

  group('On click', () {
    test('Names who answers, and who never gets the click', () async {
      final TestPage page = await openNpc(<String, Object?>{
        'modules': <String, Object?>{
          'animus:shop': <String, Object?>{'shop': 'town:bakery', 'openOn': 'both'},
          'animus:gui': <String, Object?>{'open': <String, Object?>{'kind': 'menu', 'id': 'town:hub'}},
        },
      }, files: const <String, Object?>{'shops/town/bakery.json': _bakery, 'gui/menus/town/hub.json': _menu});
      expect(clicks(page), allOf(contains('Right Bakery'), contains('The GUI never gets it'), contains('Left Bakery')));
      page.driver.mustBeSound();
      await page.close();
    });

    test('Marks a shop that the workspace does not have', () async {
      final TestPage page = await openNpc(<String, Object?>{
        'modules': <String, Object?>{
          'animus:shop': <String, Object?>{'shop': 'town:bakery'},
        },
      });
      expect(clicks(page), allOf(contains('Right Bakery'), contains('Bakery is not in this workspace')));
      page.driver.mustBeSound();
      await page.close();
    });

    test('Says nothing for a click that nothing answers', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      expect(clicks(page), allOf(contains('Right Nothing'), contains('Left Nothing')));
      await page.close();
    });

    test('Folds to one line where the dock is low', () async {
      final TestPage page = await openNpc(const <String, Object?>{});
      page.driver.place('npc-preview', const BoxArea(1100, 100, 340, 200));
      await page.settle();
      page.driver.text('Nothing').mustBeGone();
      await page.press('On click');
      page.driver.text('Nothing').mustExist();
      page.driver.place('npc-preview', const BoxArea(1100, 100, 340, 600));
      await page.settle();
      page.driver.role('group', 'On click').mustExist();
      page.driver.mustBeSound();
      await page.close();
    });

    test('A redirect takes every click', () async {
      final JsonMap baker = npcOf('baker', 'Baker', more: const <String, Object?>{'group': 'town'});
      final TestPage page = await openNpc(<String, Object?>{'clickRedirect': baker['uuid']}, files: <String, Object?>{'npcs/town/baker.json': baker});
      expect(clicks(page), contains('Any click Goes to Baker'));
      await page.close();
    });
  });

  group('Layers', () {
    test('The time of day holds for the next file too', () async {
      final TestPage page = await openNpc(const <String, Object?>{}, files: <String, Object?>{
        'npcs/town/baker.json': npcOf('baker', 'Baker', more: const <String, Object?>{'group': 'town'}),
      });
      page.driver.button('Reset view').mustExist();
      expect(drawn.stage('Preview of Guard').dayTime, 6000);
      await page.openMenu('More for the view');
      await page.pick('Time of day');
      await page.pick('Night');
      expect(drawn.stage('Preview of Guard').dayTime, 18000);
      page.driver.run(() => page.editor.actions.openAt(DocumentKind.npc, 'town/baker', r'$'));
      await page.settle();
      expect(drawn.stage('Preview of Baker').dayTime, 18000);
      page.driver.mustBeSound();
      await page.close();
    });

    test('A body that no server shows says so', () async {
      final TestPage page = await openNpc(const <String, Object?>{'type': 'minecraft:no_such_body'});
      page.driver.text('Not shown in game').mustExist();
      await page.close();
    });
  });

  group('Animations', () {
    test('An NPC with a rig plays them under the stage', () async {
      final TestPage page = await TestPage.open(
        files: <String, Uint8List>{
          ...townOf('rig_editor'),
          ...filesOf(<String, Object?>{'npcs/town/guard.json': npcOf('guard', 'Guard', more: const <String, Object?>{'group': 'town', 'rig': <String, Object?>{'id': 'town:golem'}})}),
        },
        at: '/npc/town%2Fguard',
        slots: drawn.slots,
      );
      page.driver.button('Play').mustBeGone();
      await page.choose('Animation', 'walk');
      StageThing rig() => drawn.stage('Preview of Guard').frame.stage.things.firstWhere((StageThing each) => each.key.startsWith('npc/rig'));
      final StageThing rest = rig();
      await page.press('Play');
      page.driver.button('Pause').mustExist();
      expect(rig(), isNot(same(rest)));
      await page.press('Pause');
      page.driver.mustBeSound();
      await page.close();
    });
  });

  group('Trait groups', () {
    test('One is shown on an NPC that wears it, and another can be picked', () async {
      final TestPage page = await TestPage.open(
        files: filesOf(<String, Object?>{
          'groups/crew.json': <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'crew', 'values': <String, Object?>{'glowing': true}},
          for (final String name in <String>['Anna', 'Bert'])
            'npcs/town/${name.toLowerCase()}.json': npcOf(name.toLowerCase(), name, more: const <String, Object?>{'group': 'town', 'groups': <String>['crew']}),
        }),
        at: '/group/crew',
        slots: drawn.slots,
      );
      expect((drawn.stage('Preview of Anna').stage['npc']! as Figure).glow, isNotNull);
      await page.choose('Shown on', 'Bert');
      expect((drawn.stage('Preview of Bert').stage['npc']! as Figure).glow, isNotNull);
      page.driver.mustBeSound();
      await page.close();
    });
  });

  group('Nearby', () {
    test('Counts the others, lists them, and a press on one offers to open it', () async {
      final LivePage live = await LivePage.open(
        at: '/npc/town%2Fguard',
        fill: (MiniServer server) => server
          ..put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Guard'))
          ..put(DocumentKind.npc, 'town/baker', npcJson('baker', 'Baker', x: -1.5))
          ..put(DocumentKind.npc, 'town/smith', npcJson('smith', 'Smith', x: 9.5))
          ..put(DocumentKind.npc, 'town/hermit', npcJson('hermit', 'Hermit', x: 90.5)),
        slots: drawn.slots,
      );
      final TestPage page = live.page;
      await drawn.measure(page, 'Preview of Guard');
      await page.press('2 nearby');
      page.driver.dialog('2 nearby').button('Smith 9 blocks').mustExist();
      page.driver.press('Escape');
      await page.settle();

      await page.openMenu('More for the view');
      await page.pick('Radius');
      await page.pick('8 blocks');
      await page.press('1 nearby');
      page.driver.press('Escape');
      await page.settle();

      // Some place of the picture is the body of the baker.
      final StageView view = drawn.view('Preview of Guard');
      for (double x = 10; x < 800 && !page.driver.role('group', 'Baker').exists; x += 5) {
        page.driver.run(() => view.onPick!(StagePoint(x, 300)));
      }
      page.driver.role('group', 'Baker').button('Open').tap();
      await page.settle();
      expect(page.address, '/npc/town%2Fbaker');
      page.driver.mustBeSound();
      await live.close();
    });
  });

  group('States', () {
    test('A site without the models says so and tries again', () async {
      final TestPage page = await TestPage.open(files: townOf('npc_preview'), at: '/npc/players%2Fhero', hostOf: (String address, WorkspaceRecords records) => MemoryHost(address: address, records: records));
      page.driver.run(() => page.editor.models.load().ignore());
      await page.settle();
      page.driver.text('The 3D models are missing from this site').mustExist();
      final int asked = page.host.files.asked.length;
      await page.press('Retry');
      expect(page.host.files.asked.length, greaterThan(asked));
      page.driver.mustBeSound();
      await page.close();
    });

    test('A browser without 3D shows the face, and a lost view comes back', () async {
      final TestPage page = await TestPage.open(files: townOf('npc_preview'), at: '/npc/players%2Fhero', slots: drawn.slots);
      final StageController stage = drawn.stage('Preview of Hero');
      page.driver.run(() => stage.fault = StageFault.noWebGl);
      page.driver.text('This browser cannot draw 3D').mustExist();
      page.driver.button('Reset view').mustBeGone();
      page.driver.run(() => stage.fault = StageFault.lost);
      final int starts = stage.starts;
      await page.press('Show again');
      expect(stage.starts, starts + 1);
      page.driver.mustBeSound();
      await page.close();
    });
  });

  group('A route in 3D', () {
    Future<StageController> routeOf(TestPage page) async {
      page.driver.tab('3D').tap();
      await page.settle();
      await drawn.measure(page, 'Route in 3D');
      return drawn.stage('Route in 3D');
    }

    JsonMap square(int side) => <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': 'square',
      'order': 'sequence',
      'points': <JsonMap>[
        for (final (int x, int z) in <(int, int)>[(0, 0), (side, 0), (side, side), (0, side), (side ~/ 2, side ~/ 2)]) <String, Object?>{'x': x, 'y': 64, 'z': z},
      ],
    };

    List<Drawn> numbers(StageController stage) => <Drawn>[
      for (final Drawn each in stage.frame.drawn)
        if (each.kind == DrawnKind.text && each.key.startsWith('numbers/')) each,
    ];

    for (final int side in const <int>[10, 90]) {
      test('Every point of one $side blocks wide shows its number, high enough to read', () async {
        final JsonMap walker = npcOf('guard', 'Guard', more: const <String, Object?>{
          'modules': <String, Object?>{
            'animus:navigation': <String, Object?>{'enabled': true, 'route': 'square'},
          },
        });
        final TestPage page = await TestPage.open(
          files: filesOf(<String, Object?>{'routes/square.json': square(side), 'npcs/guard.json': walker}),
          at: '/route/square',
          slots: drawn.slots,
        );
        final StageController stage = await routeOf(page);
        // A wide one follows the walker until that is turned off.
        if (side > 50) await page.press('Follow');
        expect(numbers(stage).map((Drawn each) => each.text), unorderedEquals(<String>['1', '2', '3', '4', '5']));
        for (final Drawn each in numbers(stage)) {
          expect(each.corners![2].y - each.corners![0].y, greaterThan(9), reason: 'number ${each.text}');
        }
        page.driver.mustBeSound();
        await page.close();
      });
    }

    test('Of points that lie on each other in the picture one shows its number', () async {
      final JsonMap route = <String, Object?>{
        ...square(90),
        'points': <JsonMap>[
          for (int at = 0; at < 40; at++) <String, Object?>{'x': 0, 'y': 64, 'z': at * .5},
          <String, Object?>{'x': 90, 'y': 64, 'z': 90},
        ],
      };
      final TestPage page = await TestPage.open(files: filesOf(<String, Object?>{'routes/square.json': route}), at: '/route/square', slots: drawn.slots);
      final List<Drawn> shown = numbers(await routeOf(page));
      expect(shown.length, allOf(greaterThan(2), lessThan(20)));
      for (final Drawn a in shown) {
        for (final Drawn b in shown) {
          if (identical(a, b)) continue;
          final double x = a.corners![0].x - b.corners![0].x, y = a.corners![0].y - b.corners![0].y;
          expect(x * x + y * y, greaterThan(80), reason: '${a.text} lies on ${b.text}');
        }
      }
      await page.close();
    });
  });

  group('Menus and holograms', () {
    test('A press on a part of a menu opens its settings', () async {
      final TestPage page = await TestPage.open(files: townOf('gui_editors'), at: '/menu/town:hub', slots: drawn.slots);
      await drawn.measure(page, 'Preview of');
      final StageView view = drawn.view('Preview of');
      bool found = false;
      for (double y = 20; y < 500 && !found; y += 10) {
        found = page.driver.run(() => view.onPoint!(StagePoint(400, y)));
        if (found) page.driver.run(() => view.onPick!(StagePoint(400, y)));
      }
      await page.settle();
      expect(found, isTrue);
      expect(page.driver.focused.name, isNotEmpty);
      page.driver.mustBeSound();
      await page.close();
    });
  });
}
