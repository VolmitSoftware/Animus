/// The files of the open workspace, by their path in the data folder.
library;

import 'dart:async';
import 'dart:convert';

import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../logic/change_sets.dart';
import '../logic/data_folder.dart';
import '../logic/diagnostic_text.dart';
import '../logic/gui/gui_json.dart';
import '../logic/offline/document_fixes.dart' show parseJsonPath;
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/live_session.dart';
import '../state/workspace_repository.dart';

/// The place of [path], such as `$.lines[2]`, as a JSON Pointer.
String placeOf(String path) => <String>[
      for (final JsonStep step in parseJsonPath(path) ?? const <JsonStep>[])
        // The checks of behaviors name a filled argument by its pointer.
        if (step is String && step.startsWith('/')) step else pointerOf(<Object>[step]),
    ].join();

/// [pointer] as the steps of the editor, with indexes where [document] has a
/// list, or where it says nothing and the part is a number.
List<JsonStep> stepsTo(Object? document, String pointer) {
  final List<JsonStep> steps = <JsonStep>[];
  Object? at = document;
  for (final String part in partsOf(pointer)) {
    final int? index = part == '-' ? 0 : int.tryParse(part);
    final JsonStep step = at is JsonMap || index == null ? part : index;
    at = readIn(at, <JsonStep>[step]);
    steps.add(step);
  }
  return steps;
}

final class WorkspaceFiles {
  WorkspaceFiles(this.editor);

  static const Refusal closed = Refusal('No workspace is open. Ask the person to open one.');
  static const Refusal stale = Refusal('Stale revision. Read the project again.');

  final Editor editor;
  final String _visit = newSecret().substring(0, 6);

  EditorStore get _store => editor.store;

  int _count = 1;
  int? _opened, _edits;
  WorkspaceSnapshot? _last;

  WorkspaceSnapshot get workspace => _store.workspace ?? (throw closed);

  /// Names the state of the files. An edit moves it, and so does a server
  /// that changes a file which is here; one that only brings further files
  /// does not.
  String get revision {
    final WorkspaceSnapshot now = workspace;
    final WorkspaceSnapshot? last = _last;
    if (last != null && (_opened != _store.workspaceSession || _edits != _store.editCount || _moved(last, now))) _count++;
    _last = now;
    _opened = _store.workspaceSession;
    _edits = _store.editCount;
    return '$_visit-$_count';
  }

  static bool _moved(WorkspaceSnapshot from, WorkspaceSnapshot to) =>
      !identical(from.byKey, to.byKey) && from.byKey.entries.any((MapEntry<String, AnimusDocument> each) => !identical(each.value, to.byKey[each.key]) && each.value.source != to.byKey[each.key]?.source);

  /// Waits for edits that are being stored, then holds [call] to the revision
  /// that it was made for.
  Future<void> hold(ToolCall call) async {
    await _store.settledWorkspace();
    call.check();
    if (call.text('revision') != revision) throw stale;
  }

  /// Waits for the lists of the game that come with the page.
  Future<void> listsRead() async {
    if (!editor.names.loading) return;
    final Completer<void> read = Completer<void>();
    void look() {
      if (!editor.names.loading && !read.isCompleted) read.complete();
    }

    editor.addListener(look);
    try {
      await read.future;
    } finally {
      editor.removeListener(look);
    }
  }

  List<LibraryEntry> entries([DocumentKind? kind]) => <LibraryEntry>[
        for (final DocumentKind each in DocumentKind.values)
          if (kind == null || kind == each) ..._store.library(each),
      ];

  /// How many files the server has that are not read yet.
  int get unread => entries().where(_away).length;

  LibraryEntry entryAt(String path) {
    final DocumentLocation? place = locateDocument(path);
    final LibraryEntry? entry = place == null ? null : _store.libraryEntry(place.kind, place.id);
    if (entry == null) throw Refusal('No file $path. animus_list has all paths.');
    if (entry.path != path) throw Refusal('No file $path. ${entry.id} is ${entry.path}.');
    return entry;
  }

  /// The file at [path], read from the server when it is not here yet.
  Future<AnimusDocument> documentAt(String path) async {
    final LibraryEntry entry = entryAt(path);
    await load(<LibraryEntry>[entry]);
    return _store.document(entry.kind, entry.id) ?? (throw _absent(entry));
  }

  static Refusal _absent(LibraryEntry entry) => Refusal(
        entry.draft == DraftState.deleted
            ? '${entry.path} is deleted here. The server has it until the person presses Apply.'
            : '${entry.path} is not read from the server. Try again when animus_project says that the server is online.',
      );

  /// Reads those of [entries] that are not here yet, and refuses when one does
  /// not come.
  Future<void> load(Iterable<LibraryEntry> entries) async {
    final List<LibraryEntry> away = <LibraryEntry>[for (final LibraryEntry each in entries) if (_away(each)) each];
    await fetch(away);
    for (final LibraryEntry each in away) {
      if (_store.document(each.kind, each.id) == null) throw _absent(each);
    }
  }

  static bool _away(LibraryEntry entry) => !entry.loaded && entry.draft != DraftState.deleted;

  /// The same, where a file that does not come may stay away.
  Future<void> fetch(Iterable<LibraryEntry> entries) async {
    final List<DocumentRef> away = <DocumentRef>[for (final LibraryEntry each in entries) if (_away(each)) DocumentRef(each.kind, each.id)];
    final LiveSession? session = editor.session;
    if (away.isNotEmpty && session != null && session.online && session.owned) await session.ensureLoaded(away);
  }

  String nameOf(AnimusDocument document) => editor.actions.nameOf(document.kind, document.id);
}

Json entryJson(LibraryEntry entry) => <String, Object?>{
      'path': entry.path,
      'kind': entry.kind.wireName,
      'id': entry.id,
      'name': entry.name,
      if (entry.problems > 0) 'problems': entry.problems,
      if (entry.changed) 'waits': entry.draft.name,
      if (entry.stale) 'changedOnServer': true,
      if (!entry.loaded && entry.draft != DraftState.deleted) 'unread': true,
    };

Json problemJson(Diagnostic problem, {bool server = false}) => <String, Object?>{
      'severity': problem.severity.name,
      'at': placeOf(problem.path),
      'problem': diagnosticSentence(problem),
      if (server) 'server': true,
    };

/// [value] cut to a line.
String lineOf(Object? value) {
  final String text = value is String ? value.replaceAll('\n', ' ') : jsonEncode(value);
  return text.length <= 160 ? text : '${text.substring(0, 157)}...';
}
