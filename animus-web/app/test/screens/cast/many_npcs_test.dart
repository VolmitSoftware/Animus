import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/live_page.dart';
import '../../support/page.dart';
import 'cast.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  /// Opens the fixture and picks [names] in the list with Ctrl.
  Future<void> pick(List<String> names, {double width = 1440}) async {
    page = await TestPage.open(files: folderOf('npc_browser'), at: '/npc/crier', advanced: true, width: width);
    for (final String name in names) {
      page.cast.link(name).tap(control: true);
      await page.settle();
    }
    page.driver.heading('${names.length} NPCs').mustExist();
  }

  List<Object?> tags(String id) => asList(page.npc(id)['tags']);

  test('should show what the picked NPCs have, and clear the selection', () async {
    await pick(<String>['Baker', 'North Guard', 'South Guard']);
    page.driver.role('list', 'Tags').text('guard').mustExist();
    page.driver.role('list', 'Tags').text('(2)').mustExist();
    page.driver.mustBeSound();
    await page.press('Clear the selection');
    page.driver.heading('Town Crier').mustExist();
  });

  test('should give a tag to all, take it from all, and say who had it', () async {
    await pick(<String>['Baker', 'North Guard', 'South Guard']);
    await page.press('Give all guard');
    expect(tags('town/baker'), <String>['merchant', 'guard']);
    page.driver.text('Tag guard added to 1 NPC. 2 had it').mustExist();
    await page.press('Remove guard');
    expect(tags('town/baker'), <String>['merchant']);
    expect(tags('town/guard-north'), <String>['patrol']);
    expect(page.npc('town/guard-south').containsKey('tags'), isFalse);
    await page.undo();
    expect(tags('town/guard-south'), <String>['guard']);
    await page.pick('Add tag', 'Night Shift');
    expect(<Object?>[for (final String id in <String>['town/baker', 'town/guard-north', 'town/guard-south']) tags(id).last], everyElement('night-shift'));
  });

  test('should switch spawning and modules in one step', () async {
    await pick(<String>['North Guard', 'South Guard', 'Dockhand']);
    page.driver.role('radiogroup', 'Spawned').choose('Off');
    await page.settle();
    expect(<Object?>[for (final String id in <String>['town/guard-north', 'town/guard-south', 'harbor/dockhand']) page.npc(id)['spawned']], everyElement(isFalse));
    page.driver.text('Spawned is off for 2 NPCs. 1 had it off').mustExist();
    await page.undo();
    expect(page.npc('town/guard-north')['spawned'], isTrue);
    page.driver.role('radiogroup', 'Combat').choose('Off');
    await page.settle();
    expect(asMap(asMap(page.npc('town/guard-north')['modules'])['animus:combat'])['enabled'], isFalse);
    await page.press('Remove Combat');
    expect(asMap(page.npc('town/guard-south')['modules']).containsKey('animus:combat'), isFalse);
    await page.undo();
    expect(asMap(page.npc('town/guard-south')['modules']).containsKey('animus:combat'), isTrue);
  });

  test('should move them, and leave out one whose id is taken', () async {
    await pick(<String>['Baker', 'Dockhand']);
    await page.pick(RegExp('^Folder, '), 'square');
    expect(page.npcs, containsAll(<String>['square/baker', 'square/dockhand']));
    expect(page.editor.view.picked, <String>{'square/baker', 'square/dockhand'});
    page.driver.heading('2 NPCs').mustExist();
    await page.undo();
    expect(page.npcs, contains('town/baker'));
  });

  test('should add them to a trait group and take them out again', () async {
    await pick(<String>['Baker', 'North Guard']);
    await page.pick('Add trait group', 'watch');
    expect(page.npc('town/baker')['groups'], <String>['watch']);
    page.driver.text('watch added to 2 NPCs').mustExist();
    await page.press('Remove watch');
    expect(page.npc('town/baker').containsKey('groups'), isFalse);
  });

  test('should delete them and give them back', () async {
    await pick(<String>['Baker', 'North Guard']);
    await page.press('Delete 2 NPCs');
    expect(page.npcs, isNot(contains('town/baker')));
    page.driver.role('status').button('Undo').tap();
    await page.settle();
    expect(page.npcs, containsAll(<String>['town/baker', 'town/guard-north']));
  });

  test('should read what only the server has, and spawn there at once', () async {
    final LivePage live = await LivePage.open(at: '/npcs', advanced: true, withToken: spawner);
    page = live.page;
    page.cast.link('Guard').tap(control: true);
    page.cast.link('Baker').tap(control: true);
    await page.driver.until(() => page.json(DocumentKind.npc, 'town/baker') != null);
    await page.settle();
    page.driver.heading('2 NPCs').mustExist();
    await page.press('Despawn now');
    page.driver.dialog('Despawn 2 NPCs now?').mustExist();
    await page.press('Despawn');
    expect(live.spawned, unorderedEquals(<String>['/v1/npcs/town%2Fguard/despawn', '/v1/npcs/town%2Fbaker/despawn']));
  });
}
