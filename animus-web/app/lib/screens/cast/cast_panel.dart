import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_actions.dart' show castListId;
import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../frame/library/file_list.dart' show ListHint, plainRows;
import '../../frame/library/file_rows.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_paths.dart';
import '../../logic/page/file_facts.dart' show npcLine;
import '../../logic/page/npc_list_rows.dart';
import '../../logic/plural.dart';
import '../../model/display_name.dart' show needsPath;
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/no_matches.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../../state/workspace_route.dart';
import '../town/town_list.dart';
import 'cast_rows.dart';
import 'cast_top.dart';
import 'cast_work.dart';
import 'move_dialog.dart';

/// The tab of the side column with every NPC, and the page of the NPCs on a
/// phone.
class CastPanel extends StatefulWidget {
  const CastPanel({super.key});

  @override
  State<CastPanel> createState() => _CastPanelState();
}

class _CastPanelState extends State<CastPanel> {
  List<LibraryEntry>? _entries;
  List<NpcListItem> _items = const <NpcListItem>[];
  Object? _stamp;
  CastRows? _rows;

  /// The open NPC, whose row was brought into sight.
  String? _shown;

  /// Each row has a check, so a finger can pick several. It ends with the
  /// last pick.
  bool _checks = false, _picks = false;
  List<String>? _moving;
  String? _movingFolder;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _pad = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _Facts.new,
        also: (_checks, _moving, _movingFolder),
        builder: (BuildContext context, Editor editor, _Facts now) => _panel(editor, now),
      );

  /// The rows are worked out again only for other NPCs or another view of
  /// them, and a list of thousands looks at its ids only when they are new.
  CastRows _rowsNow(Editor editor, ListState state) {
    final List<LibraryEntry> entries = editor.store.library(DocumentKind.npc);
    final Object stamp = state.stamp;
    if (!identical(entries, _entries)) {
      _entries = entries;
      _items = npcListItems('', entries);
      _rows = null;
    }
    if (_rows == null || stamp != _stamp) {
      _stamp = stamp;
      _rows = CastRows(_items, state);
    }
    return _rows!;
  }

  Widget _panel(Editor editor, _Facts now) {
    final ListState state = editor.view.listState('npc');
    if (now.open != _shown) {
      _shown = now.open;
      if (now.open case final String open) {
        openFoldersOf(open, state.closedFolders);
        editor.window.afterBuild(() => _bringUp(editor, state, open));
      }
    }
    final CastRows rows = _rowsNow(editor, state);
    if (now.focuses) editor.window.afterBuild(() => editor.window.afterBuild(() => _takeFocus(editor, state)));
    if (now.picked.isNotEmpty) {
      _picks = true;
    } else if (_picks) {
      _picks = _checks = false;
    }
    // Simple has no picks, so those of Advanced end with it.
    if (!now.advanced && now.picked.isNotEmpty) editor.window.afterBuild(() => editor.actions.pick(const <String>{}));
    return StyledBox(styles: const <BoxStyle>[
      _fill
    ], children: <Widget>[
      CastTop(state: state, rows: rows, items: _items, folder: _folderNow(now)),
      // With nothing left, the list itself says so and clears.
      if (rows.shown > 0 && (state.filtered || state.query.trim().isNotEmpty)) ListHint('${rows.shown} of ${rows.total}', act: 'Clear', onAct: () => editor.view.change(state.clear)),
      // The page of several NPCs has its own count and way out.
      if (now.advanced && (now.phone ? _checks || now.picked.length > 1 : _checks && now.picked.length < 2)) _picksLine(editor, now),
      if (now.town case final int people when people > 0) _town(editor, now, people),
      _list(editor, now, state, rows),
      if (_moving case final List<String> ids) MoveDialog.npcs(ids, onClose: () => setState(() => _moving = null)),
      if (_movingFolder case final String folder) MoveDialog.folder(folder, onClose: () => setState(() => _movingFolder = null)),
    ]);
  }

  /// Where a new NPC goes: beside the chosen one.
  String? _folderNow(_Facts now) => switch (now.picked.lastOrNull ?? now.open) {
        final String id => npcFolderOf(id),
        null => null,
      };

  void _bringUp(Editor editor, ListState state, String id) {
    final String key = '$_npcKey$id';
    if ((_rows?.rows.length ?? 0) > plainRows) {
      state.place.show(key);
    } else {
      editor.window.reveal(key, nearest: true);
    }
  }

  /// `B` leads to the open NPC, or to the first row while it is filtered out.
  void _takeFocus(Editor editor, ListState state) {
    if (!mounted || !editor.view.focusesCast) return;
    editor.view.focusesCast = false;
    final CastRows? rows = _rows;
    if (rows == null || rows.rows.isEmpty) return;
    final String open = '$_npcKey${editor.marked?.documentId}';
    final String key = editor.marked?.kind == DocumentKind.npc && rows.byKey.containsKey(open) ? open : rows.keys.first;
    rows.rows.length > plainRows ? state.place.show(key, focuses: true) : editor.window.focus(key);
  }

  static const String _npcKey = 'npc:';

  Widget _picksLine(Editor editor, _Facts now) => ListHint(
        '${now.picked.length} selected',
        act: editor.phone && now.picked.length > 1 ? 'Change them' : 'Done',
        onAct: () {
          if (editor.phone && now.picked.length > 1) return editor.actions.showPicked();
          setState(() => _checks = false);
          editor.actions.pick(const <String>{});
        },
      );

  /// All of them in one place.
  static Widget _town(Editor editor, _Facts now, int people) => StyledBox(styles: const <BoxStyle>[
        BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6)), shrink: 0)
      ], children: <Widget>[
        WorkList(label: 'Town', children: <Widget>[
          WorkRow(
            id: 'cast-town',
            name: 'Town',
            leading: ArcaneIcon.castle(size: IconSize.sm),
            active: now.inTown,
            href: TownRoute(editor.store.workspace!.id).format(),
            marks: <Widget>[WorkCount(people, label: countOf(people, 'NPC'))],
          ),
        ]),
      ]);

  Widget _list(Editor editor, _Facts now, ListState state, CastRows rows) {
    if (now.waits) return const WorkLoading('Loading NPCs');
    if (rows.rows.isEmpty) return _nothing(editor, now, state, rows);
    final CastPicks picks = CastPicks(_items, rows.rows);
    final Set<String>? selected = now.advanced ? picks.keysOf(now.picked) : null;
    final ValueChanged<Set<String>>? onSelected = now.advanced ? (Set<String> next) => editor.actions.pick(picks.after(editor.view.picked, next)) : null;
    bool onKey(KeyPress press, String key) => _key(editor, press, rows.byKey[key]);
    final void Function(List<String> from, String? onto)? onDrop = now.advanced ? (List<String> from, String? onto) => _drop(editor, from, onto) : null;
    final bool Function(List<String> from, String? onto)? canDrop = now.advanced ? _canDrop : null;
    if (rows.rows.length > plainRows) {
      return StyledBox(id: castListId, styles: const <BoxStyle>[
        _fill,
        _pad
      ], children: <Widget>[
        WorkLongList(label: 'NPCs', ids: rows.keys, place: state.place, selected: selected, onSelected: onSelected, checks: _checks, onKey: onKey, onDrop: onDrop, canDrop: canDrop, row: (int at) => _row(editor, now, rows.rows[at])),
      ]);
    }
    return WorkScroll(
      id: 'cast-scroll',
      child: StyledBox(id: castListId, styles: const <BoxStyle>[
        _pad
      ], children: <Widget>[
        WorkList(label: 'NPCs', selected: selected, onSelected: onSelected, checks: _checks, onKey: onKey, onDrop: onDrop, canDrop: canDrop, children: <Widget>[for (final CastRow each in rows.rows) _row(editor, now, each)]),
      ]),
    );
  }

  Widget _nothing(Editor editor, _Facts now, ListState state, CastRows rows) {
    if (rows.total == 0) {
      if (now.failed case final String reason) {
        return WorkEmpty.failed(title: 'The NPCs could not be listed', reason: reason, actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => unawaited(editor.session?.loadCatalog()))]);
      }
      return const WorkEmpty(title: 'No NPCs yet');
    }
    return NoMatches(() => editor.view.change(state.clear));
  }

  // The rows.

  WorkRow _row(Editor editor, _Facts now, CastRow row) => switch (row) {
        final FolderRow folder => _folder(editor, now, folder),
        final NpcRow npc => _npc(editor, now, npc),
      };

  WorkRow _folder(Editor editor, _Facts now, FolderRow row) {
    void turn() => editor.view.change(() {
          final Set<String> closed = editor.view.listState('npc').closedFolders;
          row.open ? closed.add(row.path) : closed.remove(row.path);
        });
    final bool real = row.path.isNotEmpty;
    return WorkRow(
      id: row.key,
      name: row.name,
      depth: row.depth,
      expanded: row.open,
      onTap: turn,
      marks: <Widget>[WorkCount(row.count, label: countOf(row.count, 'NPC'))],
      onRename: now.advanced && real ? (String name) => unawaited(_renameFolder(editor, row.path, name)) : null,
      renameLabel: 'Folder',
      menu: <ArcaneMenuItem>[
        if (now.advanced) ...<ArcaneMenuItem>[
          MenuItemAction(label: 'New NPC here', icon: ArcaneIcon.plus(size: IconSize.sm), onSelect: () => editor.actions.newFile(NewFile(kind: DocumentKind.npc, folder: row.path))),
          if (real) ...<ArcaneMenuItem>[
            const WorkRenameItem(),
            MenuItemAction(label: 'Move folder', icon: ArcaneIcon.folderInput(size: IconSize.sm), onSelect: () => setState(() => _movingFolder = row.path)),
          ],
        ],
      ],
    );
  }

  Future<void> _renameFolder(Editor editor, String path, String name) async {
    final String next = typedFolder(name);
    if (next.isEmpty) return;
    final String? fault = await CastWork(editor).moveFolder(path, npcIdIn(npcParentFolder(path), next));
    if (fault != null) editor.toasts.say('Not renamed. $fault', tone: WorkTone.warning);
  }

  WorkRow _npc(Editor editor, _Facts now, NpcRow row) {
    final LibraryEntry entry = row.entry;
    final bool unnamed = needsPath(entry.kind, entry.name);
    final String about = <String>[?npcLine(entry.summary, place: unnamed), if (now.advanced) entry.id].join(', ');
    return WorkRow(
      id: row.key,
      name: entry.name,
      depth: row.depth,
      content: _NameWith(entry, about),
      leading: FileFace(entry, size: 20),
      active: entry.id == now.open,
      lit: editor.reveal.litFile(entry.key),
      href: DocumentRoute(editor.store.workspace!.id, entry.kind, entry.id).format(),
      marks: <Widget>[
        // Two without a name are told apart by where they stand.
        if (unnamed) RowFact(_spot(entry)) else if (row.note case final String note) RowFact(note),
        if (entry.summary.spawned == false && entry.draft != DraftState.deleted) const RowFact('Despawned'),
        ...fileMarks(entry),
      ],
      menu: _menu(editor, now, entry),
      onRename: _renames(editor, entry),
    );
  }

  static String _spot(LibraryEntry entry) => <double?>[entry.summary.x, entry.summary.y, entry.summary.z].nonNulls.map((double each) => '${each.floor()}').join(' ');

  /// A name without codes is edited in the row. One with codes would lose
  /// them there, so F2 leads to its field.
  ValueChanged<String>? _renames(Editor editor, LibraryEntry entry) {
    final JsonMap json = asMap(editor.store.document(entry.kind, entry.id)?.json);
    if (json['name'] != entry.name) return null;
    return (String name) {
      if (name.trim().isEmpty || name == entry.name) return;
      unawaited(editor.store.commit(documents: <DocumentChange>[
        DocumentChange.update(entry.kind, entry.id, (Object? latest) => <String, Object?>{...asMap(latest), 'name': name.trim()}),
      ], label: 'rename to ${name.trim()}'));
    };
  }

  List<ArcaneMenuItem> _menu(Editor editor, _Facts now, LibraryEntry entry) {
    final CastWork work = CastWork(editor);
    final bool gone = entry.draft == DraftState.deleted;
    return fileRowMenu(editor, entry, more: <ArcaneMenuItem>[
      if (!gone) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Move to folder', icon: ArcaneIcon.folderInput(size: IconSize.sm), onSelect: () => setState(() => _moving = _together(entry.id))),
        if (now.advanced)
          MenuItemAction(
              label: 'Select',
              icon: ArcaneIcon.squareCheck(size: IconSize.sm),
              onSelect: () {
                setState(() => _checks = true);
                editor.actions.pick(<String>{...editor.view.picked, entry.id});
              }),
        if (now.spawns && entry.draft != DraftState.created)
          entry.summary.spawned == true
              ? MenuItemAction(label: 'Despawn now', icon: ArcaneIcon.square(size: IconSize.sm), onSelect: () => unawaited(work.spawn(_together(entry.id), spawn: false)))
              : MenuItemAction(label: 'Spawn now', icon: ArcaneIcon.play(size: IconSize.sm), onSelect: () => unawaited(work.spawn(_together(entry.id), spawn: true))),
      ],
    ]);
  }

  /// What the menu of a row acts on: every picked NPC when the row is one of
  /// them.
  List<String> _together(String id) {
    final Set<String> picked = EditorScope.of(context).view.picked;
    return picked.contains(id) ? picked.toList() : <String>[id];
  }

  bool _key(Editor editor, KeyPress press, CastRow? row) {
    if (row is! NpcRow) return false;
    final bool deletes = press.key == BoxKey.delete || press.key == BoxKey.backspace;
    if (deletes && _together(row.entry.id).length > 1) {
      unawaited(CastWork(editor).delete(_together(row.entry.id)));
      return true;
    }
    return fileRowKey(editor, press, row.entry);
  }

  // Drag and drop.

  static bool _canDrop(List<String> from, String? onto) {
    final String? to = onto == null ? '' : folderOfKey(onto);
    if (to == null) return false;
    final List<String> folders = <String>[for (final String key in from) ?folderOfKey(key)];
    if (folders.isEmpty) return true;
    // One folder with its NPCs can go into another one.
    return folders.length == 1 && folders.single.isNotEmpty && !npcFolderWithin(to, folders.single) && npcParentFolder(folders.single) != to;
  }

  void _drop(Editor editor, List<String> from, String? onto) {
    final String to = onto == null ? '' : folderOfKey(onto)!;
    final CastWork work = CastWork(editor);
    final String? folder = <String>[for (final String key in from) ?folderOfKey(key)].firstOrNull;
    if (folder == null) {
      unawaited(work.move(<String>[for (final String key in from) ?npcOfKey(key)], to));
    } else {
      unawaited(work.moveFolder(folder, npcIdIn(to, npcFolderName(folder))).then((String? fault) {
        if (fault != null) editor.toasts.say('Not moved. $fault', tone: WorkTone.warning);
      }));
    }
  }
}

