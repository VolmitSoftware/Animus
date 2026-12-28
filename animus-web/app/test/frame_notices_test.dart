import 'dart:async';

import 'package:animus_editor/frame/editor_scope.dart';
import 'package:animus_editor/frame/editor_theme.dart';
import 'package:animus_editor/frame/notices.dart';
import 'package:animus_editor/frame/toasts.dart' show codeBarId;
import 'package:animus_editor/logic/page/reminders.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui/arcane_ui.dart' show BoxArea, BoxStyle, Insets, Length;
import 'package:arcane_ui/workbench.dart' show WorkPage;
import 'package:test/test.dart';

import 'support/memory_host.dart';
import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';
const NamedFile baker = (key: 'npc:examples/shopkeeper', name: 'Baker');

/// Every reminder there is, by the facts that raise it.
const List<EditorFacts> causes = <EditorFacts>[
  EditorFacts(workspace: 'Town', unsaved: true, storageFull: true),
  EditorFacts(workspace: 'Town', unsaved: true),
  EditorFacts(workspace: 'Town', persistent: false),
  EditorFacts(workspace: 'Town', replaced: true),
  EditorFacts(server: 'Town', link: LinkState.otherTab),
  EditorFacts(server: 'Town', link: LinkState.pairingEnded, changes: 2),
  EditorFacts(server: 'Town', link: LinkState.refused, linkProblem: 'its key is another one'),
  EditorFacts(server: 'Town', link: LinkState.offline),
  EditorFacts(server: 'Town', link: LinkState.disconnected),
  EditorFacts(server: 'Town', unanswered: true, checkFailed: true),
  EditorFacts(server: 'Town', applyFailure: 'no answer'),
  EditorFacts(server: 'Town', tooLarge: <NamedFile>[baker]),
  EditorFacts(server: 'Town', bothChanged: <NamedFile>[baker]),
  EditorFacts(server: 'Town', broken: 1, tellsBlocked: true),
  EditorFacts(server: 'Town', notLoaded: 3),
  EditorFacts(server: 'Town', listProblem: 'no answer'),
  EditorFacts(workspace: 'Town', codeUnused: <NamedFile>[baker]),
  EditorFacts(nothingOpened: 'notes.zip holds no Animus files.'),
  EditorFacts(importOpen: true),
];

