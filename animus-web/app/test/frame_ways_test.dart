import 'dart:async';

import 'package:animus_editor/frame/editor_scope.dart' show fileNameId;
import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/frame/library/file_list.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'screens/cast/cast.dart';
import 'support/page.dart';

/// Where somebody is after a file came or went, and what has the focus then.
void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> open(String at, {bool advanced = false}) async => page = await TestPage.open(
        at: at,
        advanced: advanced,
        files: filesOf(<String, Object?>{
          for (final (String folder, String id) in const <(String, String)>[('harbor', 'dockhand'), ('harbor', 'ferryman'), ('town', 'baker'), ('town', 'guard')]) 'npcs/$folder/$id.json': npcOf(id, folder: folder),
          'shops/town/bakery.json': <String, Object?>{'schemaVersion': 1, 'id': 'town:bakery', 'title': 'Bakery', 'offers': <Object?>[]},
          'gui/holograms/town/sign.json': <String, Object?>{'schemaVersion': 1, 'id': 'town:sign', 'lines': <Object?>[<String, Object?>{'text': 'Welcome'}]},
        }),
      );

  bool onName() => page.editor.window.holdsFocus(fileNameId);

  Future<void> act(Future<void> Function() work) async {
    page.driver.run(() => unawaited(work()));
    await page.settle();
  }

  test('should go to the next NPC of the folder after a delete, and back with Undo', () async {
    await open('/npc/harbor%2Fferryman?tab=look');
    page.driver.field('Find a setting').focus();
    await act(() => page.editor.actions.delete(DocumentKind.npc, 'harbor/ferryman'));
    expect(page.address, startsWith('/npc/harbor%2Fdockhand'), reason: 'the last of a folder gives way to the one before it');
    expect(onName(), isTrue);
    page.driver.button('Undo').tap();
    await page.settle();
    expect(page.address, startsWith('/npc/harbor%2Fferryman?tab=look'));
    expect(onName(), isTrue);
  });

  test('should open a new file again when it comes back with Redo', () async {
    await open('/npc/town%2Fbaker');
    page.driver.button('New NPC').first.tap();
    await page.settle();
    page.driver.dialog().field('Name').edit('Miller');
    await page.settle();
    page.driver.dialog().button(RegExp('^Create')).tap();
    await page.settle();
    page.driver.heading('Miller').mustExist();
    expect(onName(), isTrue, reason: 'the dialog gives the focus to the file, not to its button');
    final String made = page.address;
    await act(page.editor.actions.undo);
    page.driver.heading('Miller').mustBeGone();
    expect(page.driver.focused.exists, isTrue);
    await act(page.editor.actions.redo);
    expect(page.address, made);
    expect(onName(), isTrue);
  });

  test('should end Redo and the answer with its Undo at the next edit', () async {
    await open('/npc/town%2Fbaker');
    await act(() => page.editor.actions.delete(DocumentKind.npc, 'town/guard'));
    page.driver.text('Deleted Guard').mustExist();
    await act(page.editor.actions.undo);
    page.driver.text(RegExp('^Undone')).mustExist();
    page.driver.field('Name').edit('Miller');
    page.driver.pump();
    expect(page.driver.role('banner').button('Redo').isDisabled, isTrue);
    page.driver.text(RegExp('^Undone')).mustBeGone();
    await page.settle();
    expect(page.editor.store.canRedo, isFalse);
  });

  test('should keep the frame at a wrong address of the workspace', () async {
    await open('/holograms');
    page.driver.text('This page does not exist').mustExist();
    page.driver.tab('NPCs').mustExist();
    page.driver.button('Show NPCs').tap();
    await page.settle();
    page.driver.heading('Baker').mustExist();
  });

  test('should turn the Library to the list of the file that opens', () async {
    await open('/npc/town%2Fbaker');
    await act(() async => page.editor.actions.open(DocumentKind.shop, 'town:bakery'));
    expect(page.editor.view.side, SideTab.library);
    page.driver.role('tabpanel', 'Library').link(RegExp('^Bakery')).mustExist();
    await page.back();
    expect(page.editor.view.side, SideTab.npcs);
    page.driver.run(() => page.editor.actions.showSide(SideTab.library));
    await page.go('/npc/town%2Fbaker?tab=look');
    expect(page.editor.view.side, SideTab.library, reason: 'another tab of the same file turns nothing');
  });

  test('should mark no tab of the form while the code stands in its place', () async {
    await open('/npc/town%2Fbaker?view=code', advanced: true);
    expect(page.driver.role('tablist', RegExp('^Parts of')).tab().all.where((PageFind each) => each.isSelected), isEmpty);
  });

  test('should keep the focus in the Library on the way into a list and back', () async {
    await open('/npc/town%2Fbaker');
    page.driver.run(() => page.editor.actions.showSide(SideTab.library));
    await page.settle();
    page.driver.button(RegExp('^Shops')).tap();
    await page.settle();
    expect(page.editor.window.holdsFocus(FileList.nameId), isTrue);
    page.driver.button(RegExp('^Back')).first.tap();
    await page.settle();
    expect(page.editor.window.holdsFocus('kind-shop'), isTrue);
  });

  test('should keep the focus on the page when the first New NPC is left', () async {
    page = await TestPage.open(at: '/new/npc', files: filesOf(const <String, Object?>{}));
    page.driver.dialog().mustExist();
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog().mustBeGone();
    expect(page.driver.focused.exists, isTrue);
  });

  test('should lead B to the open NPC', () async {
    await open('/npc/town%2Fguard');
    page.driver.press('b');
    await page.settle();
    expect(page.driver.focused.name, 'Guard');
    page.driver.field('Search NPCs').edit('dock');
    await page.settle();
    page.editor.window.focus('content');
    page.driver.press('b');
    await page.settle();
    expect(page.driver.focused.name, 'Dockhand', reason: 'the open one is filtered out');
  });
}