/// The name of a row, with what a resting pointer and a screen reader are
/// told about the NPC.
class _NameWith extends StatelessWidget {
  const _NameWith(this.entry, this.about);

  final LibraryEntry entry;
  final String about;

  static const BoxStyle _name = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, display: BoxDisplay.block);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.span, title: about.isEmpty ? null : about, styles: const <BoxStyle>[_name], children: <Widget>[struckName(entry) ?? StyledBox.text(entry.name, tag: BoxTag.span)]);
}

/// What the panel has to follow.
final class _Facts {
  _Facts(Editor editor)
      : advanced = editor.advanced,
        open = editor.marked?.kind == DocumentKind.npc ? editor.marked!.documentId : null,
        waits = _waits(editor.session, editor),
        failed = editor.session?.catalogProblem?.text,
        spawns = CastWork(editor).canSpawn,
        phone = editor.phone,
        focuses = editor.view.focusesCast,
        inTown = editor.place == Place.town,
        town = editor.store.workspace == null ? 0 : townPlan(editor).spots.length,
        revision = Object.hash(editor.store.libraryRevisionOf(DocumentKind.npc), editor.store.workspace?.id),
        stamp = editor.view.listState('npc').stamp,
        picked = <String>{...editor.view.picked};

  static bool _waits(LiveSession? session, Editor editor) => session != null && !session.catalogLoaded && session.catalogProblem == null && editor.store.library(DocumentKind.npc).isEmpty;

  final bool advanced, waits, spawns, phone, focuses, inTown;
  final int town;
  final String? open, failed;
  final Object revision, stamp;
  final Set<String> picked;

  @override
  bool operator ==(Object other) =>
      other is _Facts &&
      other.advanced == advanced &&
      other.open == open &&
      other.waits == waits &&
      other.failed == failed &&
      other.spawns == spawns &&
      other.phone == phone &&
      other.focuses == focuses &&
      other.inTown == inTown &&
      other.town == town &&
      other.revision == revision &&
      other.stamp == stamp &&
      other.picked.length == picked.length &&
      other.picked.containsAll(picked);

  @override
  int get hashCode => Object.hash(advanced, open, waits, failed, spawns, phone, inTown, town, revision, stamp, picked.length);
}
