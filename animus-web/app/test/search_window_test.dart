import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/demo_editor.dart';
import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  PageFind search() => page.driver.dialog('Search');

  Future<void> type(String words) async {
    search().field('Search files, settings and actions').edit(words);
    await page.settle();
  }

  Future<void> open({String at = greeter, bool advanced = false}) async {
    page = await TestPage.open(at: at, editorOf: demoEditors, advanced: advanced);
    page.driver.button('Search files and settings').tap();
    await page.settle();
  }

  test('should start with what is most likely wanted, and go there with Enter', () async {
    await open();
    search().role('listbox', 'Results').option('Go to Overview').mustExist();
    search().tab('All').mustExist();
    page.driver.mustBeSound();
    await type('bakery');
    expect(search().role('listbox', 'Results').option().first.words, contains('Bakery'));
    page.driver.press('Enter');
    await page.settle();
    search().mustBeGone();
    expect(page.address, '/shop/shop%3Abakery');
  });

  test('should walk through the rows with the arrows and say which one it is on', () async {
    await open();
    await type('bak');
    final int rows = search().role('listbox', 'Results').option().count;
    String? on() => search().role('combobox').semantics.activeChild;
    expect(on(), 'search-0');
    page.driver.press('ArrowDown');
    await page.settle();
    expect(on(), 'search-1');
    page.driver.press('ArrowUp');
    page.driver.press('ArrowUp');
    await page.settle();
    expect(on(), 'search-${rows - 1}', reason: 'over the first one it goes to the last');
    page.driver.byId(on()!).mustExist();
  });

  test('should lead to a setting of the open file by one of its words', () async {
    await open(advanced: true);
    await type('chase');
    page.driver.press('Enter');
    await page.settle();
    expect(page.address, '$greeter?tab=combat');
  });

  test('should find actions by what people call them', () async {
    await open(advanced: true);
    for (final (String words, String action) in <(String, String)>[
      ('connect', 'Pair a server'),
      ('blockbench', 'Import .bbmodel'),
      ('backup', 'Export zip'),
      ('citizens', 'Import'),
      ('colors', 'Dark theme'),
      ('keys', 'Keyboard shortcuts'),
      ('review', 'Go to Server'),
      ('create', 'New file'),
    ]) {
      await type(words);
      search().role('listbox', 'Results').option(RegExp('^${RegExp.escape(action)}')).mustExist();
    }
  });

  test('should search in one part with a tab, and count what fits in each', () async {
    await open();
    await type('bak');
    search().tab(RegExp('^Files')).tap();
    await page.settle();
    expect(search().tab(RegExp('^Files')).isSelected, isTrue);
    await type('no file is called this');
    search().text('No matches').mustExist();
  });

  test('should turn the mode and the theme, and open the lists', () async {
    await open();
    await type('Switch to Advanced');
    page.driver.press('Enter');
    await page.settle();
    expect(page.editor.advanced, isTrue);
    page.driver.press('Mod+k');
    await type('Light theme');
    page.driver.press('Enter');
    await page.settle();
    expect(page.editor.view.theme, ThemeChoice.light);
    page.driver.press('Mod+k');
    await type('Go to Shops');
    page.driver.press('Enter');
    await page.settle();
    expect(page.editor.view.list, (kind: DocumentKind.shop, conversations: false));
  });

  test('should work on Start with what is there', () async {
    page = await TestPage.open(address: '/');
    page.driver.press('Mod+k');
    await type('open');
    search().role('listbox', 'Results').option(RegExp('^Open folder')).mustExist();
    search().role('listbox', 'Results').option(RegExp('^New file')).mustBeGone();
  });

  test('should give the focus back to where it was', () async {
    await open();
    page.driver.press('Escape');
    await page.settle();
    expect(page.driver.focused.name, 'Search files and settings');
  });
}
