/// The workspace, its files, and what is wrong with them.
library;

import 'dart:convert';

import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../frame/file/file_report.dart';
import '../logic/gui/gui_json.dart';
import '../logic/page/connection_words.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../services/server/connection_status.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/live_session.dart';
import '../state/save_state.dart';
import '../state/workspace_repository.dart';
import '../state/workspace_route.dart';
import 'workspace_files.dart';

final class ReadingTools {
  ReadingTools(this._files);

  /// The most text that one answer holds of a file.
  static const int _most = 64 * 1024;
  static const int _matchesOfFile = 5;

  final WorkspaceFiles _files;

  Editor get _editor => _files.editor;
  EditorStore get _store => _files.editor.store;

  Future<Json> project(Access access) async {
    final WorkspaceSnapshot workspace = await _store.settledWorkspace() ?? (throw WorkspaceFiles.closed);
    final Map<DocumentKind, int> counts = _store.libraryCounts();
    final int unread = _files.unread;
    final DocumentRoute? open = _editor.marked;
    return <String, Object?>{
      'revision': _files.revision,
      'workspace': workspace.name,
      'access': access.name,
      'files': <String, Object?>{for (final DocumentKind kind in DocumentKind.values) if ((counts[kind] ?? 0) > 0) kind.wireName: counts[kind]},
      if (unread > 0) 'unread': unread,
      'withProblems': _store.libraryAttention().where((LibraryEntry each) => each.problems > 0).length,
      if (_editor.session case final LiveSession session) 'server': _server(session),
      'open': ?open == null ? null : _store.libraryEntry(open.kind, open.documentId)?.path,
      'mode': _editor.view.mode.name,
      'undo': ?_store.undoLabel,
      'redo': ?_store.redoLabel,
      if (_store.unsavedReason case final String reason) 'notStored': reason,
    };
  }

  Json _server(LiveSession session) => <String, Object?>{
        'name': _editor.hub.server(session.serverId)?.name,
        'state': session.waiting ? 'Another tab edits this server' : serverState(_editor.hub.link(session.serverId)).$1,
        'online': session.connection.status.phase == ConnectionPhase.online && !session.waiting,
        'waitsForApply': session.drafts.length,
        if (session.stale.isNotEmpty) 'changedOnBothSides': session.stale.length,
        if (session.saveState.phase == SavePhase.failed) 'lastApply': 'failed',
      };

  Json list(ToolCall call) {
    final String folder = call.text('folder') ?? '';
    return <String, Object?>{
      'revision': _files.revision,
      ...paged(<Json>[
        for (final LibraryEntry each in _files.entries(kindIn(call)))
          if (each.path.startsWith(folder)) entryJson(each),
      ], call.arguments),
    };
  }

  Future<Json> search(ToolCall call) async {
    await _store.settledWorkspace();
    final String query = call.text('query')!.trim().toLowerCase();
    if (query.isEmpty) throw const Refusal('Say what to look for.');
    final List<Json> found = <Json>[];
    int unread = 0;
    for (final LibraryEntry entry in _files.entries(kindIn(call))) {
      final AnimusDocument? document = _store.document(entry.kind, entry.id);
      if (document == null) unread++;
      final List<Json> matches = <Json>[];
      if (document != null) _find(document.json, query, const <Object>[], matches);
      final bool named = '${entry.name}\n${entry.path}\n${entry.id}'.toLowerCase().contains(query);
      if (named || matches.isNotEmpty) found.add(<String, Object?>{...entryJson(entry), if (matches.isNotEmpty) 'matches': matches});
    }
    return <String, Object?>{
      'revision': _files.revision,
      ...paged(found, call.arguments),
      if (unread > 0) 'unread': unread,
    };
  }

  static void _find(Object? value, String query, List<Object> trail, List<Json> found) {
    void take(Object key, Object? each) {
      if (found.length == _matchesOfFile) return;
      final List<Object> at = <Object>[...trail, key];
      final bool inKey = key is String && key.toLowerCase().contains(query);
      final bool inside = each is Map || each is List;
      if (inKey || (!inside && _holds(each, query))) found.add(<String, Object?>{'at': pointerOf(at), if (!inside) 'value': lineOf(each)});
      if (inside) _find(each, query, at, found);
    }

    if (value is JsonMap) value.forEach(take);
    if (value is List<Object?>) {
      for (final (int index, Object? each) in value.indexed) {
        take(index, each);
      }
    }
  }

  static bool _holds(Object? value, String query) => value is String ? value.toLowerCase().contains(query) : '$value' == query;

  Future<Json> read(ToolCall call) async {
    final AnimusDocument document = await _files.documentAt(call.text('path')!);
    final FileReport report = await _reportOf(document);
    final Json head = <String, Object?>{
      'revision': _files.revision,
      ...entryJson(_files.entryAt(document.path)),
      if (report.warnings > 0) 'warnings': report.warnings,
    };
    if (document.json == null && document.source.trim() != 'null') return <String, Object?>{...head, 'text': document.source};
    final String at = call.text('at') ?? '';
    final Object? value = readAt(document.json, at);
    final int size = jsonEncode(value).length;
    final bool pages = call.whole('offset') != null || call.whole('limit') != null;
    return <String, Object?>{
      ...head,
      if (at.isNotEmpty) 'at': at,
      if (value is List<Object?> && (pages || size > _most))
        ...paged(value, call.arguments)
      else if (value is JsonMap && size > _most)
        'parts': <Json>[
          for (final MapEntry<String, Object?> each in value.entries)
            <String, Object?>{
              'at': '$at${pointerOf(<Object>[each.key])}',
              'characters': jsonEncode(each.value).length,
              if (each.value case final List<Object?> items) 'items': items.length,
            },
        ]
      else
        'value': value,
    };
  }

  Future<FileReport> _reportOf(AnimusDocument document) async {
    await _files.listsRead();
    return _editor.reports.of(document);
  }

  Future<Json> validate(ToolCall call) async {
    await _store.settledWorkspace();
    if (call.text('path') case final String path) {
      final AnimusDocument document = await _files.documentAt(path);
      return <String, Object?>{'revision': _files.revision, ...await _problems(document)};
    }
    final Json page = paged(<LibraryEntry>[
      for (final LibraryEntry each in _store.libraryAttention())
        if (each.problems > 0) each,
    ], call.arguments);
    return <String, Object?>{
      'revision': _files.revision,
      ...page,
      'items': <Json>[
        for (final Object? each in page['items']! as List<Object?>)
          if (each case final LibraryEntry entry)
            if (_store.document(entry.kind, entry.id) case final AnimusDocument document) await _problems(document) else entryJson(entry),
      ],
      if (_files.unread case final int unread when unread > 0) 'unread': unread,
      if (_store.codeDrafts.isNotEmpty) 'codeNotUsed': <String>[for (final String key in _store.codeDrafts) key.substring(key.indexOf(':') + 1)],
    };
  }

  Future<Json> _problems(AnimusDocument document) async {
    final FileReport report = await _reportOf(document);
    return <String, Object?>{
      'path': document.path,
      'name': _files.nameOf(document),
      'errors': report.errors,
      'warnings': report.warnings,
      'problems': <Json>[for (final Diagnostic each in report.problems) problemJson(each, server: report.server.contains(each))],
    };
  }
}

/// The argument `kind`, or null when it is left out.
DocumentKind? kindIn(ToolCall call) => switch (call.text('kind')) {
      final String name => DocumentKind.parse(name),
      null => null,
    };
