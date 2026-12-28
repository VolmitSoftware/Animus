import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/town/town.dart';
import 'package:block_stage/block_stage.dart' show WalkInput;
import 'package:test/test.dart';

import '../../support/page.dart';
import '../stage/stage_page.dart';

JsonMap _step(String capability, JsonMap arguments) => <String, Object?>{'type': 'action', 'capability': 'animus:$capability', 'arguments': arguments};

JsonMap _npc(String id, String name, double x, {String world = 'world', JsonMap more = const <String, Object?>{}}) => npcOf(
  id,
  name,
  more: <String, Object?>{
    'spawned': true,
    'position': <String, Object?>{'world': world, 'x': x, 'y': 64, 'z': 0.5, 'yaw': 0, 'pitch': 0},
    ...more,
  },
);

final JsonMap _files = <String, Object?>{
  'npcs/guard.json': _npc(
    'guard',
    'Guard',
    0.5,
    more: const <String, Object?>{
      'behaviors': <Object?>['town:talk'],
    },
  ),
  'npcs/smith.json': _npc(
    'smith',
    'Smith',
    6.5,
    more: const <String, Object?>{
      'modules': <String, Object?>{
        'animus:gui': <String, Object?>{
          'open': <String, Object?>{'kind': 'inventory', 'id': 'town:chest'},
        },
      },
    },
  ),
  'npcs/farmer.json': _npc('farmer', 'Farmer', 20.5),
  'npcs/ghost.json': _npc(
    'ghost',
    'Ghost',
    3.5,
    world: 'world_nether',
    more: const <String, Object?>{
      'viewers': <String, Object?>{
        'mode': 'deny',
        'permissions': <Object?>['ghost.unseen'],
      },
    },
  ),
  'npcs/idle.json': npcOf('idle', 'Idle'),
  'behaviors/town/talk.json': <String, Object?>{
    'schemaVersion': 1,
    'revision': 1,
    'id': 'town:talk',
    'entry': 'main',
    'triggers': <Object?>[
      <String, Object?>{'id': 'click', 'event': 'interaction'},
      <String, Object?>{'id': 'yes', 'event': 'dialogue_choice', 'dialogue': 'ask', 'choice': 'yes', 'routine': 'yes'},
    ],
    'routines': <String, Object?>{
      'main': <String, Object?>{
        'type': 'sequence',
        'steps': <Object?>[
          _step('choices', const <String, Object?>{
            'id': 'ask',
            'prompt': 'Do you like bread?',
            'options': <Object?>[
              <String, Object?>{'id': 'yes', 'text': 'Yes'},
              <String, Object?>{'id': 'no', 'text': 'No'},
            ],
          }),
        ],
      },
      'yes': <String, Object?>{
        'type': 'sequence',
        'steps': <Object?>[
          _step('say', const <String, Object?>{'text': 'Here you are'}),
          _step('launch', const <String, Object?>{}),
        ],
      },
    },
  },
  'gui/inventories/town/chest.json': <String, Object?>{
    'schemaVersion': 1,
    'revision': 1,
    'id': 'town:chest',
    'title': 'Tools',
    'rows': 1,
    'icons': <Object?>[],
  },
};

