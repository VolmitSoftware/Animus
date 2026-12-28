import 'dart:async';

import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/cast/cast_work.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:test/test.dart';

import 'support/held_records.dart';
import 'support/memory_host.dart';
import 'support/page.dart';

/// What happens to a file while the browser still stores the last edit.
void main() {
  late TestPage page;
  late HeldRecords records;

  Future<void> let() async {
    for (int turn = 0; turn < 8; turn++) {
      records.letAll();
      await page.settle();
    }
  }

  setUp(() async {
    page = await TestPage.open(
      at: '/npc/examples%2Fgreeter',
      hostOf: (String address, WorkspaceRecords of) => MemoryHost(address: address, records: records = HeldRecords(of), folder: siteFolder),
    );
  });

  tearDown(() => page.close());

  Object? nameOf(String id) => (page.json(DocumentKind.npc, id) as Map<String, Object?>?)?['name'];

  final Map<String, (String, void Function())> moves = <String, (String, void Function())>{
    'another id': ('examples/doorman', () => unawaited(page.editor.actions.changeId(DocumentKind.npc, 'examples/greeter', 'examples/doorman'))),
    'another folder': ('inn/greeter', () => unawaited(CastWork(page.editor).move(<String>['examples/greeter'], 'inn'))),
  };
  for (final MapEntry<String, (String, void Function())> each in moves.entries) {
    test('should take the name along that was typed before a file gets ${each.key}', () async {
      page.driver.field('Name').edit('Typed just now');
      page.driver.run(each.value.$2);
      await let();
      expect(nameOf('examples/greeter'), isNull);
      expect(nameOf(each.value.$1), 'Typed just now');
      expect(page.editor.file?.documentId, each.value.$1);
    });
  }

  final Map<String, void Function()> leaves = <String, void Function()>{
    ...moves.map((String name, (String, void Function()) move) => MapEntry<String, void Function()>('gets $name', move.$2)),
    'is deleted': () => unawaited(page.editor.actions.delete(DocumentKind.npc, 'examples/greeter')),
    'is deleted with others': () => unawaited(CastWork(page.editor).delete(<String>['examples/greeter', 'examples/guard'])),
  };
  for (final MapEntry<String, void Function()> each in leaves.entries) {
    test('should leave the file open that a person went to while another one ${each.key}', () async {
      final String other = page.editor.store.workspace!.documents.firstWhere((AnimusDocument document) => document.kind == DocumentKind.behavior).id;
      page.driver.run(each.value);
      await page.settle(const Duration(milliseconds: 100));
      page.driver.run(() => page.editor.actions.open(DocumentKind.behavior, other));
      await let();
      expect(nameOf('examples/greeter'), isNull);
      expect(page.editor.file?.documentId, other);
      expect(page.address, startsWith('/behavior/'));
    });
  }
}
