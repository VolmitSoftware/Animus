import 'dart:typed_data';

import 'package:animus_editor/host/picked_file.dart';
import 'package:animus_editor/logic/data_folder.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:arcane_ui/arcane_ui.dart' show PageFile;
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  test('should read documents and the pictures of packs and skins from a folder, nothing else', () {
    for (final String path in <String>['Animus/npcs/baker.json', 'Animus/pack/assets/town/textures/x.png', 'Animus/editor/skins/ab12.png']) {
      expect(folderFileIsRead(path), isTrue, reason: path);
    }
    for (final String path in <String>['world/region/r.0.0.mca', 'server-icon.png', 'Animus/data.db', 'plugins/Animus.jar']) {
      expect(folderFileIsRead(path), isFalse, reason: path);
    }
  });

  test('should open a picked folder and name the files that were left unread', () async {
    int read = 0;
    final PickedFolder folder = await PickedFolder.read(
      <PageFile>[
        for (final MapEntry<String, Uint8List> file in fixtureFiles('export').entries) PageFile.memory('Animus/${file.key}', file.value),
        PageFile('data.db', 9, () => throw StateError('read'), path: 'Animus/data.db'),
      ],
      onRead: (int count) => read = count,
    );
    expect(folder.name, 'Animus');
    expect(read, folder.files.length);
    expect(folder.listing['Animus/data.db'], isEmpty);
    expect(folder.files.containsKey('Animus/data.db'), isFalse);
    expect(openDataFolder(folder.listing, SharedSchemas.embedded).documents, isNotEmpty);
  });
}
