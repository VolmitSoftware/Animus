import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_actions.dart' show castListId;
import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../frame/library/list_filter.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../logic/page/file_facts.dart' show despawnedFilter, spawnedFilter, changedFilter, problemsFilter;
import '../../logic/page/list_query.dart' show LibraryFilter;
import '../../logic/page/npc_list_rows.dart';
import '../../model/document_kind.dart';
import 'cast_rows.dart';

/// The search over the cast, its filter and the way to a new NPC.
class CastTop extends StatelessWidget {
  const CastTop({required this.state, required this.rows, required this.items, this.folder, super.key});

  final ListState state;
  final CastRows rows;
  final List<NpcListItem> items;

  /// Where a new NPC goes, or null for the folder that the dialog offers.
  final String? folder;

  static const BoxStyle _tools = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(6)), shrink: 0);
  static const BoxStyle _search = BoxStyle(grow: 1, minWidth: Length.zero);

  FilterOption _show(LibraryFilter filter, [String? label]) => (id: filter.id, label: label ?? filter.label);

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return StyledBox(styles: const <BoxStyle>[
      _tools
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _search
      ], children: <Widget>[
        WorkSearch(
          label: 'Search NPCs',
          value: state.query,
          onChanged: (String text) => editor.view.change(() => state.query = text),
          onSubmitted: () {
            if (rows.rows.whereType<NpcRow>().firstOrNull case final NpcRow first) editor.actions.open(DocumentKind.npc, first.entry.id);
          },
          onKey: (KeyPress press) {
            if (press.key != BoxKey.arrowDown) return false;
            editor.window.moveFocus(const <String>[castListId], 1);
            return true;
          },
        ),
      ]),
      ListFilterButton(
        state: state,
        onChanged: editor.changed,
        sorts: const <FilterOption>[(id: sortFlat, label: 'Name, without folders'), (id: sortWorld, label: 'World'), (id: sortStatus, label: 'Status')],
        shows: <FilterOption>[_show(problemsFilter), if (editor.session != null) _show(changedFilter)],
        choices: <FilterChoice>[
          (id: chosenStatus, label: 'Status', options: <FilterOption>[_show(spawnedFilter), _show(despawnedFilter)]),
          (id: chosenFolder, label: 'Folder', options: <FilterOption>[for (final (String folder, int _) in npcFolderCounts(items)) (id: folder, label: folder)]),
          (id: chosenBody, label: 'Body', options: <FilterOption>[for (final String each in npcBodies(items)) (id: each, label: bodyLabel(each))]),
          (id: chosenWorld, label: 'World', options: <FilterOption>[for (final String each in npcWorlds(items)) (id: each, label: each)]),
        ],
        tags: <FilterOption>[
          if (editor.advanced)
            for (final (String tag, int count) in npcTopTags(items, limit: 200)) (id: tag, label: '$tag ($count)'),
        ],
      ),
      IconButton(icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'New NPC', onPressed: () => editor.actions.newFile(NewFile(kind: DocumentKind.npc, folder: folder))),
    ]);
  }
}
