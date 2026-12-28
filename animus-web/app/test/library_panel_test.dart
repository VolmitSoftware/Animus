import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/library.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  PageFind library() => page.driver.role('tabpanel', 'Library');

  Future<void> open({bool advanced = false}) async {
    page = await TestPage.open(at: greeter, advanced: advanced);
    page.driver.tab('Library').tap();
    await page.settle();
  }

  test('should list the kinds with their counts, and say what Simple leaves out', () async {
    await open();
    library().button(RegExp('^Shops')).mustExist();
    library().button(RegExp('^Holograms')).mustExist();
    library().button(RegExp('in Advanced')).tap();
    await page.settle();
    expect(page.editor.advanced, isTrue);
    library().button(RegExp('in Advanced')).mustBeGone();
    page.driver.mustBeSound();
  });

  test('should open the list of a kind and go back to the kinds with the arrow key', () async {
    await open();
    library().button(RegExp('^Shops')).tap();
    await page.settle();
    library().heading('Shops').mustExist();
    final PageFind bakery = library().link(RegExp('^Bakery'))..focus();
    bakery.press('ArrowLeft');
    await page.settle();
    library().button(RegExp('^Shops')).mustExist();
    page.driver.heading('Greeter').mustExist();
  });

  test('should search a list and say how to see all of it again', () async {
    await open();
    library().button(RegExp('^Shops')).tap();
    await page.settle();
    library().field('Search shops').type('nothing like it');
    await page.settle();
    library().link(RegExp('^Bakery')).mustBeGone();
    library().text('No matches').mustExist();
    library().text(RegExp(' of ')).mustBeGone();
    library().button('Clear search').last.tap();
    await page.settle();
    library().link(RegExp('^Bakery')).mustExist();
  });

  test('should do from the menu of a row what the file can', () async {
    await open();
    library().button(RegExp('^Shops')).tap();
    await page.settle();
    library().link(RegExp('^Bakery')).secondaryTap();
    for (final String name in <String>['Open', 'Duplicate', 'Delete']) {
      page.driver.menuItem(RegExp('^$name')).mustExist();
    }
    page.driver.menuItem('Delete').tap();
    await page.settle();
    expect(page.json(DocumentKind.shop, 'shop:bakery'), isNull);
    page.driver.text('Deleted Bakery').mustExist();
    page.driver.role('status').button('Undo').tap();
    await page.settle();
    expect(page.json(DocumentKind.shop, 'shop:bakery'), isNotNull);
  });

  test('should delete a file with the key and give another id with F2', () async {
    await open();
    library().button(RegExp('^Holograms')).tap();
    await page.settle();
    List<String> holograms() => <String>[for (final LibraryEntry entry in page.editor.store.library(DocumentKind.hologram)) entry.id];
    final String id = holograms().single;
    library().link().focus();
    page.driver.press('F2');
    await page.settle();
    page.driver.focused.edit('board');
    page.driver.press('Enter');
    await page.settle();
    expect(holograms(), <String>[id.replaceFirst(RegExp(r'[^:]+$'), 'board')]);
    library().link().focus();
    page.driver.press('Delete');
    await page.settle();
    expect(holograms(), isEmpty);
  });

  test('should offer New where a kind has no files', () async {
    await open(advanced: true);
    library().button(RegExp('^Quests')).tap();
    await page.settle();
    library().text('No quests yet').mustExist();
    library().button('New quest').last.tap();
    await page.settle();
    page.driver.dialog().mustExist();
  });

  test('should open the kinds with one file at once', () async {
    await open(advanced: true);
    library().button(RegExp('^Presets')).tap();
    await page.settle();
    page.driver.dialog().mustExist();
  });
}
