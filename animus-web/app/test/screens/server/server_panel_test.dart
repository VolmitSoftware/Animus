import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/edit_source.dart';
import '../../support/live_page.dart';
import '../../support/page.dart';

const String guard = '/npc/town%2Fguard';

void main() {
  late LivePage live;
  TestPage page() => live.page;

  tearDown(() => live.close());

  Future<void> tap(PageFind control) async {
    control.tap();
    await page().settle();
  }

  PageFind side() => page().driver.role('tabpanel', RegExp('^Server'));

  /// Opens the Server tab with [edit] made to the guard first.
  Future<void> open({Map<String, Object?> edit = const <String, Object?>{}, bool advanced = false, double width = 1440}) async {
    live = await LivePage.open(at: guard, advanced: advanced, width: width);
    if (edit.isNotEmpty) await write(edit, on: page());
    page().editor.actions.showServer();
    await page().settle();
  }

  test('should name what is not applied with its fields, and what was applied after it', () async {
    await open();
    side().text('No changes yet').mustExist();
    page().driver.mustBeSound();
    await write(<String, Object?>{'name': 'Watchman'}, on: page());
    side().heading('Not applied').mustExist();
    side().button(RegExp('^Watchman')).mustExist();
    expect(side().button(RegExp('^Watchman')).words, contains('Name'));
    await tap(page().driver.role('banner').button(RegExp('^Apply')));
    expect(source(live, 'npc:town/guard')['name'], 'Watchman');
    side().heading('Not applied').mustBeGone();
    side().role('group', 'Applied').role('group', RegExp('^Watchman')).mustExist();
    page().driver.text('Everything applied').mustBeGone();
  });

  test('should put a file with a problem under what has to be fixed, and lead to the field', () async {
    await open(edit: <String, Object?>{'type': 'nothing here'});
    side().heading('Fix before Apply').mustExist();
    await tap(side().button(RegExp('^Guard')));
    expect(page().address, startsWith('/npc/town'));
    side().button(RegExp('^Guard')).secondaryTap();
    await tap(page().driver.menuItem('Discard changes'));
    side().text('No changes yet').mustExist();
  });

  test('should compare a change with the server and take it back there', () async {
    await open(edit: <String, Object?>{'name': 'Watchman'});
    await tap(side().button(RegExp('^Watchman')));
    page().driver.heading('Compare Watchman').mustExist();
    final PageFind main = page().driver.role('main');
    main.text('Watchman').mustExist();
    main.text('Guard').mustExist();
    page().driver.mustBeSound();
    await tap(main.button('Discard changes'));
    expect((page().json(DocumentKind.npc, 'town/guard')! as Map<String, Object?>)['name'], 'Guard');
    page().driver.heading(RegExp('^Compare')).mustBeGone();
  });

  Future<void> clash({bool advanced = false, double width = 1440}) async {
    await open(edit: <String, Object?>{'name': 'Watchman'}, advanced: advanced, width: width);
    live.server.put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Sentinel', x: 9.5));
    page().driver.press('Mod+s');
    await page().settle();
  }

  for (final bool takes in <bool>[false, true]) {
    test('should ${takes ? 'take the version of the server' : 'keep mine'} from the row of a file that both sides changed', () async {
      await clash();
      side().heading('Changed on the server').mustExist();
      final PageFind row = side().button(RegExp('^Watchman|^Guard|^Sentinel')).first..secondaryTap();
      row.mustExist();
      await tap(page().driver.menuItem(takes ? 'Take server' : 'Keep mine'));
      side().heading('Changed on the server').mustBeGone();
      expect((page().json(DocumentKind.npc, 'town/guard')! as Map<String, Object?>)['name'], takes ? 'Sentinel' : 'Watchman');
      if (takes) return side().text('No changes yet').mustExist();
      await tap(page().driver.role('banner').button(RegExp('^Apply')));
      expect(source(live, 'npc:town/guard')['name'], 'Watchman');
    });
  }

  test('should mix both versions field by field', () async {
    await clash();
    await tap(side().button(RegExp('^Watchman|^Guard|^Sentinel')).first);
    page().driver.heading(RegExp('^Compare')).mustExist();
    final PageFind main = page().driver.role('main');
    main.heading('Changed on both sides').mustExist();
    main.heading('Changed on one side').mustExist();
    main.role('radio', RegExp('^Yours')).mustExist();
    expect(page().driver.role('banner').button(RegExp('^Apply')).exists, isTrue);
    await tap(main.role('radio', RegExp('^Server')));
    expect(main.role('radio', RegExp('^Server')).isChecked, isTrue);
    main.role('radio', RegExp('^Server')).press('ArrowLeft');
    await page().settle();
    expect(main.role('radio', RegExp('^Yours')).isChecked, isTrue);
    expect(page().driver.focused.name, startsWith('Yours'));
    await tap(main.role('radio', RegExp('^Server')));
    page().driver.mustBeSound();
    await tap(main.button(RegExp('^Use this mix')));
    final Map<String, Object?> npc = page().json(DocumentKind.npc, 'town/guard')! as Map<String, Object?>;
    expect(npc['name'], 'Sentinel');
    expect((npc['position']! as Map<String, Object?>)['x'], 9.5);
  });

  test('should show the two versions under each other on a phone', () async {
    await clash(width: 390);
    await tap(page().driver.button(RegExp('^Watchman|^Guard|^Sentinel')).first);
    page().driver.heading(RegExp('^Compare')).mustExist();
    page().driver.button('Keep mine').mustExist();
    page().driver.button('Take server').mustExist();
    page().driver.mustBeSound();
  });

  test('should show a preview with its end, and end it', () async {
    await open(edit: <String, Object?>{'name': 'Watchman'}, advanced: true);
    await tap(side().button('Preview in game'));
    final PageFind line = side().text(RegExp('^Shown to you only until ')).exists ? side().button('End preview') : side().text(RegExp('^The preview '));
    line.mustExist();
    if (side().button('End preview').exists) await tap(side().button('End preview'));
    side().button('End preview').mustBeGone();
  });

  test('should let the server check, keep a note with the change and undo an apply there', () async {
    await open(edit: <String, Object?>{'name': 'Watchman'}, advanced: true);
    await tap(side().button('Check'));
    page().driver.text(RegExp('accept|No problems', caseSensitive: false)).mustExist();
    side().field('Change note').edit('Night shift');
    await tap(page().driver.role('banner').button(RegExp('^Apply')));
    final Object? sent = live.network.sent.lastWhere(((ConnectionPath, ApiRequest) each) => each.$2.path == '/v1/changes').$2.body;
    expect('$sent', contains('Night shift'));
    expect(page().editor.view.changeNote, isEmpty);
    side().role('group', RegExp('^Watchman|^Guard')).last.secondaryTap();
    page().driver.menuItem('Copy change id').mustExist();
    await tap(page().driver.menuItem('Undo on the server'));
    await tap(page().driver.dialog().button(RegExp('^Undo')).last);
    expect(source(live, 'npc:town/guard')['name'], 'Guard');
    await tap(side().button('Activity'));
    page().driver.mustBeSound();
  });
}

Map<String, Object?> source(LivePage live, String key) => live.server.documents[key]!['source']! as Map<String, Object?>;

/// Changes the guard as its form does.
Future<void> write(Map<String, Object?> edit, {required TestPage on}) async {
  final Map<String, Object?> guard = on.json(DocumentKind.npc, 'town/guard')! as Map<String, Object?>;
  on.driver.run(() => unawaited(on.editor.store.editSource(DocumentKind.npc, 'town/guard', jsonEncode(<String, Object?>{...guard, ...edit}))));
  await on.settle();
}
