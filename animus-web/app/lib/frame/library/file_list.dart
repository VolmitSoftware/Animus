import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/page/editor_mode.dart';
import '../../logic/page/file_facts.dart';
import '../../logic/page/file_names.dart';
import '../../logic/page/hidden_kinds.dart';
import '../../logic/page/list_query.dart';
import '../../logic/page/kind_words.dart' show kindNoun, kindPlural;
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../parts/face.dart';
import '../../parts/file_icon.dart';
import '../../parts/no_matches.dart';
import '../../parts/pick/file_picker.dart' show isConversation;
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../../state/workspace_route.dart';
import '../editor_scope.dart';
import '../editor_view.dart';
import 'file_rows.dart';
import 'library_specs.dart';
import 'list_filter.dart';
import 'list_spec.dart';

/// Lists longer than this build only the rows in sight.
const int plainRows = 200;

/// The files from the top of the list that holds [entry].
List<LibraryEntry> fileOrder(Editor editor, LibraryEntry? entry) {
  if (entry == null) return const <LibraryEntry>[];
  final ListSpec? spec = specOf((kind: entry.kind, conversations: entry.kind == DocumentKind.behavior && isConversation(editor, entry)));
  return spec == null ? const <LibraryEntry>[] : _Rows(editor, spec, editor.view.listState(spec.id)).shown;
}

/// The files of one kind: search, filter, the rows, and what belongs under
/// them.
class FileList extends StatelessWidget {
  const FileList(this.spec, {super.key});

  final ListSpec spec;

  /// Takes the focus when the list comes in place of the kinds.
  static const String nameId = 'library-list';

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _rows = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: (Editor editor) => _Facts(editor, spec),
        also: spec.id,
        builder: (BuildContext context, Editor editor, _Facts now) {
          final ListState state = editor.view.listState(spec.id);
          final _Rows all = _Rows(editor, spec, state);
          final List<(String, List<ExtraRow>)> extras = _extras(editor, state);
          final int more = extras.fold(0, (int sum, (String, List<ExtraRow>) each) => sum + each.$2.length);
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            _Top(editor, spec, state, all),
            if (!kindShown(spec.kind, now.mode)) ListHint('${spec.label} are in Advanced', act: 'Switch to Advanced', onAct: () => editor.view.setMode(EditorMode.advanced)),
            // With nothing left, the list itself says so and clears.
            if (all.shown.length + more > 0 && (state.filtered || state.query.trim().isNotEmpty))
              ListHint('${all.shown.length + more} of ${math.max(all.total, all.shown.length + more)}', act: 'Clear', onAct: () => editor.view.change(state.clear)),
            _list(editor, now, state, all, extras),
          ]);
        },
      );

  /// What belongs under the files, as far as the search and the filters of
  /// the list leave it in.
  List<(String, List<ExtraRow>)> _extras(Editor editor, ListState state) {
    final List<String> words = state.query.toLowerCase().split(RegExp(r'\s+')).where((String word) => word.isNotEmpty).toList();
    return <(String, List<ExtraRow>)>[
      if (state.choices.isEmpty)
        for (final ExtraRows each in spec.more)
          if (state.filters.isEmpty || state.filters.contains(each.filter))
            if (<ExtraRow>[for (final ExtraRow row in each.rows(editor, editor.store.workspace!.id)) if (words.every(row.name.toLowerCase().contains)) row] case final List<ExtraRow> rows when rows.isNotEmpty) (each.label, rows),
    ];
  }

  Widget _list(Editor editor, _Facts now, ListState state, _Rows all, List<(String, List<ExtraRow>)> extras) {
    if (now.waits) return WorkLoading('Loading ${kindPlural(spec.kind)}');
    if (all.shown.isEmpty && extras.isEmpty) return _nothing(editor, now, state, all);
    if (all.shown.length > plainRows) {
      return StyledBox(styles: const <BoxStyle>[
        _fill,
        _rows
      ], children: <Widget>[
        WorkLongList(
          label: spec.label,
          ids: all.ids,
          place: state.place,
          onKey: (KeyPress press, String id) => _key(editor, press, all.byId[id]),
          row: (int index) => _row(editor, now, all.shown[index]),
        ),
      ]);
    }
    return WorkScroll(
      id: 'file-list',
      child: StyledBox(styles: const <BoxStyle>[
        _rows
      ], children: <Widget>[
        if (all.shown.isNotEmpty)
          WorkList(
            label: spec.label,
            onKey: (KeyPress press, String id) => _key(editor, press, all.byId[id]),
            children: <Widget>[for (final LibraryEntry each in all.shown) _row(editor, now, each)],
          ),
        for (final (String label, List<ExtraRow> rows) in extras) ...<Widget>[
          WorkHeading(label),
          WorkList(label: label, children: <Widget>[
            for (final ExtraRow each in rows)
              WorkRow(
                id: each.key,
                name: each.name,
                leading: each.leading,
                href: each.route.format(),
                marks: <Widget>[if (each.note case final String note) RowFact(note)],
              ),
          ]),
        ],
      ]),
    );
  }

  WorkRow _row(Editor editor, _Facts now, LibraryEntry entry) {
    final String note = spec.note(editor, entry);
    final List<Widget> marks = fileMarks(entry);
    return WorkRow(
      id: entry.key,
      name: entry.name,
      content: struckName(entry),
      leading: spec.conversations ? const FileIcon(DocumentKind.behavior, conversation: true) : FileFace(entry),
      active: entry.key == now.open,
      lit: editor.reveal.litFile(entry.key),
      marks: <Widget>[if (note.isNotEmpty) RowFact(note, tip: spec.tip?.call(editor, entry), shares: marks.isNotEmpty), ...marks],
      menu: fileRowMenu(editor, entry),
      href: DocumentRoute(editor.store.workspace!.id, entry.kind, entry.id).format(),
      onRename: fileRowRename(editor, entry),
      renameLabel: 'Id',
    );
  }

  bool _key(Editor editor, KeyPress press, LibraryEntry? entry) {
    if (press.key == BoxKey.arrowLeft) {
      editor.actions.showSide(SideTab.library);
      return true;
    }
    return entry != null && fileRowKey(editor, press, entry);
  }

  Widget _nothing(Editor editor, _Facts now, ListState state, _Rows all) {
    if (now.failed case final String reason when all.total == 0) {
      return WorkEmpty.failed(title: 'The files could not be listed', reason: reason, actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => editor.session?.loadCatalog())]);
    }
    if (all.total > 0) {
      return NoMatches(() => editor.view.change(state.clear));
    }
    return WorkEmpty(
      title: 'No ${spec.conversations ? 'conversations' : kindPlural(spec.kind)} yet',
      reason: spec.kind == DocumentKind.recording ? 'Record one in the game: /animus record start <id>' : null,
    );
  }
}

