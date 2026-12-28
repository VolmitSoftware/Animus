import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/zip.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/editor_store.dart' show StoreLibrary;
import 'package:animus_editor/state/library.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../fixtures.dart';
import '../../support/fake_transport.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';

PageFile _fixture(String path, [String? as]) => PageFile.memory(as ?? path.split('/').last, File('${schemaDirectory.path}/fixtures/$path').readAsBytesSync());

/// A server that converts what it is sent, as the plugin answers.
final class ImportServer {
  final List<(String, int)> uploads = <(String, int)>[];
  Map<String, Object?>? staged;
  String state = 'none';

  static const String id = 'abcdefabcdefabcdefabcdefabcdefabcdefabcdefabcdefabcdefabcdefabcd';

  ApiResponse answer(ApiRequest request) {
    final Uri uri = Uri.parse(request.path);
    if (!uri.path.startsWith('/v1/imports')) return const ApiResponse(200, <String, Object?>{'documents': <Object?>[]});
    if (request.method == 'POST' && uri.path == '/v1/imports') {
      uploads.add((uri.queryParameters['file']!, request.bytes!.length));
    } else if (uri.path.endsWith('/stage')) {
      staged = request.body! as Map<String, Object?>;
      state = 'staged';
    } else if (uri.path.endsWith('/apply')) {
      state = 'applied';
    } else if (uri.path.endsWith('/rollback')) {
      state = 'rolled-back';
    }
    return ApiResponse(200, <String, Object?>{
      'state': state,
      if (state != 'none') 'citizens': <String, Object?>{'importId': id},
      'lines': <Object?>['Converted 6 records.'],
      if (state == 'applied') 'npcs': 6,
      'commandNamespaces': <Object?>['essentials'],
      'reports': <String, Object?>{
        if (state != 'none')
          'citizens': <String, Object?>{
            'records': 6,
            'valid': 5,
            'skins': 2,
            'issues': <Object?>['3: no location'],
          },
      },
    });
  }
}

