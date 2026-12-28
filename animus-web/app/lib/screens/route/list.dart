import 'dart:convert';

import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/page/list_query.dart' show LibraryRow;
import '../../logic/page/movement_rows.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/workspace_route.dart';

/// The list of routes, with the NPCs that walk points of their own under it.
const ListSpec routeList = ListSpec(
  kind: DocumentKind.route,
  label: 'Routes',
  note: _note,
  tip: _tip,
  filters: <ListFilter>[ListFilter('shared', 'Shared', _every), ListFilter('own', 'On NPCs', _none)],
  more: <ExtraRows>[ExtraRows('On NPCs', _own, filter: 'own')],
);

bool _every(Editor editor, LibraryEntry entry) => true;
bool _none(Editor editor, LibraryEntry entry) => false;

String _note(Editor editor, LibraryEntry entry) => switch (entry.summary.count('points')) {
      final int count => countOf(count, 'point'),
      null => '',
    };

String _tip(Editor editor, LibraryEntry entry) =>
    routeRows(workspaceId: '', routes: <LibraryEntry>[entry], npcs: editor.store.library(DocumentKind.npc), document: editor.store.document).where((LibraryRow each) => !each.key.startsWith('own-route:')).firstOrNull?.meta ?? _note(editor, entry);

List<ExtraRow> _own(Editor editor, String workspaceId) => <ExtraRow>[
      for (final LibraryEntry npc in editor.store.library(DocumentKind.npc))
        if (npc.summary.count('points') case final int points when points > 0)
          ExtraRow(
            key: 'own-route-${base64Url.encode(utf8.encode(npc.id))}',
            name: npc.name,
            route: DocumentRoute(workspaceId, DocumentKind.npc, npc.id, ViewMode.visual, 'movement'),
            leading: Face.npc(npc, size: 16),
            note: countOf(points, 'point'),
          ),
    ];
