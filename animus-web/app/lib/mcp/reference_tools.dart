/// Which files name a file, and which it names.
library;

import 'package:mcp_link/mcp_link.dart';

import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../state/editor_store.dart' show StoreLibrary;
import '../state/library.dart';
import 'file_references.dart';
import 'workspace_files.dart';

final class ReferenceTools {
  ReferenceTools(this._files);

  final WorkspaceFiles _files;

  Future<Json> references(ToolCall call) async {
    final AnimusDocument document = await _files.documentAt(call.text('path')!);
    final FileReferences references = _all();
    final NamedFile file = namedFile(document);
    final Map<String, List<String>> uses = <String, List<String>>{};
    for (final ({NamedFile named, List<Object> at}) each in references.usesOf(file)) {
      (uses[each.named.path] ??= <String>[]).add(pointerOf(each.at));
    }
    final int unread = _files.unread;
    return <String, Object?>{
      'revision': _files.revision,
      'path': document.path,
      'uses': <Json>[for (final MapEntry<String, List<String>> each in uses.entries) <String, Object?>{'path': each.key, 'at': each.value}],
      'usedBy': placesOf(references.usersOf(file)),
      if (unread > 0) 'unread': unread,
    };
  }

  static const Set<DocumentKind> _drawn = <DocumentKind>{
    DocumentKind.npc, DocumentKind.skin, DocumentKind.group, DocumentKind.rig, DocumentKind.animation, DocumentKind.inventory, //
    DocumentKind.textAnimation, DocumentKind.presets,
  };

  /// Reads the files that a picture of [document] needs: those it names, and
  /// what these name.
  Future<void> bring(AnimusDocument document) async {
    final Set<String> asked = <String>{};
    while (_files.unread > 0) {
      final FileReferences references = _all();
      final Map<String, LibraryEntry> away = <String, LibraryEntry>{};
      final Set<String> seen = <String>{};
      void follow(NamedFile file) {
        if (!seen.add(keyOf(file))) return;
        final LibraryEntry? entry = _files.editor.store.libraryEntry(file.kind, file.id);
        if (entry != null && !entry.loaded && asked.add(entry.path)) away[entry.path] = entry;
        if (file.kind == DocumentKind.rig) {
          for (final LibraryEntry each in _files.entries(DocumentKind.animation)) {
            if (!each.loaded && each.id.startsWith('${file.id}/') && asked.add(each.path)) away[each.path] = each;
          }
        }
        for (final ({NamedFile named, List<Object> at}) use in references.usesOf(file)) {
          if (_drawn.contains(use.named.kind)) follow(use.named);
        }
      }

      follow(namedFile(document));
      if (away.isEmpty) return;
      await _files.fetch(away.values);
    }
  }

  FileReferences _all() => FileReferences(<NamedFile>[
        for (final LibraryEntry each in _files.entries())
          (kind: each.kind, id: each.id, path: each.path, json: _files.editor.store.document(each.kind, each.id)?.json),
      ]);

  /// [places] by their file.
  List<Json> placesOf(List<NamingPlace> places) {
    final Map<String, List<String>> byFile = <String, List<String>>{};
    for (final NamingPlace each in places) {
      (byFile[each.file.path] ??= <String>[]).add(pointerOf(each.at));
    }
    return <Json>[for (final MapEntry<String, List<String>> each in byFile.entries) <String, Object?>{'path': each.key, 'at': each.value}];
  }
}
