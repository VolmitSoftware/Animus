import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/file/open_file.dart';
import '../../frame/problems/problems_panel.dart';
import '../../frame/same.dart';
import '../../frame/shortcut_keys.dart' show undoKeys;
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../../state/workspace_route.dart';
import 'town.dart';
import 'town_list.dart';
import 'town_place.dart';
import 'town_run.dart';
import 'town_talk.dart';

/// Whose settings the town has beside it.
final Expando<OpenFile> _files = Expando<OpenFile>('files of towns');

FileContext? _fileOf(Editor editor, Town town) => (_files[town] ??= OpenFile(
  editor,
  of: () => switch (town.picked) {
    final String id => DocumentRoute(town.workspaceId, DocumentKind.npc, id),
    null => null,
  },
)).context;

/// How much went wrong in the town.
int problemsOf(Editor editor, Town town) => (town.run?.problems.length ?? 0) + (_fileOf(editor, town)?.report.problems.length ?? 0);

/// The tabs beside the town, on a phone with the town before them.
WorkTabs<TownTab> townTabs(Editor editor, Town town, List<TownTab> tabs) {
  final int problems = problemsOf(editor, town);
  return WorkTabs<TownTab>(
    id: 'town',
    label: 'Town',
    height: WorkSize.header,
    selected: town.tab,
    tabs: <WorkTab<TownTab>>[
      for (final TownTab each in tabs)
        WorkTab<TownTab>(
          each,
          each.label,
          mark: each == TownTab.problems && problems > 0 ? WorkCount(problems, tone: WorkTone.warning, label: countOf(problems, 'problem')) : null,
        ),
    ],
    onSelected: (TownTab next) => town.tab = next,
  );
}

const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero);

/// The column at the right of the town: whoever was pressed, what was said,
/// and what did not work.
class TownDock extends StatelessWidget {
  const TownDock({super.key});

  @override
  Widget build(BuildContext context) => Watch<(Town?, TownTab?, int)>(
    read: (Editor editor) => switch (Town.of(editor)) {
      final Town town => (town, town.tab, problemsOf(editor, town)),
      null => (null, null, 0),
    },
    builder: (BuildContext context, Editor editor, (Town?, TownTab?, int) now) {
      final Town? town = now.$1;
      if (town == null) return const StyledBox();
      return StyledBox(
        styles: const <BoxStyle>[_fill],
        children: <Widget>[
          WorkBar.header(label: 'Dock', middle: townTabs(editor, town, const <TownTab>[TownTab.properties, TownTab.chat, TownTab.problems])),
          WorkTabPanel(
            tabs: 'town',
            label: town.tab.label,
            child: WorkFade(show: town.tab, fills: true, child: TownPane(town, town.tab)),
          ),
        ],
      );
    },
  );
}

/// What a tab holds.
class TownPane extends StatelessWidget {
  const TownPane(this.town, this.tab, {super.key});

  final Town town;
  final TownTab tab;

  @override
  Widget build(BuildContext context) => switch (tab) {
    TownTab.chat => TownChat(town),
    TownTab.problems => _Problems(town),
    _ => _Properties(town),
  };
}

/// Everybody by name, or the settings of the one who was picked.
class _Properties extends StatelessWidget {
  const _Properties(this.town);

  final Town town;

  @override
  Widget build(BuildContext context) => Watch<Object>(
    read: (Editor editor) {
      final FileContext? file = _fileOf(editor, town);
      return (file, town.picked, _tabOf(editor, file)?.slug, file == null ? Same(<Object?>[editor.store.library(DocumentKind.npc), town.run?.world]) : null);
    },
    also: town,
    builder: (BuildContext context, Editor editor, Object _) => switch (_fileOf(editor, town)) {
      final FileContext file => _settings(editor, file),
      null => _everybody(editor),
    },
  );

  Widget _everybody(Editor editor) => WorkScroll(
    id: 'town-people',
    child: WorkList(
      label: 'NPCs',
      children: <Widget>[
        for (final LibraryEntry each in _entries(editor))
          WorkRow(id: 'town-npc-${each.id}', name: each.name, leading: Face.npc(each, size: 20), onTap: () => town.visit(each.id)),
      ],
    ),
  );