String _newLabel(ListSpec spec) => 'New ${spec.conversations ? 'conversation' : kindNoun(spec.kind)}';

void _create(Editor editor, ListSpec spec) => editor.actions.newFile(NewFile(kind: spec.kind, conversation: spec.conversations));

/// The way back, the search and what stands beside it.
class _Top extends StatelessWidget {
  const _Top(this.editor, this.spec, this.state, this.all);

  final Editor editor;
  final ListSpec spec;
  final ListState state;
  final _Rows all;

  static const BoxStyle _head = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), padding: Insets.only(left: Length.px(6), right: Length.px(12), top: Length.px(6)), shrink: 0);
  static const BoxStyle _title = BoxStyle(grow: 1, minWidth: Length.zero, weight: 600, fontSize: Length.px(13));
  static const BoxStyle _tools = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(6)), shrink: 0);
  static const BoxStyle _search = BoxStyle(grow: 1, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _head
        ], children: <Widget>[
          IconButton(
            icon: ArcaneIcon.chevronLeft(size: IconSize.sm),
            size: ButtonSize.iconSm,
            tooltip: 'Back to the Library',
            onPressed: () {
              editor.actions.showSide(SideTab.library);
              editor.moveOn(<String>['kind-${spec.id}']);
            },
          ),
          StyledBox(id: FileList.nameId, tag: BoxTag.h2, tabIndex: -1, styles: const <BoxStyle>[_title], children: <Widget>[TextRun(spec.label)]),
          WorkCount(all.total),
        ]),
        StyledBox(styles: const <BoxStyle>[
          _tools
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _search
          ], children: <Widget>[
            WorkSearch(
              label: 'Search ${spec.label.toLowerCase().replaceAll('gui', 'GUI')}',
              value: state.query,
              onChanged: (String text) => editor.view.change(() => state.query = text),
              onSubmitted: () {
                if (all.shown.firstOrNull case final LibraryEntry first) editor.actions.open(first.kind, first.id);
              },
            ),
          ]),
          ListFilterButton(
            state: state,
            onChanged: editor.changed,
            sorts: <FilterOption>[for (final ListSort each in spec.sorts) (id: each.id, label: each.label)],
            shows: <FilterOption>[
              (id: problemsFilter.id, label: problemsFilter.label),
              if (editor.session != null) (id: changedFilter.id, label: changedFilter.label),
              for (final ListFilter each in spec.filters) (id: each.id, label: each.label),
            ],
            choices: <FilterChoice>[
              (id: 'folder', label: 'Folder', options: <FilterOption>[for (final String each in all.folders) (id: each, label: each)]),
            ],
          ),
          IconButton(icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: _newLabel(spec), onPressed: () => _create(editor, spec)),
        ]),
      ]);
}

