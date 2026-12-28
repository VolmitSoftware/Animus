import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'cast.dart';

/// The form of an NPC as a whole: its tabs, what Simple leaves out and what
/// the tab More has.
void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> king({String tab = 'basics', bool advanced = false, double width = 1440}) async =>
      page = await TestPage.open(files: folderOf('npc_tabs'), at: '/npc/court%2Fking?tab=$tab', advanced: advanced, width: width);

  Future<void> more(JsonMap values, {JsonMap files = const <String, Object?>{}}) async => page = await openGuard(more: values, files: files, tab: 'modules', advanced: true);

  group('In Simple', () {
    test('should show five tabs and say what it leaves out', () async {
      await king();
      expect(<String>[for (final PageFind each in page.driver.role('tablist', RegExp('^Parts of')).tab().all) each.name], <String>['Basics', 'Look', 'Movement', 'Talk and trade', 'Combat']);
      page.driver.text(RegExp(r'^\d+ advanced settings are set$')).mustExist();
      await page.press('Show advanced settings');
      expect(<String>[for (final PageFind each in page.driver.role('tablist', RegExp('^Parts of')).tab().all) each.name], contains('More'));
      page.driver.field('Head tilt').mustExist();
    });

    test('should keep every advanced key through an edit', () async {
      await king();
      final JsonMap before = asMap(deepCopy(page.npc('court/king')));
      await page.typeIn('Name', '&6Old King');
      expect(page.npc('court/king'), <String, Object?>{...before, 'name': '&6Old King'});
      expect(page.npc('court/king').keys, before.keys, reason: 'and their order');
    });

    test('should count nothing for a plain NPC', () async {
      page = await openGuard(more: <String, Object?>{'modules': <String, Object?>{'citizens:review': <String, Object?>{'note': 'x'}}});
      page.driver.text(RegExp('advanced setting')).mustBeGone();
    });
  });

  test('should lead to the tab of a setting that is looked for', () async {
    await king(advanced: true);
    await page.typeIn('Find a setting', 'boss bar', enter: false);
    page.driver.field('Title').mustExist();
    page.driver.field('Name').mustBeGone();
    page.driver.mustBeSound();
  });

  test('should show its tabs on a phone', () async {
    for (final String tab in <String>['basics', 'look', 'talk-and-trade', 'modules']) {
      await king(tab: tab, advanced: true, width: 390);
      page.driver.mustBeSound();
      if (tab != 'modules') await page.close();
    }
  });

  group('On the tab More', () {
    test('should add an attribute by name, say its range and take it out again', () async {
      await more(const <String, Object?>{});
      await page.pick('Add attribute', 'oxygen');
      page.driver.field('Oxygen bonus').mustExist();
      page.driver.text(RegExp('0 to 1024, vanilla 0')).mustExist();
      await page.typeIn('Oxygen bonus', '4');
      expect(asMap(page.guard['attributes']).values.single, 4);
      page.driver.button('Add attribute').tap();
      await page.settle();
      page.driver.dialog('Add attribute').option(RegExp('^Luck')).mustExist();
      page.driver.dialog('Add attribute').option(RegExp('^Oxygen bonus')).mustBeGone();
      page.driver.focused.press('Escape');
      await page.settle();
      await page.press(RegExp('^Reset oxygen bonus', caseSensitive: false));
      expect(page.guard.containsKey('attributes'), isFalse);
    });

    test('should offer an attribute that is looked for', () async {
      await more(const <String, Object?>{});
      await page.typeIn('Find a setting', 'luck', enter: false);
      page.driver.button('Add attribute').mustBeGone();
      await page.press('Add Luck');
      expect(page.guard['attributes'], <String, Object?>{'luck': 0});
      page.driver.field('Luck').mustExist();
    });

    test('should leave the attributes of other tabs to them', () async {
      await more(<String, Object?>{'attributes': <String, Object?>{'scale': 2, 'max_health': 40, 'luck': 1}});
      page.driver.field('Luck').mustExist();
      page.driver.field('Scale').mustBeGone();
      page.driver.field(RegExp('^Max', caseSensitive: false)).mustBeGone();
    });

    test('should keep the modules of plugins as they are, and add one by its key', () async {
      await more(<String, Object?>{'modules': <String, Object?>{'other:thing': <String, Object?>{'a': 1}}});
      page.driver.button(RegExp('^other:thing')).mustExist();
      await page.pick('Add module', 'shop:keeper');
      expect(asMap(page.guard['modules']), <String, Object?>{'other:thing': <String, Object?>{'a': 1}, 'shop:keeper': <String, Object?>{}});
      await page.press('Remove other:thing');
      expect(page.guard['modules'], <String, Object?>{'shop:keeper': <String, Object?>{}});
      await page.press('Remove shop:keeper');
      expect(page.guard.containsKey('modules'), isFalse);
      page.driver.text('Nothing here').mustExist();
    });

    test('should show the values that count, and copy them', () async {
      await more(<String, Object?>{'groups': <Object?>['watch']}, files: <String, Object?>{
        'groups/watch.json': <String, Object?>{'schemaVersion': 2, 'revision': 1, 'id': 'watch', 'values': <String, Object?>{'glowing': true}},
      });
      await page.group('Effective values');
      expect(page.driver.field('Effective values').value, contains('"glowing": true'));
      await page.press('Copy the effective values');
      expect(page.driver.window.clipboard, contains('"glowing": true'));
      expect(page.guard.containsKey('glowing'), isFalse);
    });
  });

  test('should open the group of a problem from Problems', () async {
    page = await openGuard(more: <String, Object?>{'tags': <Object?>['Not a tag']}, advanced: true, tab: 'look');
    page.driver.tab(RegExp('^Problems')).tap();
    await page.settle();
    page.driver.role('complementary').button(RegExp('ag')).first.tap();
    await page.settle();
    expect(page.driver.tab(RegExp('^Basics')).isSelected, isTrue);
    page.driver.role('list', 'Tags').mustExist();
    expect(page.json(DocumentKind.npc, 'town/guard'), isNotNull);
  });
}
