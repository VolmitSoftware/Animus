import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'cast.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> watch({JsonMap values = const <String, Object?>{'glowing': true}, String tab = 'members', bool advanced = false, double width = 1440}) async => page = await TestPage.open(
        files: filesOf(<String, Object?>{
          'groups/watch.json': <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'watch', 'values': values},
          'npcs/town/guard.json': npcOf('guard', more: <String, Object?>{'groups': <Object?>['watch']}),
          'npcs/town/baker.json': npcOf('baker'),
          'npcs/town/smith.json': npcOf('smith'),
        }),
        at: '/group/watch?tab=$tab',
        advanced: advanced,
        width: width,
      );

  JsonMap file() => asMap(page.json(DocumentKind.group, 'watch'));
  JsonMap values() => asMap(file()['values']);
  List<Object?> groups(String id) => asList(page.npc('town/$id')['groups']);
  PageFind members() => page.driver.role('group', 'Members');

  test('should add members in a list that stays open, and take one out again', () async {
    await watch();
    members().button(RegExp('^Guard')).mustExist();
    await page.press('Add members');
    page.driver.dialog('Add members').button(RegExp('^Baker')).tap();
    await page.settle();
    expect(groups('baker'), <String>['watch']);
    page.driver.dialog('Add members').field('Search NPCs')
      ..edit('smi')
      ..press('Enter');
    await page.settle();
    expect(groups('smith'), <String>['watch']);
    page.driver.dialog('Add members').field('Search NPCs').clear();
    await page.settle();
    page.driver.text('Every NPC is a member already').mustExist();
    await page.press('Done');
    members().button(RegExp('^Baker')).press('Delete');
    await page.settle();
    expect(page.npc('town/baker').containsKey('groups'), isFalse);
    await page.undo();
    expect(groups('baker'), <String>['watch']);
  });

  test('should add several in one step', () async {
    await watch();
    await page.press('Add members');
    page.driver.dialog('Add members').button('Select Baker').tap();
    page.driver.dialog('Add members').button('Select Smith').tap();
    await page.settle();
    await page.press('Add 2 NPCs');
    expect(<Object?>[groups('baker'), groups('smith')], everyElement(<String>['watch']));
    await page.undo();
    expect(page.npc('town/baker').containsKey('groups'), isFalse);
    expect(page.npc('town/smith').containsKey('groups'), isFalse);
  });

  test('should describe the group and tag its members', () async {
    await watch();
    await page.typeIn('Description', 'Walks at night');
    expect(file()['description'], 'Walks at night');
    await page.pick('Add tag', 'armed');
    expect(values()['tags'], <String>['armed']);
    await page.typeIn('Description', '');
    expect(file().containsKey('description'), isFalse);
  });

  Future<void> choose(String setting, String value) async {
    page.driver.role('radiogroup', setting).role('radio', value).tap();
    await page.settle();
  }

  test('should tell off from having no word on it', () async {
    await watch(tab: 'look');
    await choose('Glowing', 'Off');
    expect(values(), <String, Object?>{'glowing': false}, reason: 'off wins over a group before it');
    expect(file().keys, <String>['schemaVersion', 'revision', 'id', 'values']);
    await choose('Glowing', 'Not set');
    expect(values(), isEmpty);
    await choose('Name shown', 'On');
    expect(values(), <String, Object?>{'nameplate': <String, Object?>{'visible': true}});
    await choose('Name shown', 'Not set');
    expect(values(), isEmpty);
  });

  test('should write what it shares below its values', () async {
    await watch(tab: 'look');
    await page.press('Head, empty');
    await page.pick('Change Head, Choose', 'iron helmet');
    expect(asMap(values()['equipment'])['head'], <String, Object?>{'id': 'minecraft:iron_helmet'});
    page.driver.mustBeSound();
  });

  test('should take settings of a body that no member has, and say so', () async {
    await watch(tab: 'look', advanced: true);
    await page.pick('Add settings of a body', 'villager');
    page.driver.text('No member is a villager').mustExist();
    page.driver.button(RegExp('^Villager')).mustExist();
  });

  test('should show the look on the member that is chosen', () async {
    await watch();
    page.driver.text(RegExp('^Preview of|Shown on')).first.mustExist();
    page.driver.role('img', 'Preview of Guard').mustExist();
  });

  test('should fit a phone', () async {
    await watch(width: 390, advanced: true);
    await page.press('Add members');
    page.driver.dialog('Add members').mustExist();
    await page.press('Done');
    page.driver.mustBeSound();
  });
}