void main() {
  late TestPage page;
  late FakeNetwork network;
  late ImportServer server;

  tearDown(() => page.close());

  Future<void> open({String address = '/citizens', double width = 1440, bool advanced = false, bool paired = false, List<String> scopes = const <String>['read', 'import']}) async {
    server = ImportServer();
    network = FakeNetwork(serverHandler(rest: server.answer));
    page = await TestPage.open(
      address: address,
      width: width,
      advanced: advanced,
      hostOf: (String address, WorkspaceRecords records) {
        final MemoryHost host = MemoryHost(address: address, records: records, folder: siteFolder, transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url));
        if (paired) {
          ServerProfileStore(local: host.settings, session: host.visit)
            ..save(const <ServerProfile>[profile])
            ..saveToken(profile, ServerToken(token: 'anm_tok.secret', tokenId: 'tok', scopes: scopes, expiresAt: DateTime.utc(2030)));
        }
        return host;
      },
    );
  }

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  Future<void> choose(String button, List<PageFile> files) async {
    page.driver.desk.picks.add(files);
    await tap(page.driver.button(button));
  }

  Future<void> convertCitizens() async {
    await tap(page.driver.button(RegExp('^Citizens')));
    await choose('Choose: saves.yml', <PageFile>[_fixture('citizens/traits.yml', 'saves.yml')]);
    await tap(page.driver.button('Convert'));
    await page.driver.until(() => page.driver.heading(RegExp('Review')).exists);
    await page.settle();
  }

  test('should lead from a Citizens save to a workspace with its NPCs', () async {
    await open();
    expect(page.driver.button(RegExp('Files')).isDisabled, isTrue);
    await tap(page.driver.button(RegExp('^Citizens')));
    page.driver.heading('Files from Citizens').mustExist();
    expect(page.driver.focused.name, 'Files from Citizens');
    expect(page.driver.button('Convert').isDisabled, isTrue);
    page.driver.text('Choose saves.yml first.').mustExist();
    await choose('Choose: saves.yml', <PageFile>[_fixture('citizens/traits.yml', 'saves.yml')]);
    page.driver.text(RegExp(r'^saves\.yml, .*B$')).mustExist();
    await tap(page.driver.button('Convert'));
    page.driver.heading('Review').mustExist();
    page.driver.text(RegExp(r'NPCs?,? .*skin')).mustExist();
    page.driver.button(RegExp('^NPCs')).mustExist();
    page.driver.text('Guard Captain').mustExist();
    page.driver.mustBeSound();
    await tap(page.driver.button('Next'));
    page.driver.heading('Result').mustExist();
    await tap(page.driver.button('Open workspace'));
    expect(page.editor.store.workspace?.name, contains('Citizens'));
    expect(page.editor.store.library(DocumentKind.npc), isNotEmpty);
    expect(page.driver.text(RegExp('^Opened ')).exists, isTrue);
    expect(page.editor.view.openImport, isNull);
  });

  test('should say in Advanced what became of the fields, and give the bundle', () async {
    await open(advanced: true);
    await convertCitizens();
    for (final String table in <String>['Counts', 'Fields by status', 'Traits', 'Body types']) {
      page.driver.button(table).mustExist();
    }
    await tap(page.driver.button('Counts'));
    page.driver.text('Records').mustExist();
    await tap(page.driver.button('Next'));
    await tap(page.driver.button('Download the Citizens bundle'));
    expect(page.driver.desk.saved.single.name, matches(r'^animus-citizens-import-[0-9a-f]{12}\.zip$'));
    await tap(page.driver.button('Export zip'));
    final Map<String, Uint8List> files = readZip(await page.driver.desk.saved.last.bytes());
    expect(files.keys.any((String path) => path.startsWith('npcs/')), isTrue);
    await tap(page.driver.button('Copy warnings'));
    expect(page.driver.window.clipboard, isNotEmpty);
  });

  test('should refuse a file that is no save and say what to do', () async {
    await open();
    await tap(page.driver.button(RegExp('^Citizens')));
    await choose('Choose: saves.yml', <PageFile>[PageFile.memory('saves.yml', utf8.encode('hello: ['))]);
    await tap(page.driver.button('Convert'));
    page.driver.text(RegExp(r'Choose the unedited Citizens saves\.yml again\.$')).mustExist();
    page.driver.heading('Files from Citizens').mustExist();
    expect(page.driver.button('Convert').isDisabled, isFalse);
  });

  test('should check the world mappings while they are typed', () async {
    await open();
    await tap(page.driver.button(RegExp('^Citizens')));
    await choose('Choose: saves.yml', <PageFile>[_fixture('citizens/traits.yml', 'saves.yml')]);
    await tap(page.driver.button('World mappings'));
    page.driver.field('Renamed worlds').edit('legacy');
    await page.settle();
    expect(page.driver.button('Convert').isDisabled, isTrue);
    page.driver.field('Renamed worlds').edit('legacy=world');
    await page.settle();
    expect(page.driver.button('Convert').isDisabled, isFalse);
  });

  test('should convert shops with their Citizens links, and keep what is converted for a second source', () async {
    await open();
    await tap(page.driver.button(RegExp('^Shopkeepers')));
    await choose('Choose: save.yml', <PageFile>[_fixture('shopkeepers/admin.yml', 'save.yml')]);
    await choose('Choose: Citizens save', <PageFile>[_fixture('shopkeepers/admin-citizens.yml', 'saves.yml')]);
    await tap(page.driver.button('Convert'));
    page.driver.text(RegExp(r'\d+ shops')).mustExist();
    await tap(page.driver.button('Next'));
    await tap(page.driver.button('Add a source'));
    page.driver.heading('Source').mustExist();
    await tap(page.driver.button(RegExp('^Citizens')));
    await tap(page.driver.button('Convert'));
    await tap(page.driver.button('Next'));
    page.driver.text(RegExp(r'\d+ shops')).mustExist();
    page.driver.text(RegExp(r'\d+ NPCs')).mustExist();
  });

  test('should read a Denizen folder and count what it holds', () async {
    await open();
    await tap(page.driver.button(RegExp('^Denizen')));
    final Directory town = Directory('${schemaDirectory.path}/fixtures/denizen/town/Denizen');
    await choose('Choose folder: Folder', <PageFile>[
      for (final File file in town.listSync(recursive: true).whereType<File>()) PageFile.memory('Denizen/${file.path.substring(town.path.length + 1)}', file.readAsBytesSync()),
    ]);
    page.driver.text(RegExp(r'^Denizen, \d+ scripts?')).mustExist();
    await tap(page.driver.button('Convert'));
    page.driver.text(RegExp(r'behaviors?')).mustExist();
    page.driver.mustBeSound();
  });

  test('should take a dropped save to its source', () async {
    await open();
    page.driver.dropFiles(<PageFile>[_fixture('shopkeepers/admin.yml', 'save.yml')]);
    await page.settle();
    page.driver.heading('Files from Shopkeepers').mustExist();
    expect(page.driver.button('Convert').isDisabled, isFalse);
    page.driver.dropFiles(<PageFile>[PageFile.memory('notes.txt', Uint8List(3))]);
    await page.settle();
    page.driver.text('notes.txt is not known here').mustExist();
  });

  test('should keep a conversion that nobody opened, and offer it', () async {
    await open();
    await convertCitizens();
    await tap(page.driver.button('All workspaces'));
    expect(page.address, '/');
    page.driver.text('The import is not opened yet.').mustExist();
    await tap(page.driver.button('Open workspace'));
    expect(page.editor.store.workspace?.name, contains('Citizens'));
    page.driver.text('The import is not opened yet.').mustBeGone();
  });

  test('should put the files into the open workspace in one step of Undo', () async {
    page = await TestPage.open(at: '/import');
    final int before = page.editor.store.library(DocumentKind.npc).length;
    await convertCitizens();
    await tap(page.driver.button('Next'));
    await tap(page.driver.button('Into this workspace'));
    expect(page.address, '');
    expect(page.editor.store.library(DocumentKind.npc).length, greaterThan(before));
    await tap(page.driver.button('Undo').last);
    expect(page.editor.store.library(DocumentKind.npc).length, before);
  });

  test('should offer to pair once for the sources that a server converts', () async {
    await open();
    expect(page.driver.button('dtlTraders').isDisabled, isTrue);
    expect(page.driver.button('Pair a server').count, 1);
    await tap(page.driver.button('Pair a server'));
    expect(page.address, startsWith('/pair'));
  });

  test('should say that a pairing cannot import', () async {
    await open(paired: true, scopes: const <String>['read']);
    page.driver.text('This pairing cannot import').mustExist();
    expect(page.driver.button('Pair again').exists, isTrue);
  });

  test('should let the server convert, install and undo its saves', () async {
    await open(paired: true);
    await tap(page.driver.button(RegExp('^Saves on my server')));
    await page.driver.until(() => page.editor.hub.connection(profile.id).status.online);
    await page.settle();
    page.driver.heading('Files from Town').mustExist();
    await tap(page.driver.button('Check server'));
    page.driver.text('The server has no import yet.').mustExist();
    await tap(page.driver.button('Convert'));
    expect(server.staged, <String, Object?>{'mode': 'reject'});
    page.driver.text('Ready to install').mustExist();
    page.driver.text('6 NPCs and 2 skins. 1 of the NPCs cannot install').mustExist();
    page.driver.text('3: no location').mustExist();
    await tap(page.driver.button('Install'));
    page.driver.dialog('Install this import on Town?').mustExist();
    page.driver.text(RegExp('Commands from essentials are allowed')).mustExist();
    await tap(page.driver.dialog().button('Install'));
    page.driver.heading('Result').mustExist();
    page.driver.text('Installed').mustExist();
    page.driver.text('6 NPCs').mustExist();
    await tap(page.driver.button('Undo on the server'));
    await tap(page.driver.dialog().button('Undo on the server'));
    page.driver.text('Rolled back').mustExist();
    page.driver.mustBeSound();
  });

  test('should send files and world names, and in Advanced what to do with an earlier import', () async {
    await open(paired: true, advanced: true);
    await tap(page.driver.button(RegExp('^dtlTraders')));
    await page.driver.until(() => page.editor.hub.connection(profile.id).status.online);
    await page.settle();
    page.driver.desk.picks.add(<PageFile>[PageFile.memory('shop.yml', utf8.encode('a: 1')), PageFile.memory('notes.txt', Uint8List(2))]);
    await tap(page.driver.button('Choose: Trader files'));
    page.driver.text('Skipped notes.txt: not a dtlTraders file').mustExist();
    page.driver.byId('import-collision').tap();
    await page.settle();
    await tap(page.driver.role('option', RegExp('second copy')));
    page.driver.field('Copy label').edit('town-copy');
    await tap(page.driver.button('World mappings'));
    page.driver.field('Renamed worlds').edit('old=new');
    await page.settle();
    await tap(page.driver.button('Convert'));
    expect(server.uploads, hasLength(1));
    expect(server.uploads.single.$1, 'dtltraders');
    expect(server.staged, <String, Object?>{'mode': 'duplicate', 'label': 'town-copy', 'worlds': <String, Object?>{'old': 'new'}});
    page.driver.button('Server report').mustExist();
  });

  test('should fit a phone, with the step as a line', () async {
    await open(width: 390);
    page.driver.heading('1 of 4: Source').mustExist();
    await convertCitizens();
    page.driver.heading('3 of 4: Review').mustExist();
    page.driver.mustBeSound();
    await tap(page.driver.button('Next'));
    page.driver.mustBeSound();
    expect(<LibraryEntry>[...page.editor.store.library(DocumentKind.npc)], isEmpty);
  });
}
