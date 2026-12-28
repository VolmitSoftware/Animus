import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'screens/behaviors/town.dart' hide filesOf;
import 'screens/moves/moves.dart';
import 'support/held_records.dart';
import 'support/memory_host.dart';
import 'support/page.dart';

/// A page whose edits are built before they are stored, as in a browser.
Future<(TestPage, HeldRecords)> openHeld(JsonMap files, String at) async {
  late final HeldRecords records;
  final TestPage page = await TestPage.open(
    files: filesOf(files),
    at: at,
    advanced: true,
    hostOf: (String address, WorkspaceRecords made) => MemoryHost(address: address, records: records = HeldRecords(made), folder: siteFolder),
  );
  return (page, records);
}

/// Types [text], and looks at the field before and after each letter is
/// stored.
Future<void> typeKeys(TestPage page, HeldRecords records, String field, String text) async {
  for (final String key in text.split('')) {
    final PageFind box = page.driver.field(field);
    final String now = '${box.value}$key';
    box.type(key);
    page.driver.pump();
    expect(box.value, now);
    records.letAll();
    await page.settle();
    expect(box.isFocused, isTrue);
  }
}

void main() {
  test('should keep the order of the letters when a description of a recording is typed', () async {
    final (TestPage page, HeldRecords records) = await openHeld(<String, Object?>{'recordings/loop.json': recordingOf('loop')}, '/recording/loop');
    addTearDown(page.close);
    await typeKeys(page, records, 'Description', 'To the well');
    expect(page.driver.field('Description').value, 'To the well');
    expect(asMap(page.json(DocumentKind.recording, 'loop'))['description'], 'To the well');
  });

  test('should keep the order of the letters when a list is typed one a line', () async {
    final (TestPage page, HeldRecords records) = await openHeld(<String, Object?>{
      'npcs/town/guard.json': npcOf('Guard', more: const <String, Object?>{
        'viewers': <String, Object?>{
          'groups': <String>['a'],
        },
      }),
    }, '/npc/town%2Fguard?tab=look');
    addTearDown(page.close);
    page.driver.button(RegExp('^Who sees it')).tap();
    await page.settle();
    await typeKeys(page, records, 'Permission groups', 'bc\nd');
    expect(page.driver.field('Permission groups').value, 'abc\nd');
    expect(asMap(asMap(page.json(DocumentKind.npc, 'town/guard'))['viewers'])['groups'], <String>['abc', 'd']);
  });

  test('should keep the focus when what is typed ends a conversation', () async {
    final (TestPage page, HeldRecords records) = await openHeld(<String, Object?>{
      'behaviors/town/talk.json': behavior('town:talk', steps: <Object?>[say('Hello.')]),
    }, '/behavior/town%3Atalk?tab=steps');
    addTearDown(page.close);
    page.driver.button(RegExp('^On right-click')).tap();
    await page.settle();
    await typeKeys(page, records, 'Consume', 'ab');
    page.driver.role('tab', 'Conversation').mustBeGone();
  });

  test('should keep the focus when a value gets its first letter', () async {
    final (TestPage page, HeldRecords records) = await openHeld(<String, Object?>{
      'behaviors/town/talk.json': behavior('town:talk', steps: <Object?>[
        <String, Object?>{
          'type': 'action',
          'capability': 'animus:set-flag',
          'arguments': <String, Object?>{'name': 'met'},
        },
      ]),
    }, '/behavior/town%3Atalk?tab=steps');
    addTearDown(page.close);
    page.driver.button(RegExp('^Set flag met')).tap();
    await page.settle();
    await typeKeys(page, records, 'Value', 'ab');
    expect(page.driver.field('Value').value, 'ab');
  });
}
