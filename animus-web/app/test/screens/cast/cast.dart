import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';

import '../../support/live_page.dart';
import '../../support/page.dart';

/// Files of a workspace by their place in the data folder.
Map<String, Uint8List> filesOf(Map<String, Object?> json) => <String, Uint8List>{for (final MapEntry<String, Object?> each in json.entries) each.key: utf8.encode(jsonEncode(each.value))};

/// The files below test/fixtures/[name].
Map<String, Uint8List> folderOf(String name) {
  final Directory directory = Directory('test/fixtures/$name');
  return <String, Uint8List>{
    for (final File file in directory.listSync(recursive: true).whereType<File>()) file.path.substring(directory.path.length + 1).replaceAll(r'\', '/'): file.readAsBytesSync(),
  };
}

/// An NPC as a file has it.
JsonMap npcOf(String id, {String? name, String folder = 'town', String type = 'minecraft:player', bool spawned = true, JsonMap more = const <String, Object?>{}}) => <String, Object?>{
      'schemaVersion': 2,
      'revision': 1,
      'uuid': '00000000-0000-4000-8000-${id.codeUnits.fold(1, (int sum, int each) => sum * 31 % 999983 + each).toString().padLeft(12, '0')}',
      'id': id,
      'group': folder,
      'name': name ?? '${id[0].toUpperCase()}${id.substring(1)}',
      'type': type,
      'spawned': spawned,
      'position': <String, Object?>{'world': 'world', 'x': 10.5, 'y': 64, 'z': 20.5, 'yaw': 0, 'pitch': 0},
      ...more,
    };

/// A workspace with one NPC, town/guard, open at [tab].
Future<TestPage> openGuard({JsonMap more = const <String, Object?>{}, String type = 'minecraft:player', JsonMap files = const <String, Object?>{}, String tab = 'basics', bool advanced = false, double width = 1440}) => TestPage.open(
      files: filesOf(<String, Object?>{'npcs/town/guard.json': npcOf('guard', type: type, more: more), ...files}),
      at: '/npc/town%2Fguard?tab=$tab',
      advanced: advanced,
      width: width,
    );

/// What a pairing that may spawn has.
final ServerToken spawner = ServerToken(token: 'anm_tok.secret', tokenId: 'tok', scopes: const <String>['read', 'spawn'], expiresAt: DateTime.utc(2030));

extension CastServer on LivePage {
  /// The requests that spawned or despawned somebody.
  List<String> get spawned => <String>[for (final (ConnectionPath, ApiRequest) each in network.sent) if (each.$2.path.endsWith('spawn')) each.$2.path];
}

extension CastPage on TestPage {
  JsonMap npc(String id) => asMap(this.json(DocumentKind.npc, id));

  JsonMap get guard => npc('town/guard');

  /// The ids of every NPC, as the workspace has them.
  Set<String> get npcs => <String>{for (final AnimusDocument each in editor.store.workspace!.documents) if (each.kind == DocumentKind.npc) each.id};

  Set<String> get skinIds => <String>{for (final AnimusDocument each in editor.store.workspace!.documents) if (each.kind == DocumentKind.skin) each.id};

  Future<void> press(Pattern button) async {
    driver.button(button).tap();
    await settle();
  }

  Future<void> turn(String name) async {
    driver.flip(name);
    await settle();
  }

  /// Opens or closes the group [name] of a form.
  Future<void> group(String name) => press(RegExp('^${RegExp.escape(name)}'));

  Future<void> typeIn(Pattern field, String text, {bool enter = true}) async {
    driver.field(field).edit(text);
    if (enter) driver.field(field).press('Enter');
    await settle();
  }

  /// Opens the menu of the row [name] in the list and takes [entry].
  Future<void> rowMenu(String name, String entry) async {
    cast.link(name).secondaryTap();
    await settle(const Duration(milliseconds: 60));
    driver.menuItem(entry).tap();
    await settle();
  }

  /// The rows of the side column: NPCs are links and folders are buttons.
  PageFind get cast => driver.byId('cast-list');

  /// Lets time pass for what answers in steps, such as a server.
  Future<void> waitFor(bool Function() holds) async {
    for (int turn = 0; turn < 120 && !holds(); turn++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await settle();
    }
  }

  Future<void> undo() async {
    driver.run(() => unawaited(editor.actions.undo()));
    await settle();
  }

  /// Opens the list called [label], types [text] and takes the first hit.
  Future<void> pick(Pattern label, String text) async {
    driver.button(label).tap();
    await settle(const Duration(milliseconds: 60));
    driver.takeFirst(text);
    await settle();
  }
}
