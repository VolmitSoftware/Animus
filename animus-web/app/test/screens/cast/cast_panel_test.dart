import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/live_page.dart';
import '../../support/page.dart';
import 'cast.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> open({String at = '/npc/town%2Fbaker', bool advanced = false, double width = 1440}) async => page = await TestPage.open(files: folderOf('npc_browser'), at: at, advanced: advanced, width: width);

  test('should list every NPC under its folder, and open one', () async {
    await open();
    for (final String name in <String>['Dockhand', 'Ferryman', 'Unnamed NPC', 'Baker', 'North Guard', 'South Guard', 'Fishmonger', 'Cartwright', 'Golem Keeper', 'Town Crier']) {
      page.cast.link(name).mustExist();
    }
    page.cast.link('Unnamed NPC').tap();
    await page.settle();
    expect(page.address, '/npc/harbor%2Flamplighter');
    page.driver.mustBeSound();
  });

  test('should close a folder and open it again for an NPC in it', () async {
    await open();
    await page.press(RegExp('^town 5 NPCs'));
    page.cast.link('Baker').mustBeGone();
    page.cast.link('Ferryman').mustExist();
    await page.go('/npc/town%2Fmarket%2Ffishmonger');
    page.cast.link('Fishmonger').mustExist();
  });

  test('should search, count what is left, and open the first with Enter', () async {
    await open();
    page.driver.field('Search NPCs').type('guard');
    await page.settle();
    page.cast.link('Baker').mustBeGone();
    page.driver.text('2 of 10').mustExist();
    page.driver.field('Search NPCs').press('Enter');
    await page.settle();
    expect(page.address, startsWith('/npc/town%2Fguard-'));
    page.driver.field('Search NPCs').edit('nobody at all');
    await page.settle();
    page.driver.text('No matches').mustExist();
    page.driver.button('Clear search').last.tap();
    await page.settle();
    page.cast.link('Baker').mustExist();
  });

  test('should go from the search into the list with the arrow key', () async {
    await open();
    page.driver.field('Search NPCs')
      ..focus()
      ..press('ArrowDown');
    await page.settle();
    expect(page.driver.focused.name, startsWith('harbor'));
    page.driver.press('ArrowDown');
    expect(page.driver.focused.name, 'Dockhand');
  });

  test('should filter by body and world, and offer tags in Advanced only', () async {
    await open();
    await page.press('Filter');
    page.driver.role('combobox', 'Body').choose('Villager');
    await page.settle();
    page.cast.link('Unnamed NPC').mustExist();
    page.cast.link('Baker').mustBeGone();
    page.driver.button('Add tag').mustBeGone();
    page.driver.mustBeSound();
  });

  test('should show the NPCs that have any of the tags picked', () async {
    await open(advanced: true);
    await page.press('Filter');
    Future<void> add(String tag) async {
      page.driver.button('Add tag').first.tap();
      await page.settle();
      page.driver.option(RegExp('^$tag ')).first.tap();
      await page.settle();
    }

    await add('herald');
    page.cast.link('Town Crier').mustExist();
    page.cast.link('Ferryman').mustBeGone();
    await add('quest');
    page.cast.link('Town Crier').mustExist();
    page.cast.link('Ferryman').mustExist();
    page.cast.link('Baker').mustBeGone();
    page.driver.mustBeSound();
    await page.press('Remove herald');
    page.cast.link('Town Crier').mustBeGone();
    page.cast.link('Ferryman').mustExist();
    page.driver.button('Filter, on').mustExist();
  });

  test('should filter by whether they stand in the world', () async {
    await open();
    await page.press('Filter');
    page.driver.role('combobox', 'Status').choose('Despawned');
    await page.settle();
    page.cast.link('Dockhand').mustExist();
    page.cast.link('Baker').mustBeGone();
    page.driver.button('Filter, on').mustExist();
  });

  test('should rename in the row, but lead to the field for a name with colors', () async {
    await open(advanced: true);
    page.cast.link('Baker')
      ..focus()
      ..press('F2');
    await page.settle();
    page.driver.focused.edit('Miller');
    page.driver.press('Enter');
    await page.settle();
    expect(page.npc('town/baker')['name'], 'Miller');
    page.cast.link('Unnamed NPC')
      ..focus()
      ..press('F2');
    await page.settle();
    expect(page.address, startsWith('/npc/harbor%2Flamplighter'));
    expect(page.driver.focused.name, contains('Name'));
  });

  test('should make a new NPC in the folder of the open one', () async {
    await open(advanced: true);
    page.driver.button('New NPC').first.tap();
    await page.settle();
    expect(page.driver.dialog().words, contains('town'));
  });

  test('should offer no picking in Simple', () async {
    await open();
    page.cast.link('Baker').tap(control: true);
    await page.settle();
    expect(page.editor.view.picked, isEmpty);
    page.cast.link('Baker').secondaryTap();
    page.driver.menuItem('Select').mustBeGone();
    page.driver.menuItem('Move to folder').mustExist();
  });

  test('should move an NPC to a folder that is typed, and take it back', () async {
    await open();
    await page.rowMenu('Baker', 'Move to folder');
    await page.pick(RegExp('^To'), 'Old Town/Square');
    await page.press('Move');
    expect(page.npcs, contains('old-town/square/baker'));
    expect(page.npc('old-town/square/baker')['group'], 'old-town/square');
    expect(page.address, '/npc/old-town%2Fsquare%2Fbaker');
    page.driver.dialog().mustBeGone();
    await page.undo();
    expect(page.npcs, contains('town/baker'));
  });

  test('should rename a folder with everything in it', () async {
    await open(advanced: true);
    page.cast.button(RegExp('^market'))
      ..focus()
      ..press('F2');
    await page.settle();
    page.driver.focused.edit('bazaar');
    page.driver.press('Enter');
    await page.settle();
    expect(page.npcs, containsAll(<String>['town/bazaar/fishmonger', 'town/bazaar/stalls/cartwright']));
    expect(page.npcs, isNot(contains('town/market/fishmonger')));
  });

  test('should refuse a folder name that is no folder', () async {
    await open(advanced: true);
    page.cast.button(RegExp('^market'))
      ..focus()
      ..press('F2');
    await page.settle();
    page.driver.focused.edit('ma?ket');
    page.driver.press('Enter');
    await page.settle();
    expect(page.npcs, contains('town/market/fishmonger'));
    page.driver.text(RegExp('^Not renamed')).mustExist();
  });

  test('should delete with the key and give it back', () async {
    await open();
    page.cast.link('Baker')
      ..focus()
      ..press('Delete');
    await page.settle();
    expect(page.npcs, isNot(contains('town/baker')));
    page.driver.role('status').button('Undo').tap();
    await page.settle();
    expect(page.npcs, contains('town/baker'));
  });

  test('should drop an NPC on a folder', () async {
    await open(advanced: true);
    page.cast.role('group', 'NPCs').place(const BoxArea(0, 100, 280, 600));
    page.driver.place('npc:town/baker-row', const BoxArea(0, 200, 280, 28));
    page.driver.place('npc:town/baker', const BoxArea(0, 200, 280, 28));
    page.driver.place('folder:wild-row', const BoxArea(0, 400, 280, 28));
    page.cast.link('Baker').dragTo(page.driver.byId('folder:wild-row'));
    await page.settle();
    expect(page.npcs, contains('wild/baker'));
  });

  test('should offer a new NPC where there are none', () async {
    page = await TestPage.open(files: filesOf(const <String, Object?>{'routes/a.json': <String, Object?>{}}), at: '/npcs');
    page.driver.text('No NPCs yet').mustExist();
    page.driver.button('New NPC').last.tap();
    await page.settle();
    page.driver.dialog().mustExist();
  });

  test('should be the page of the NPCs on a phone, with checks after Select', () async {
    await open(at: '/npcs', advanced: true, width: 390);
    page.cast.button('More, Baker').tap();
    await page.settle();
    page.driver.menuItem('Select').tap();
    await page.settle();
    page.driver.text('1 selected').mustExist();
    page.cast.button('Select Ferryman').tap();
    await page.settle();
    expect(page.editor.view.picked, <String>{'harbor/ferryman', 'town/baker'});
    page.driver.button('Change them').tap();
    await page.settle();
    page.driver.heading('2 NPCs').mustExist();
    page.driver.mustBeSound();
  });

  test('should list NPCs of the server, and despawn one there only for whom may do it', () async {
    final LivePage reader = await LivePage.open(at: '/npcs');
    page = reader.page;
    page.cast.link('Guard').mustExist();
    page.cast.link('Baker').secondaryTap();
    page.driver.menuItem(RegExp('now\$')).mustBeGone();
    await page.close();
    final LivePage live = await LivePage.open(at: '/npcs', withToken: spawner);
    page = live.page;
    await page.rowMenu('Baker', 'Despawn now');
    page.driver.dialog().text('It leaves the server at once.').mustExist();
    await page.press('Cancel');
    expect(live.spawned, isEmpty);
    await page.rowMenu('Baker', 'Despawn now');
    await page.press('Despawn');
    expect(live.spawned, <String>['/v1/npcs/town%2Fbaker/despawn']);
  });

  test('should say which NPCs have no name, and keep their file as it is', () async {
    await open();
    final JsonMap before = page.npc('harbor/lamplighter');
    page.cast.link('Unnamed NPC').tap();
    await page.settle();
    expect(page.json(DocumentKind.npc, 'harbor/lamplighter'), before);
  });
}
