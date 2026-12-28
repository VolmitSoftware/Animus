// The files behind the character on the start page, which open unchecked.
import 'package:animus_editor/logic/data_folder.dart';
import 'package:animus_editor/logic/offline/starter_workspace.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/screens/start/examples.dart';
import 'package:test/test.dart';

void main() {
  test('should hold the documents that the workspace of the examples opens with', () {
    final DataFolderResult opened = openDataFolder(starterWorkspaceFiles(), SharedSchemas.embedded);
    expect(opened.upgraded, isEmpty);
    expect(<String>[for (final AnimusDocument each in Example.files.documents) '${each.kind} ${each.id}']..sort(), <String>[for (final AnimusDocument each in opened.documents) '${each.kind} ${each.id}']..sort());
    for (final AnimusDocument each in opened.documents) {
      expect(Example.files.document(each.kind, each.id)!.json, each.json, reason: each.path);
    }
  });
}
