import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/logic/page/shortcuts.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/demo_editor.dart';
import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';

Object? nameOf(TestPage page) => (page.json(DocumentKind.npc, 'examples/greeter')! as Map<String, Object?>)['name'];

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> rename(String name) async {
    page.driver.field('Name').edit(name);
    await page.settle();
  }

  test('should open Search with its keys, also while somebody types', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.press('Mod+k');
    page.driver.dialog('Search').mustExist();
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog('Search').mustBeGone();
    page.driver.field('Name').focus();
    page.driver.press('/');
    page.driver.dialog('Search').mustBeGone();
    page.driver.press('Mod+k');
    page.driver.dialog('Search').mustExist();
  });

  test('should list every key of the page', () async {
    page = await TestPage.open(at: greeter);
    page.driver.press('?');
    final PageFind list = page.driver.dialog('Keyboard shortcuts')..mustExist();
    for (final PageKey each in PageKey.values) {
      list.text(each.label).mustExist();
    }
    page.driver.mustBeSound();
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog().mustBeGone();
  });

  test('should hide the panes, turn to the NPCs and open New with one key each', () async {
    page = await TestPage.open(at: greeter);
    page.driver.press('[');
    page.driver.press(']');
    await page.settle();
    expect((page.editor.view.sideOpen, page.editor.view.dockOpen), (false, false));
    page.driver.tab('Library').mustBeGone();
    page.driver.press('b');
    await page.settle();
    expect((page.editor.view.sideOpen, page.editor.view.side), (true, SideTab.npcs));
    page.driver.press('n');
    await page.settle();
    page.driver.dialog().mustExist();
  });

  test('should undo and redo with keys and buttons that name the step', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.button('Undo').mustExist();
    await rename('Warden');
    expect(nameOf(page), 'Warden');
    page.driver.button('Undo: Rename').mustExist();
    page.editor.window.focus('content');
    page.driver.press('Mod+z');
    await page.settle();
    expect(nameOf(page), 'Greeter');
    page.driver.text('Undone: Rename').mustExist();
    page.driver.button('Redo: Rename').tap();
    await page.settle();
    expect(nameOf(page), 'Warden');
    page.driver.text('Redone: Rename').mustExist();
    page.driver.role('banner').button('Undo: Rename').mustExist();
  });

  test('should make one step of typing in one field, and another after it is left', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.field('Name').type(' the');
    page.driver.field('Name').type(' Second');
    await page.settle();
    expect(nameOf(page), 'Greeter the Second');
    page.driver.field('Position X').focus();
    await page.settle();
    page.driver.field('Name').type('!');
    await page.settle();
    page.driver.button('Undo: Rename').tap();
    await page.settle();
    expect(nameOf(page), 'Greeter the Second');
    page.driver.button('Undo: Rename').tap();
    await page.settle();
    expect(nameOf(page), 'Greeter');
  });

  test('should undo and redo the edits of the file from inside a field', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    await rename('Baker');
    page.driver.field('Position X').focus();
    await page.settle();
    await rename('Miller');
    page.driver.field('Name').press('Mod+z');
    await page.settle();
    expect(nameOf(page), 'Baker');
    expect(page.driver.field('Name').value, 'Baker');
    page.driver.field('Name').press('Mod+z');
    await page.settle();
    expect(nameOf(page), 'Greeter');
    page.driver.field('Name').press('Mod+Shift+z');
    page.driver.field('Name').press('Mod+y');
    await page.settle();
    expect(nameOf(page), 'Miller');
    expect(page.driver.field('Name').isFocused, isTrue);
  });

  test('should answer Save in this browser with the state of the footer', () async {
    page = await TestPage.open(at: greeter);
    final String before = page.driver.role('contentinfo').role('status').first.words;
    page.driver.press('Mod+s');
    await page.settle(const Duration(milliseconds: 100));
    expect(page.driver.role('contentinfo').role('status').first.words, isNotEmpty);
    await page.settle(const Duration(seconds: 2));
    expect(page.driver.role('contentinfo').role('status').first.words, before);
  });

  test('should answer no key of the workspace on Start', () async {
    page = await TestPage.open(address: '/');
    for (final String key in <String>['n', 'b', '[', ']', 'Mod+s', 'Mod+z']) {
      page.driver.press(key);
    }
    await page.settle();
    page.driver.dialog().mustBeGone();
  });
}