void main() {
  late DrawnStages drawn;
  late TestPage page;

  setUp(() => drawn = DrawnStages());
  tearDown(() => page.close());

  Future<void> open({String at = '/town', double width = 1440, JsonMap? files}) async {
    page = await TestPage.open(files: filesOf(files ?? _files), at: at, width: width, slots: drawn.slots);
    await page.settle();
  }

  Town town() => Town.of(page.editor)!;

  /// A press on the one called [name], as the picture gives it.
  Future<void> meet(String name) async {
    page.driver.run(() => town().meets(town().run!.people.singleWhere((each) => each.name == name)));
    await page.settle();
  }

  test('should lead from the list of NPCs to the town and count who stands there', () async {
    await open(at: '');
    page.driver.link(RegExp('^Town')).tap();
    await page.settle();
    expect(page.address, '/town');
    page.driver.byId('cast-town').text('3').mustExist();
    expect(town().run!.people.map((each) => each.name), unorderedEquals(<String>['Guard', 'Smith', 'Farmer']));
    expect(page.driver.focused.id, 'town-stage-view');
    page.driver.mustBeSound();
  });

  test('should talk with whoever is pressed, and show his settings beside it', () async {
    await open(at: '/town?at=guard');
    expect(town().run!.feet.x, .5);
    await meet('Guard');
    page.driver.text('Do you like bread?').mustExist();
    page.driver.field(RegExp('^Name')).mustExist();
    page.driver.button('Yes').first.tap();
    await page.settle();
    page.driver.text('Here you are').mustExist();
    page.driver.tab('Chat').tap();
    await page.settle();
    page.driver.byId('town-chat').text('Do you like bread?').mustExist();
  });

  test('should press the one ahead with Enter, and not somebody far behind him', () async {
    await open(
      at: '/town?at=guard',
      files: <String, Object?>{
        ..._files,
        'npcs/baker.json': _npc(
          'baker',
          'Baker',
          .5,
          more: const <String, Object?>{
            'position': <String, Object?>{'world': 'world', 'x': .5, 'y': 64, 'z': -9.5, 'yaw': 0, 'pitch': 0},
          },
        ),
      },
    );
    page.driver.focused.press('Enter');
    await page.settle();
    expect(town().picked, 'guard');
    page.driver.text('Do you like bread?').mustExist();
  });

  test('should answer with a digit', () async {
    await open(at: '/town?at=guard');
    await meet('Guard');
    page.driver.focused.press('2');
    await page.settle();
    expect(town().run!.questions, isEmpty);
  });

  test('should change the town with an edit in the dock', () async {
    await open(at: '/town?at=guard');
    page.driver.field(RegExp('^Name')).edit('Watchman');
    page.driver.field(RegExp('^Name')).press('Enter');
    await page.settle();
    expect(asMap(page.json(DocumentKind.npc, 'guard'))['name'], 'Watchman');
    expect(town().run!.people.map((each) => each.name), contains('Watchman'));
  });

  test('should walk to somebody who is far away, and open what he has', () async {
    await open(at: '/town?at=guard');
    await meet('Smith');
    expect(town().run!.window, isNull);
    for (int second = 0; second < 12 && town().run!.window == null; second++) {
      page.driver.run(() => drawn.stage('Town').camera.advance(.25));
      page.driver.run(() => drawn.stage('Town').camera.advance(.25));
      await page.settle();
    }
    page.driver.byId('town-window').mustExist();
    page.driver.focused.press('Escape');
    await page.settle();
    expect(town().run!.window, isNull);
    expect(page.driver.focused.id, 'town-stage-view');
  });

  test('should walk with what the stage hears, and turn with a drag', () async {
    await open(at: '/town?at=guard');
    final double before = town().run!.feet.z;
    page.driver.run(() => drawn.view('Town').onWalk!(const WalkInput(forward: 1)));
    for (int part = 0; part < 4; part++) {
      page.driver.run(() => drawn.stage('Town').camera.advance(.2));
    }
    await page.settle();
    expect(town().run!.feet.z, lessThan(before - 1));
  });

  test('should show another world, and forget who is not there', () async {
    await open();
    page.driver.field('World').choose('world_nether');
    await page.settle();
    expect(town().run!.people.map((each) => each.name), <String>['Ghost']);
    expect(town().run!.people.single.shows, isTrue);
    page.driver.button('Seen as').tap();
    await page.settle();
    page.driver.flip('ghost.unseen');
    await page.settle();
    expect(town().run!.people.single.shows, isFalse);
  });

  test('should take the player to an NPC from the list of all', () async {
    await open();
    page.driver.byId('town-npc-farmer').tap();
    await page.settle();
    expect(town().run!.feet.x, closeTo(20.5, 1e-6));
    page.driver.button('All NPCs').tap();
    await page.settle();
    page.driver.byId('town-npc-guard').mustExist();
  });

  test('should lead from the stage of an NPC into the town', () async {
    await open(at: '/npc/farmer');
    page.driver.button('More for the view').tap();
    await page.settle();
    page.driver.menuItem('Open in town').tap();
    await page.settle();
    expect(page.address, '/town?at=farmer');
    expect(town().run!.feet.x, closeTo(20.5, 1e-6));
  });

  test('should have the pages of the dock as tabs on a phone', () async {
    await open(at: '/town?at=guard', width: 390);
    page.driver.tab('Town').mustExist();
    await meet('Guard');
    page.driver.tab('Properties').tap();
    await page.settle();
    page.driver.field(RegExp('^Name')).mustExist();
    page.driver.tab('Chat').tap();
    await page.settle();
    page.driver.byId('town-chat').text('Do you like bread?').mustExist();
    page.driver.mustBeSound();
  });

  test('should offer the first NPC where there is none', () async {
    await open(files: const <String, Object?>{});
    page.driver.text('No NPCs yet').mustExist();
    page.driver.button('Open the examples').tap();
    await page.settle();
    expect(page.editor.store.workspace!.name, 'Examples');
  });

  test('should say so when nobody is spawned', () async {
    await open(files: <String, Object?>{'npcs/idle.json': npcOf('idle', 'Idle')});
    page.driver.text('No spawned NPCs').mustExist();
    page.driver.link(RegExp('^Town')).mustBeGone();
  });
}