void main() {
  late TestPage page;

  tearDown(() => page.close());

  void draw(List<Reminder> all) => page.driver.show(
    EditorScope(
      editor: page.editor,
      child: WorkPage(theme: themeOf(page.editor), child: NoticeStrip(all)),
    ),
  );

  test('should say each reminder in words, with its act first and a way to put it aside only where that is allowed', () async {
    page = await TestPage.open(at: greeter);
    for (final EditorFacts facts in causes) {
      final Reminder each = reminders(facts).single;
      draw(<Reminder>[each]);
      page.driver.text(each.text).mustExist();
      page.driver.button(each.acts.first.label).mustExist();
      page.driver.button('Dismiss').exists ? expect(each.putAside, isTrue, reason: each.id) : expect(each.putAside, isFalse, reason: each.id);
      page.driver.mustBeSound();
    }
  });

  test('should show one at a time with the count of the others, and all of them on demand', () async {
    page = await TestPage.open(at: greeter);
    page.driver.run(() {
      page.editor.store.setCodeDraft(DocumentKind.npc, 'examples/greeter', '{');
      page.editor.view.change(() => page.editor.view.openImport = () {});
    });
    await page.settle();
    page.driver.text(RegExp('The code of Greeter')).mustExist();
    page.driver.text(RegExp('The import')).mustBeGone();
    page.driver.button('1 more').tap();
    page.driver.text(RegExp('The import')).mustExist();
    page.driver.mustBeSound();
  });

  test('should answer above the buttons at the lower edge of the work', () async {
    page = await TestPage.open(at: greeter, advanced: true);
    page.driver.button('Show code').tap();
    await page.settle();
    page.driver
      ..place('content', const BoxArea(300, 80, 800, 700))
      ..place(codeBarId, const BoxArea(300, 740, 800, 40));
    page.driver.run(() => page.editor.toasts.undoable('Deleted Baker'));
    await page.settle();
    final double height = page.editor.window.height;
    expect(page.driver.byId('toast').style.bottom, Length.px(height - 740 + 10));
    page.driver.place(codeBarId, const BoxArea(300, 300, 800, 40));
    page.driver.run(() => page.editor.toasts.undoable('Deleted Greeter'));
    await page.settle();
    expect(page.driver.byId('toast').style.bottom, Length.px(height - 780 + 10), reason: 'the bar is not at the edge any more');
  });

  test('should keep the search in the middle of the window where there is room for it', () async {
    page = await TestPage.open(at: greeter);
    final double width = page.editor.window.width;
    BoxStyle at(double left, double right) {
      page.driver.place('search-place', BoxArea(left, 0, right - left, 28));
      return page.driver.byId('search-place').style;
    }

    expect(at(200, width - 400).padding, const Insets.only(left: Length.px(200)));
    expect(at(400, width - 200).padding, const Insets.only(right: Length.px(200)));
    expect(at(200, 640).padding, const Insets.only(left: Length.px(20)), reason: 'it keeps its width');
  });

  test('should warn for as long as the browser keeps nothing', () async {
    page = await TestPage.open(hostOf: (String address, WorkspaceRecords records) => MemoryHost(address: '/', storage: false, folder: siteFolder), address: '/');
    page.driver.text(RegExp('This browser keeps nothing')).mustBeGone();
    unawaited(page.driver.run(() => page.editor.store.createWorkspace('Town')));
    await page.settle();
    page.driver.run(() => page.host.history.open(Uri.parse('/workspace/${page.editor.store.workspace!.id}')));
    await page.settle();
    page.driver.text('This browser keeps nothing. Export before you close the tab.').mustExist();
    page.driver.button('Export zip').first.mustExist();
  });

  test('should name a file whose code is typed but not used, and lead to that code', () async {
    page = await TestPage.open(at: '$greeter?view=code', advanced: true);
    page.driver.field(RegExp('^Code of')).edit('{ "name": ');
    await page.settle();
    page.driver.text(RegExp('^The code of Greeter is not used yet')).mustBeGone();
    page.driver.role('contentinfo').button(RegExp('problem')).mustBeGone();
    page.driver.text('The file ends early: a value is missing').mustExist();
    page.driver.role('radio', 'Simple').tap();
    await page.go('/npcs');
    page.driver.text(RegExp('^The code of Greeter is not used yet')).mustExist();
    page.driver.button('Open code').tap();
    await page.settle();
    expect(page.editor.advanced, isTrue, reason: 'Simple has no code view');
    expect(page.address, '$greeter?view=code');
    page.driver.button('Discard').tap();
    await page.settle();
    page.driver.text(RegExp('is not used yet')).mustBeGone();
  });

  test('should say on Start why a zip opened nothing, until it is put aside', () async {
    page = await TestPage.open(address: '/');
    page.driver.run(() => page.editor.view.change(() => page.editor.view.nothingOpened = 'notes.zip holds no Animus files.'));
    await page.settle();
    page.driver.text('notes.zip holds no Animus files.').mustExist();
    page.driver.button('Dismiss').tap();
    await page.settle();
    page.driver.text('notes.zip holds no Animus files.').mustBeGone();
  });

  test('should remind of an import that is not opened yet wherever somebody goes', () async {
    page = await TestPage.open(at: greeter);
    int opened = 0;
    page.driver.run(() => page.editor.view.change(() => page.editor.view.openImport = () => opened++));
    await page.settle();
    page.driver.text('The import is not opened yet.').mustExist();
    page.driver.button('Open workspace').tap();
    expect(opened, 1);
  });
}
