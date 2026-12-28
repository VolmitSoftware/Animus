import 'dart:convert';

import '../../config/starter_packs.g.dart';
import '../../frame/editor_scope.dart';
import '../../logic/data_folder.dart';
import '../../logic/offline/starter_workspace.dart';
import '../../model/animus_document.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../state/editor_store.dart' show StoreOpening;
import '../../state/workspace_repository.dart';
import '../../state/workspace_route.dart';

/// The workspace that the examples open in. It is made once and opened after
/// that.
const String examplesName = 'Examples';

/// The workspace with the examples, once there is one.
WorkspaceSummary? storedExamples(Editor editor) =>
    editor.store.workspaces.where((WorkspaceSummary each) => each.serverId == null && each.name == examplesName).firstOrNull;

/// Opens the examples, at the character [id] when they have it.
Future<void> openExamples(Editor editor, {String? id}) async {
  final WorkspaceSummary? stored = storedExamples(editor);
  final WorkspaceSnapshot? workspace = stored == null
      ? await editor.store.openFiles(examplesName, starterWorkspaceFiles())
      : await editor.store.loadWorkspace(stored.id);
  if (workspace == null) return;
  id != null && workspace.document(DocumentKind.npc, id) != null
      ? editor.go(DocumentRoute(workspace.id, DocumentKind.npc, id))
      : editor.land(workspace.id);
}

/// A character that comes with the editor.
final class Example {
  Example._(this.id, this.summary) : name = idWords(id);

  final String id, name;
  final DocumentSummary summary;

  static final List<Example> all = <Example>[
    for (final MapEntry<String, String> file in starterPackFiles.entries)
      if (file.key.startsWith(_folder)) _read(file.key.substring(_folder.length - 'examples/'.length, file.key.length - '.json'.length), file.value),
  ];

  /// Those that stand in the list.
  static final List<Example> shown = <Example>[
    for (final String id in const <String>['innkeeper', 'quest-giver', 'shopkeeper', 'town-guard']) all.firstWhere((Example each) => each.id == 'examples/$id'),
  ];

  /// The files of all examples, read once and stored nowhere. Nobody edits
  /// them here, so they are not checked: that would hold up the first picture.
  static final WorkspaceSnapshot files = WorkspaceSnapshot(id: 'examples', name: examplesName, generation: 0, documents: <AnimusDocument>[
    for (final MapEntry<String, String> file in starterPackFiles.entries)
      if (locateDocument(file.key) case DocumentLocation(:final DocumentKind kind, :final String id))
        AnimusDocument(kind: kind, id: id, path: file.key, source: file.value, json: jsonDecode(file.value), diagnostics: const <Diagnostic>[]),
  ]);

  static const String _folder = 'npcs/examples/';

  static Example _read(String id, String source) => Example._(id, summarizeDocument(DocumentKind.npc, id, jsonDecode(source)));
}