  static List<LibraryEntry> _entries(Editor editor) =>
      <LibraryEntry>[for (final TownSpot spot in townSpots(editor)) ?editor.store.libraryEntry(DocumentKind.npc, spot.id)]
        ..sort((LibraryEntry a, LibraryEntry b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// The tab that the file itself would open with, but for those that take
  /// the whole middle.
  static List<FileTab> _tabsOf(FileContext file) => <FileTab>[
    for (final FileTab each in formTabs(file))
      if (!each.fills) each,
  ];

  static FileTab? _tabOf(Editor editor, FileContext? file) {
    if (file == null) return null;
    final List<FileTab> tabs = _tabsOf(file);
    return tabs.where((FileTab each) => each.slug == editor.view.fileTabs[file.kind]).firstOrNull ?? tabs.firstOrNull;
  }

  static const BoxStyle _name = BoxStyle(
    grow: 1,
    minWidth: Length.zero,
    whiteSpace: WhiteSpace.nowrap,
    overflowX: BoxOverflow.hidden,
    ellipsis: true,
    display: BoxDisplay.block,
  );

  Widget _settings(Editor editor, FileContext file) {
    final FileTab? tab = _tabOf(editor, file);
    final List<FileTab> tabs = _tabsOf(file);
    final String name = editor.actions.nameOf(file.kind, file.id);
    return StyledBox(
      onKey: (KeyPress press) => undoKeys(editor, press),
      styles: const <BoxStyle>[_fill],
      children: <Widget>[
        WorkBar.header(
          label: name,
          start: <Widget>[
            WorkToolButton(
              WorkTool(
                'All NPCs',
                id: 'town-all',
                icon: ArcaneIcon.arrowLeft,
                onPressed: () {
                  town.picked = null;
                  editor.changed();
                },
              ),
            ),
          ],
          middle: StyledBox.text(name, styles: const <BoxStyle>[_name]),
          end: <Widget>[Button.outline(label: 'Open', size: ButtonSize.sm, onPressed: () => editor.actions.open(file.kind, file.id))],
        ),
        WorkBar(
          label: 'Settings',
          middle: WorkTabs<String>(
            id: 'town-settings',
            label: 'Settings of $name',
            selected: tab?.slug ?? '',
            tabs: <WorkTab<String>>[for (final FileTab each in tabs) WorkTab<String>(each.slug, each.label)],
            onSelected: (String slug) => editor.view.change(() => editor.view.fileTabs[file.kind] = slug),
          ),
        ),
        WorkTabPanel(
          tabs: 'town-settings',
          label: tab?.label ?? '',
          child: WorkFade(
            show: '${file.key} ${tab?.slug}',
            fills: true,
            child: tab == null ? const StyledBox() : WorkScroll(id: 'town-form', child: editor.editorOf(file.kind).body(file.onTab(tab), tab.slug)),
          ),
        ),
      ],
    );
  }
}

/// What did not work since the town began, and what is wrong with the file of
/// the one who was picked.
class _Problems extends StatelessWidget {
  const _Problems(this.town);

  final Town town;

  @override
  Widget build(BuildContext context) => Watch<Object>(
    read: (Editor editor) => (town.run, town.run?.problems.length, _fileOf(editor, town)),
    also: town,
    builder: (BuildContext context, Editor editor, Object _) {
      final List<TownProblem> problems = town.run?.problems ?? const <TownProblem>[];
      final FileContext? file = _fileOf(editor, town);
      if (file == null && problems.isEmpty) return const WorkEmpty(title: 'No problems');
      return StyledBox(
        styles: const <BoxStyle>[_fill],
        children: <Widget>[
          if (problems.isNotEmpty)
            WorkList(
              label: 'Problems of the town',
              children: <Widget>[
                for (final (int at, TownProblem each) in problems.indexed)
                  WorkRow(
                    id: 'town-problem-$at',
                    name: each.words,
                    note: <String>[
                      if (each.npc.isNotEmpty) editor.actions.nameOf(DocumentKind.npc, each.npc),
                      editor.actions.nameOf(DocumentKind.behavior, each.behavior),
                    ].join(', '),
                    onTap: () => editor.actions.open(DocumentKind.behavior, each.behavior),
                  ),
              ],
            ),
          if (file != null) ProblemsPanel(file),
        ],
      );
    },
  );
}
