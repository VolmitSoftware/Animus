import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/logic/data_folder_export.dart';
import 'package:animus_editor/screens/rig/rig_files.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/page.dart';

/// A file that was moved or locked after it was picked.
PageFile _locked(String path) => PageFile(path.split('/').last, 9, () => Stream<List<int>>.error('NotReadableError: The requested file could not be read'), path: path);

/// Files that come from the computer and go there.
void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> run(void Function() act) async {
    page.driver.run(act);
    await page.settle();
  }

  void says(String text) => page.driver.text(RegExp(RegExp.escape(text))).mustExist();

  group('a file that the browser cannot read', () {
    const String why = 'could not be read (NotReadableError). Pick it again';

    test('should be named when a folder or a zip is opened', () async {
      page = await TestPage.open(address: '/');
      for (final PageFile file in <PageFile>[_locked('Animus/npcs/town/baker.json'), _locked('town.zip')]) {
        await run(() => unawaited(page.editor.actions.openPicked(<PageFile>[file])));
        says('${file.name} $why');
        expect(page.editor.view.reading, isNull, reason: 'the buttons rest no longer');
      }
    });

    test('should be named when a Gloss bundle or a model is imported', () async {
      page = await TestPage.open();
      for (final (String, Future<void> Function()) way in <(String, Future<void> Function())>[('town.json', page.editor.actions.importGloss), ('drake.bbmodel', page.editor.actions.importModel)]) {
        page.driver.desk.picks.add(<PageFile>[_locked(way.$1)]);
        await run(() => unawaited(way.$2()));
        says('Not imported: ${way.$1} $why');
      }
    });

    for (final (String source, String button, String path) in <(String, String, String)>[
      ('^Denizen', 'Choose folder: Folder', 'Denizen/scripts/town.dsc'),
      ('^Shopkeepers', 'Choose: save.yml', 'save.yml'),
      ('^Citizens', 'Choose: saves.yml', 'saves.yml'),
    ]) {
      test('should be named in the import, which goes on afterwards: $path', () async {
        page = await TestPage.open(address: '/citizens');
        page.driver.button(RegExp(source)).tap();
        await page.settle();
        page.driver.desk.picks.add(<PageFile>[_locked(path)]);
        page.driver.button(button).tap();
        await page.settle();
        says('${path.split('/').last} $why');
        expect(page.driver.button(button).isDisabled, isFalse);
      });
    }

    test('should be named when it is dropped on the import', () async {
      page = await TestPage.open(address: '/citizens');
      for (final String path in <String>['Denizen/scripts/town.dsc', 'save.yml', 'saves.yml']) {
        page.driver.dropFiles(<PageFile>[_locked(path)]);
        await page.settle();
        says('${path.split('/').last} $why');
      }
    });
  });

  test('should name a Gloss bundle after its workspace, with dashes', () async {
    expect(fileStem('My Town', 'animus'), 'my-town');
    expect(fileStem(' "Harbor" SMP! ', 'animus'), 'harbor-smp');
    expect(fileStem('Замок', 'animus'), 'animus');
  });

  test('should open a zip that is dropped on an open workspace, and refuse a picture', () async {
    page = await TestPage.open();
    final String before = page.editor.store.workspace!.id;
    page.driver.dropFiles(<PageFile>[PageFile.memory('photo.jpg', Uint8List(3))]);
    await page.settle();
    says('photo.jpg is no zip');
    expect(page.editor.store.workspace!.id, before);
    final Uint8List zip = zipFiles(<String, Uint8List>{
      'npcs/harbor/ferryman.json': utf8.encode(jsonEncode(<String, Object?>{'schemaVersion': 2, 'id': 'ferryman', 'group': 'harbor', 'name': 'Ferryman', 'type': 'minecraft:villager'})),
    });
    page.driver.dropFiles(<PageFile>[PageFile.memory('harbor.zip', zip)]);
    await page.settle();
    expect(page.editor.store.workspace!.name, 'harbor');
    expect(page.editor.store.workspace!.id, isNot(before));
  });

  test('should say where a download is unzipped', () async {
    page = await TestPage.open();
    await run(() => unawaited(page.editor.actions.exportZip()));
    says('Saved town.zip, 10 files. Unzip over plugins/Animus');
  });

  test('should name every file that a rig misses', () async {
    page = await TestPage.open(files: <String, Uint8List>{
      'rigs/town/drake.json': utf8.encode(jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'id': 'town:drake',
        'bones': <Object?>[
          for (final String bone in <String>['head', 'body', 'tail'])
            <String, Object?>{
              'id': bone,
              'visual': <String, Object?>{'type': 'item', 'item': <String, Object?>{'id': 'minecraft:paper', 'components': '[item_model="animus:rig/$bone"]'}},
            },
        ],
      })),
    });
    await run(() => unawaited(downloadRig(page.editor, 'town:drake')));
    says('Not here: ');
    for (final String bone in <String>['head', 'body', 'tail']) {
      says('rig/$bone');
    }
    says('Unzip into plugins/Animus');
  });
}
