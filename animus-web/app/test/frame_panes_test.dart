import 'package:animus_editor/frame/dock.dart';
import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/frame/side_column.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart' show PageFind;
import 'package:test/test.dart';

import 'support/demo_editor.dart';
import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  test('should show the list, the file and the dock beside each other at 1440 pixels', () async {
    page = await TestPage.open(at: greeter);
    page.driver.role('navigation', 'Files').mustExist();
    page.driver.role('main').mustExist();
    page.driver.role('complementary', 'Preview and problems').mustExist();
    for (final String name in <String>['Undo', 'Redo', 'Theme', 'Hide preview', 'Export zip', 'Search files and settings']) {
      page.driver.button(name).mustExist();
    }
    page.driver.button('More').mustBeGone();
    page.driver.mustBeSound();
  });

  test('should open the dock as a drawer at 900 pixels, and fold the rare tools', () async {
    page = await TestPage.open(at: greeter, width: 900);
    page.driver.role('navigation', 'Files').mustExist();
    page.driver.text('Preview').mustBeGone();
    page.driver.button('Show preview').tap();
    await page.settle();
    page.driver.tab('Preview').mustExist();
    page.driver.press('Escape');
    await page.settle();
    page.driver.tab('Preview').mustBeGone();
    page.driver.button('Undo').mustBeGone();
    page.driver.button('More').tap();
    page.driver.menuItem(RegExp('^Undo')).mustExist();
    page.driver.mustBeSound();
  });

  test('should put the dock into the tabs of the file on a phone, and the list into a drawer', () async {
    page = await TestPage.open(at: '$greeter?tab=basics', width: 390, height: 844);
    page.driver.role('complementary').mustBeGone();
    page.driver.role('navigation', 'Files').mustBeGone();
    expect(page.driver.tab('Preview').exists, isTrue);
    page.driver.tab('Problems').tap();
    await page.settle();
    expect(page.address, '$greeter?tab=problems');
    page.driver.button('Show list').tap();
    await page.settle();
    page.driver.tab('Library').mustExist();
    page.driver.mustBeSound();
    page.driver.press('Escape');
    await page.settle();
    page.driver.tab('Library').mustBeGone();
    page.driver.button('Export zip').mustBeGone();
    page.driver.button('More').tap();
    for (final String name in <String>['Undo', 'Redo', 'Advanced', 'Theme', 'Shortcuts', 'Export zip']) {
      page.driver.menuItem(RegExp('^$name')).mustExist();
    }
  });

  test('should leave the code on a phone for a tab of the dock', () async {
    page = await TestPage.open(at: '$greeter?view=code', width: 390, height: 844, advanced: true);
    page.driver.role('contentinfo').button(RegExp('problems')).tap();
    await page.settle();
    expect(page.address, '$greeter?tab=problems');
    page.driver.field(RegExp('^Code of')).mustBeGone();
  });

  test('should hide and show the list and the dock, and keep that from file to file', () async {
    page = await TestPage.open(at: greeter);
    page.driver.button('Hide list').tap();
    page.driver.button('Hide preview').tap();
    await page.settle();
    page.driver.role('navigation', 'Files').mustBeGone();
    page.driver.role('complementary').mustBeGone();
    page.editor.actions.open(DocumentKind.npc, 'examples/shopkeeper');
    await page.settle();
    page.driver.role('complementary').mustBeGone();
    page.driver.button('Show list').tap();
    page.driver.button('Show preview').tap();
    await page.settle();
    page.driver.role('navigation', 'Files').mustExist();
    page.driver.role('complementary').mustExist();
  });

  test('should keep a tab of the dock for each kind of file', () async {
    page = await TestPage.open(at: greeter);
    page.driver.tab('Problems').tap();
    await page.settle();
    page.editor.actions.open(DocumentKind.shop, 'shop:bakery');
    await page.settle();
    expect(page.driver.tab('Preview').isSelected, isTrue);
    page.editor.actions.open(DocumentKind.npc, 'examples/shopkeeper');
    await page.settle();
    expect(page.driver.tab('Problems').isSelected, isTrue);
  });

  test('should say why a tab of the dock cannot be opened yet', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    final PageFind tab = page.driver.tab('Test');
    expect(tab.isDisabled, isTrue);
    expect(tab.description, 'Nothing to test yet');
    expect(page.driver.tab('Preview').isSelected, isTrue);
  });

  test('should have no dock where there is no file', () async {
    page = await TestPage.open();
    page.driver.role('complementary').mustBeGone();
    page.driver.button('Hide preview').mustBeGone();
    await page.go('/npc/nobody');
    page.driver.text('This file is not in the workspace').mustExist();
    page.driver.role('complementary').mustBeGone();
  });

  test('should turn the side column without touching the open file', () async {
    page = await TestPage.open(at: greeter);
    page.driver.tab('Library').tap();
    await page.settle();
    expect(page.editor.view.side, SideTab.library);
    page.driver.heading('Greeter').mustExist();
    page.driver.tab('Server').tap();
    await page.settle();
    expect(page.driver.tab('Server').isSelected, isTrue);
    page.driver.heading('Greeter').mustExist();
  });

  test('should build nothing again when a list or the theme changes that does not show it', () async {
    page = await TestPage.open(at: greeter);
    final int docks = page.driver.buildsDuring(() => page.driver.tab('Library').tap()).of<Dock>();
    expect(docks, 0);
    final int columns = page.driver.buildsDuring(() => page.driver.tab('Problems').tap()).of<SideColumn>();
    expect(columns, 0);
  });

  test('should turn between light, dark and the system, and follow the system', () async {
    page = await TestPage.open(at: greeter);
    expect(page.editor.view.theme, ThemeChoice.system);
    page.driver.button('Theme').tap();
    page.driver.menuItem('Light').tap();
    await page.settle();
    expect(page.editor.view.theme, ThemeChoice.light);
    expect(EditorView(page.host.settings, () {}).theme, ThemeChoice.light);
    page.driver.button('Theme').tap();
    expect(page.driver.menuItem('Light').isChecked, isTrue);
    page.driver.menuItem('Match system').tap();
    page.driver.run(() => page.host.page.report(dark: false));
    await page.settle();
    expect(page.editor.view.theme, ThemeChoice.system);
  });

  test('should turn between Simple and Advanced, and keep the choice', () async {
    page = await TestPage.open(at: greeter);
    page.driver.button('Code').mustBeGone();
    page.driver.tab('More').mustBeGone();
    page.driver.role('radio', 'Advanced').tap();
    await page.settle();
    page.driver.tab('More').mustExist();
    expect(EditorView(page.host.settings, () {}).advanced, isTrue);
  });
}
