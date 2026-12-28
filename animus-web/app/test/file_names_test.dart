import 'package:animus_editor/logic/page/file_names.dart';
import 'package:animus_editor/logic/page/library_groups.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

void main() {
  test('should make the last part of an id from a name and keep what stands before it', () {
    expect(idWithName('town:old', 'New sign'), 'town:new-sign');
    expect(idWithName('town:signs/old', ' North  gate! '), 'town:signs/north-gate');
    expect(idWithName('examples/greeter', 'Ünal 2'), 'examples/nal-2');
  });

  test('should group ids by their namespace, or by their folder', () {
    expect(folderOfId('town:signs/old'), 'town');
    expect(folderOfId('town/market/baker'), 'town/market');
    expect(folderOfId('greeter'), '');
  });

  test('should list every kind of file once in the Library, apart from NPCs, with the conversations beside the behaviors', () {
    final List<LibraryRowKind> rows = <LibraryRowKind>[for (final (String _, List<LibraryRowKind> kinds) in libraryGroups) ...kinds];
    expect(rows.toSet(), hasLength(rows.length));
    expect(<DocumentKind>{for (final LibraryRowKind row in rows) row.kind}, <DocumentKind>{...DocumentKind.values}..remove(DocumentKind.npc));
    expect(rows.where((LibraryRowKind row) => row.conversations).single.kind, DocumentKind.behavior);
    expect(<String>{for (final LibraryRowKind row in rows) libraryLabel(row)}, hasLength(rows.length));
  });
}
