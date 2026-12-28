import 'dart:typed_data';

import 'package:animus_editor/frame/editor_app.dart';
import 'package:animus_editor/frame/editor_scope.dart';
import 'package:animus_editor/frame/editor_theme.dart';
import 'package:animus_editor/frame/file/editors.dart';
import 'package:animus_editor/frame/file/file_editor.dart';
import 'package:animus_editor/logic/page/editor_mode.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_services.dart';
import 'package:animus_editor/state/editor_store.dart' show StoreOpening;
import 'package:animus_editor/state/workspace_records.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:arcane_ui/workbench.dart' show WorkPage;
import 'package:arcane_ui_test/arcane_ui_test.dart';

import '../fixtures.dart';
import 'memory_host.dart';

/// The whole editor on a page in memory, used as a person uses it: find
/// controls by role and name on [driver], press them, and look at what the
/// files hold afterwards.
final class TestPage {
  TestPage._(this.driver, this.editor, this.host, this.workspaceId);

  final PageDriver driver;
  final Editor editor;
  final MemoryHost host;

  /// The workspace that is open; empty for a page without one.
  final String workspaceId;

  /// Opens the page with a workspace of [files], by default the exported
  /// examples, at [at] below its address: `/npc/examples%2Fgreeter`.
  /// [address] opens a page without a workspace instead, and [workspace] one
  /// that is stored already or that the page makes itself, as for a server.
  /// [slots] draw what a browser draws, such as the 3D stage.
  static Future<TestPage> open({
    String at = '',
    String? address,
    String? workspace,
    Map<String, Uint8List>? files,
    double width = 1440,
    double height = 900,
    bool advanced = false,
    FileEditor Function(DocumentKind kind) editorOf = editors,
    MemoryHost Function(String address, WorkspaceRecords records)? hostOf,
    SlotRegistry<Widget>? slots,
  }) async {
    final MemoryWorkspaceRecords records = MemoryWorkspaceRecords();
    String id = workspace ?? '';
    if (address == null && workspace == null) {
      final EditorServices services = EditorServices(MemoryHost(records: records));
      final WorkspaceSnapshot made = await services.store.openFiles('Town', files ?? fixtureFiles('export'));
      id = made.id;
      await services.dispose();
    }
    final String place = address ?? '/workspace/$id$at';
    final MemoryHost host = hostOf?.call(place, records) ?? MemoryHost(address: place, records: records, folder: siteFolder);
    if (advanced) host.settings.write(modeStorageKey, 'advanced');
    final PageDriver driver = PageDriver(const StyledBox(), width: width, height: height, hovers: width > 760, history: host.history, slots: slots);
    final Editor editor = driver.run(() => Editor(host, editorOf: editorOf));
    driver.show(EditorApp(editor));
    final TestPage page = TestPage._(driver, editor, host, id);
    if (id.isNotEmpty) await driver.until(() => editor.store.workspace?.id == id && editor.absence == null);
    await page.settle();
    return page;
  }

  /// Lets what was started come to its end: stored edits, timers that close
  /// a step, and the builds after them.
  Future<void> settle([Duration time = const Duration(milliseconds: 400)]) async {
    const int steps = 8;
    for (int at = 0; at < steps; at++) {
      await Future<void>.delayed(Duration.zero);
      driver.pump(time ~/ steps);
    }
    await Future<void>.delayed(Duration.zero);
    driver.pump();
  }

  /// The address without the workspace in front.
  String get address {
    final String text = host.history.location.toString();
    final String base = '/workspace/$workspaceId';
    return workspaceId.isNotEmpty && text.startsWith(base) ? text.substring(base.length) : text;
  }

  /// Follows a link of the page, as the address bar does.
  Future<void> go(String at) async {
    driver.run(() => host.history.open(Uri.parse('/workspace/$workspaceId$at')));
    await settle();
  }

  Future<void> back() async {
    driver.run(host.history.back);
    await settle();
  }

  /// What the file holds now.
  Object? json(DocumentKind kind, String id) => editor.store.document(kind, id)?.json;

  /// Leaves nothing behind that still runs.
  Future<void> close() async {
    driver.dispose();
    await editor.dispose();
  }
}

extension OpenList on PageDriver {
  /// Takes the first row for [words] of the list that is open. A short list has
  /// no line to search.
  void takeFirst(String words) {
    if (dialog().role('combobox').exists) {
      focused.edit(words);
      pump();
      focused.press('Enter');
    } else {
      dialog().option(RegExp(RegExp.escape(words), caseSensitive: false)).first.tap();
    }
  }
}

extension Switches on PageDriver {
  PageFind state(Pattern setting, String word) => role('radiogroup', setting).role('radio', word);

  bool isOn(Pattern setting) => state(setting, 'On').isChecked;

  /// Turns a setting off that is on, and the other way round.
  void flip(Pattern setting) => state(setting, isOn(setting) ? 'Off' : 'On').tap();
}

/// One part by itself on an empty page, for parts that ask for no `Editor`.
PageDriver drawPart(Widget part, {double width = 1440, double height = 900}) =>
    PageDriver(WorkPage(theme: darkTheme, child: part), width: width, height: height, hovers: width > 760);