/// One line over a list, with what can be done about it.
class ListHint extends StatelessWidget {
  const ListHint(this.text, {required this.act, required this.onAct, super.key});

  final String text, act;
  final VoidCallback onAct;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.spaceBetween, columnGap: Length.px(8), minHeight: Length.px(28), padding: Insets.only(left: Length.px(14), right: Length.px(8)), fontSize: Length.px(12), shrink: 0);

  @override
  Widget build(BuildContext context) => StyledBox(styles: <BoxStyle>[
        _line,
        BoxStyle(color: WorkColors.of(context).muted),
      ], children: <Widget>[
        StyledBox.text(text, tag: BoxTag.span, semantics: const BoxSemantics(role: BoxRole.status)),
        Button.ghost(label: act, size: ButtonSize.sm, onPressed: onAct),
      ]);
}

/// What the list has to follow.
final class _Facts {
  _Facts(Editor editor, ListSpec spec)
      : mode = editor.view.mode,
        open = editor.marked == null ? null : documentKey(editor.marked!.kind, editor.marked!.documentId),
        waits = editor.session != null && !editor.session!.catalogLoaded && editor.session!.catalogProblem == null && editor.store.library(spec.kind).isEmpty,
        failed = editor.session?.catalogProblem?.text,
        // Facts such as "Worn by 3" are read from the NPCs and the animations.
        revisions = Object.hash(editor.store.libraryRevisionOf(spec.kind), editor.store.libraryRevisionOf(DocumentKind.npc), spec.kind == DocumentKind.rig ? editor.store.libraryRevisionOf(DocumentKind.animation) : 0),
        stamp = editor.view.listState(spec.id).stamp;

  final EditorMode mode;
  final String? open, failed;
  final bool waits;
  final Object revisions, stamp;

  @override
  bool operator ==(Object other) =>
      other is _Facts && other.mode == mode && other.open == open && other.waits == waits && other.failed == failed && other.revisions == revisions && other.stamp == stamp;

  @override
  int get hashCode => Object.hash(mode, open, waits, failed, revisions, stamp);
}

/// The entries of a list after search, filter and order.
final class _Rows {
  factory _Rows(Editor editor, ListSpec spec, ListState state) {
    final List<LibraryEntry> all = <LibraryEntry>[
      for (final LibraryEntry each in editor.store.library(spec.kind))
        if (spec.takes?.call(editor, each) ?? true) each,
    ];
    final List<String> folders = <String>{for (final LibraryEntry each in all) folderOfId(each.id)}.where((String each) => each.isNotEmpty).toList()..sort();
    final Map<String, LibraryEntry> byKey = <String, LibraryEntry>{for (final LibraryEntry each in all) each.key: each};
    if (!state.filtered && state.sort == null && state.query.trim().isEmpty) return _Rows._(all, all.length, folders, byKey);
    final String? folder = state.choices['folder'];
    final List<LibraryRow> found = queryRows(
      <LibraryRow>[
        for (final LibraryEntry each in all)
          if (folder == null || folderOfId(each.id) == folder) _rowOf(editor, spec, each),
      ],
      search: state.query,
      filters: state.filters,
    );
    final List<LibraryEntry> shown = <LibraryEntry>[for (final LibraryRow each in found) byKey[each.key]!];
    if (spec.sorts.where((ListSort each) => each.id == state.sort).firstOrNull case final ListSort sort) shown.sort(sort.compare);
    return _Rows._(shown, all.length, folders, byKey);
  }

  _Rows._(this.shown, this.total, this.folders, this.byId) : ids = <String>[for (final LibraryEntry each in shown) each.key];

  static LibraryRow _rowOf(Editor editor, ListSpec spec, LibraryEntry entry) {
    final LibraryRow row = entryRow('', entry);
    return LibraryRow(
      key: row.key,
      title: row.title,
      meta: spec.note(editor, entry),
      advancedMeta: row.advancedMeta,
      tags: <String>{...row.tags, for (final ListFilter each in spec.filters) if (each.takes(editor, entry)) each.id},
      keywords: row.keywords,
    );
  }

  final List<LibraryEntry> shown;
  final int total;
  final List<String> folders, ids;
  final Map<String, LibraryEntry> byId;
}
