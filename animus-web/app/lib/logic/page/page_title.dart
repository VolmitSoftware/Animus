/// The browser tab's title for each page: the page first, then its job and
/// the workspace, as "Baker · NPCs · Examples". Pages outside a workspace
/// end with the editor's name. The caller lends the words of the lists.
library;

import '../../model/document_kind.dart';
import '../../state/workspace_route.dart';

const String editorName = 'Animus Editor';

/// The nav's words the title borrows: a kind's list title, its job's label
/// and its noun, and the import page's title.
typedef PageWords = ({String Function(DocumentKind kind) list, String Function(DocumentKind kind) job, String Function(DocumentKind kind) noun, String import});

/// [document] is the open document's name, [workspace] the open workspace's;
/// [unpaired] marks a server address whose server is no longer paired.
String pageTitle(EditorRoute route, {required PageWords words, String? workspace, String? document, bool unpaired = false}) {
  final List<String> page = unpaired
      ? const <String>['Server not paired']
      : switch (route) {
          HomeRoute() || WorkspaceRoute() => const <String>[],
          PairRoute() => const <String>['Pair a server'],
          NotFoundRoute() => const <String>['Page not found'],
          CitizensRoute() => <String>[words.import],
          NpcListRoute() => const <String>['NPCs'],
          RecordingListRoute() => const <String>['Recordings'],
          TownRoute() => const <String>['Town'],
          SyncRoute() => const <String>['Send to server'],
          NewDocumentRoute(:final DocumentKind? kind) => <String>[kind == null ? 'New file' : 'New ${words.noun(kind)}'],
          KindListRoute(:final DocumentKind kind) => <String>[words.list(kind)],
          DocumentRoute(:final DocumentKind kind, :final String documentId) => <String>[_plain(document) ?? documentId, words.job(kind)],
        };
  final String? where = route.workspaceIdOrNull == null || unpaired ? null : _plain(workspace);
  return <String>[...page, where ?? editorName].join(' · ');
}

/// A name with its `{{ expression }}` holes as their expressions, trimmed;
/// null when nothing is left.
String? _plain(String? name) {
  final String? text = name?.replaceAllMapped(RegExp(r'\{\{\s*([\s\S]*?)\s*\}\}'), (Match hole) => hole.group(1)!).trim();
  return text == null || text.isEmpty ? null : text;
}
