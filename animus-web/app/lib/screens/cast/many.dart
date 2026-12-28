import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/npc/group_model.dart' show npcGroupLimit, npcGroups;
import '../../logic/npc/module_rows.dart' show moduleName;
import '../../logic/npc/npc_bulk.dart';
import '../../logic/npc/npc_catalog.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../parts/face.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/pick/file_picker.dart';
import '../../state/document_loader.dart' show LoadResult;
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../npc/basics/tags_row.dart';
import '../npc/value_chips.dart';
import 'cast_work.dart';
import 'move_dialog.dart';

/// What several picked NPCs share, to change it in one go.
class ManyScreen extends StatefulWidget {
  const ManyScreen({required this.ids, super.key});

  /// At least two, in the order of the list.
  final List<String> ids;

  @override
  State<ManyScreen> createState() => _ManyScreenState();
}

class _ManyScreenState extends State<ManyScreen> {
  Editor? _editor;
  bool _reading = false;

  /// Why some of them are not here, and which.
  String? _fault;
  Set<String> _failed = const <String>{};

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    _editor = EditorScope.of(context);
    unawaited(_read());
  }

  @override
  void didUpdateWidget(ManyScreen oldWidget) {
    if (widget.ids.any((String id) => !oldWidget.ids.contains(id))) unawaited(_read());
  }

  /// Files that only the server has are read before anything about them can
  /// be shown or changed.
  Future<void> _read() async {
    final Editor editor = _editor!;
    final List<String> missing = <String>[for (final String id in widget.ids) if (editor.store.document(DocumentKind.npc, id) == null) id];
    if (editor.session == null || missing.isEmpty) return;
    _reading = true;
    _failed = const <String>{};
    final LoadResult result = await editor.session!.ensureLoaded(<DocumentRef>[for (final String id in missing) DocumentRef(DocumentKind.npc, id)]);
    if (!mounted) return;
    setState(() {
      _reading = false;
      _failed = <String>{for (final String id in missing) if (result.failed.contains(documentKey(DocumentKind.npc, id))) id};
      _fault = result.reason?.text;
    });
  }

  @override
  Widget build(BuildContext context) => Watch<(int, int, bool, bool)>(
        read: (Editor editor) => (editor.store.libraryRevisionOf(DocumentKind.npc), editor.store.libraryRevisionOf(DocumentKind.group), CastWork(editor).canSpawn, editor.phone),
        also: (widget.ids, _reading, _fault, _failed),
        builder: (BuildContext context, Editor editor, (int, int, bool, bool) now) {
          final List<NpcEntry> entries = <NpcEntry>[
            for (final String id in widget.ids)
              if (editor.store.document(DocumentKind.npc, id) case final AnimusDocument document) NpcEntry.of(document),
          ];
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            _header(editor),
            if (_reading)
              WorkLoading('Reading ${countOf(widget.ids.length, 'NPC')}')
            else if (entries.isEmpty)
              WorkEmpty.failed(title: 'The NPCs could not be read', reason: _fault, actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => setState(() => unawaited(_read())))])
            else
              WorkScroll(id: 'many-form', maxWidth: 760, child: _Form(entries, leftOut: _failed.toList(), why: _fault, onRetry: () => setState(() => unawaited(_read())), spawns: now.$3)),
          ]);
        },
      );

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _title = BoxStyle(margin: Insets.only(right: Length.px(12)), fontSize: Length.px(13), weight: 600, whiteSpace: WhiteSpace.nowrap, shrink: 0);

  Widget _header(Editor editor) => WorkBar.header(
        label: 'Selection',
        start: <Widget>[if (editor.phone) IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'All files', semanticLabel: 'Back to the list', onPressed: () => editor.actions.showList(DocumentKind.npc))],
        middle: StyledBox.text(countOf(widget.ids.length, 'NPC'), tag: BoxTag.h1, styles: const <BoxStyle>[_title]),
        end: <Widget>[Button.ghost(label: 'Clear', semanticLabel: 'Clear the selection', size: ButtonSize.sm, onPressed: () => editor.actions.pick(const <String>{}))],
      );
}

class _Form extends StatefulWidget {
  const _Form(this.entries, {required this.leftOut, required this.why, required this.onRetry, required this.spawns});

  final List<NpcEntry> entries;

  /// The ids that could not be read, and why.
  final List<String> leftOut;
  final String? why;
  final VoidCallback onRetry;

  /// Spawning on the server is open to this person.
  final bool spawns;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  /// How many faces stand there before a number takes over.
  static const int _faces = 24;

  static const BoxStyle _strip = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(12), rowGap: Length.px(6), padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)), minWidth: Length.zero, on: <BoxOn>[
    BoxOn(BoxWhen.atMost(WorkSize.narrow), BoxStyle(wrap: false, overflowX: BoxOverflow.auto)),
  ]);
  static const BoxStyle _face = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), minWidth: Length.zero, maxWidth: Length.px(180), shrink: 0);
  static const BoxStyle _faceName = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(6), minHeight: Length.px(28), minWidth: Length.zero);
  static const BoxStyle _part = BoxStyle(padding: Insets.only(left: Length.px(4), top: Length.px(12), right: Length.px(4)));
  static const BoxStyle _end = BoxStyle(display: BoxDisplay.flex, padding: Insets.only(left: Length.px(12), top: Length.px(20), right: Length.px(12)));

  /// Entries of the last build, so a press that comes after a change of a
  /// file still goes to all of them.
  List<String> get _ids => <String>[for (final NpcEntry each in widget.entries) each.key];

  int get _all => widget.entries.length;

  Map<String, int> _counted(Iterable<String> Function(NpcEntry entry) of) {
    final Map<String, int> counts = <String, int>{};
    for (final NpcEntry entry in widget.entries) {
      for (final String each in of(entry).toSet()) {
        counts[each] = (counts[each] ?? 0) + 1;
      }
    }
    final List<String> names = counts.keys.toList()..sort((String a, String b) => counts[a] == counts[b] ? a.compareTo(b) : counts[b]!.compareTo(counts[a]!));
    return <String, int>{for (final String name in names) name: counts[name]!};
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final CastWork work = CastWork(editor);
    final Map<String, int> modules = _counted((NpcEntry entry) => entry.modules.keys);
    return StyledBox(children: <Widget>[
      _who(editor),
      if (widget.leftOut.isNotEmpty) _left(editor),
      WorkProperties(children: <Widget>[
        if (widget.spawns) _live(work),
        _spawned(work),
        _folder(work),
        _tags(work),
        _groups(editor, work),
      ]),
      if (modules.isNotEmpty) ...<Widget>[
        const StyledBox(styles: <BoxStyle>[_part], children: <Widget>[WorkHeading('Modules')]),
        WorkProperties(children: <Widget>[for (final String key in selectionModules(widget.entries)) _module(work, key, modules[key]!)]),
      ],
      StyledBox(styles: const <BoxStyle>[
        _end
      ], children: <Widget>[
        Button.outline(id: 'many-delete', label: 'Delete ${countOf(_all, 'NPC')}', icon: ArcaneIcon.trash2(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => unawaited(work.delete(_ids))),
      ]),
    ]);
  }

  Widget _who(Editor editor) {
    final List<LibraryEntry> shown = <LibraryEntry>[for (final NpcEntry each in widget.entries.take(_faces)) ?editor.store.libraryEntry(DocumentKind.npc, each.key)];
    return StyledBox(semantics: const BoxSemantics(role: BoxRole.list, label: 'Selected NPCs'), styles: const <BoxStyle>[
      _strip
    ], children: <Widget>[
      for (final LibraryEntry each in shown)
        StyledBox(key: ValueKey<String>(each.key), semantics: const BoxSemantics(role: BoxRole.listItem), styles: const <BoxStyle>[
          _face
        ], children: <Widget>[
          FileFace(each),
          StyledBox.text(each.name, tag: BoxTag.span, styles: const <BoxStyle>[_faceName]),
        ]),
      if (_all > _faces) StyledBox(semantics: const BoxSemantics(role: BoxRole.listItem), children: <Widget>[MutedLine('and ${_all - _faces} more')]),
    ]);
  }

  Widget _left(Editor editor) => WorkNotices(<WorkNotice>[
        WorkNotice(
          id: 'many-left',
          tone: WorkTone.warning,
          text: 'Not read, so left out: ${namesLine(<String>[for (final String id in widget.leftOut) editor.actions.nameOf(DocumentKind.npc, id)])}${widget.why == null ? '' : '. ${widget.why}'}',
          actions: <WorkAction>[WorkAction('Retry', widget.onRetry)],
        ),
      ]);

  Widget _live(CastWork work) => WorkProperty(
        label: 'On the server',
        tip: 'At once, without Apply.',
        control: StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          Button.outline(label: 'Spawn now', size: ButtonSize.sm, onPressed: () => unawaited(work.spawn(_ids, spawn: true))),
          Button.outline(label: 'Despawn now', size: ButtonSize.sm, onPressed: () => unawaited(work.spawn(_ids, spawn: false))),
        ]),
      );

  Widget _spawned(CastWork work) {
    final int on = widget.entries.where((NpcEntry each) => each.spawned).length;
    return WorkProperty(
      label: widget.spawns ? 'Spawned in file' : 'Spawned',
      controlId: 'many-spawned',
      control: StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        OnOff(
          id: 'many-spawned',
          label: 'Spawned',
          value: on == _all ? true : (on == 0 ? false : null),
          onChanged: (bool next) => unawaited(work.change(_ids, (List<NpcEntry> entries) => setSpawned(entries, next), step: next ? 'spawn ${countOf(_all, 'NPC')}' : 'despawn ${countOf(_all, 'NPC')}', done: next ? 'Spawned is on for' : 'Spawned is off for', had: next ? 'had it on' : 'had it off')),
        ),
        if (on > 0 && on < _all) MutedLine('$on on, ${_all - on} off'),
      ]),
    );
  }

  Widget _folder(CastWork work) {
    final Set<String> folders = <String>{for (final NpcEntry each in widget.entries) each.folder};
    return WorkProperty(
      label: 'Folder',
      controlId: 'many-folder',
      control: FolderField(
        id: 'many-folder',
        value: folders.length == 1 ? folders.single : null,
        placeholder: '${folders.length} folders',
        onPicked: (String folder) => unawaited(work.move(_ids, folder)),
      ),
    );
  }

  Widget _tags(CastWork work) {
    final Map<String, int> tags = _counted((NpcEntry entry) => entry.tags);
    void add(String tag) => unawaited(work.change(_ids, (List<NpcEntry> entries) => addTag(entries, tag), step: 'add tag $tag', done: 'Tag $tag added to', had: 'had it'));
    return WorkProperty(
      label: 'Tags',
      controlId: 'many-tags',
      control: ValueChips(
        label: 'Tags',
        chips: <ValueChip>[
          for (final MapEntry<String, int> each in tags.entries)
            ValueChip(
              each.key,
              count: each.value == _all ? null : each.value,
              onAll: each.value == _all ? null : () => add(each.key),
              allLabel: 'Give all ${each.key}',
              onRemove: () => unawaited(work.change(_ids, (List<NpcEntry> entries) => removeTag(entries, each.key), step: 'remove tag ${each.key}', done: 'Tag ${each.key} taken off', had: 'did not have it')),
            ),
        ],
        // A tag that only some of them have can still go to the others.
        add: TagPicker(id: 'many-tags', without: <String>{for (final MapEntry<String, int> each in tags.entries) if (each.value == _all) each.key}, onPicked: add),
      ),
    );
  }

  Widget _groups(Editor editor, CastWork work) {
    final Map<String, int> groups = _counted((NpcEntry entry) => npcGroups(entry.json));
    if (groups.isEmpty && editor.store.library(DocumentKind.group).isEmpty) return const StyledBox();
    final bool full = widget.entries.any((NpcEntry each) => npcGroups(each.json).length >= npcGroupLimit);
    return WorkProperty(
      label: 'Trait groups',
      controlId: 'many-groups',
      control: ValueChips(
        label: 'Trait groups',
        chips: <ValueChip>[
          for (final MapEntry<String, int> each in groups.entries)
            ValueChip(
              each.key,
              count: each.value == _all ? null : each.value,
              onOpen: () => editor.actions.open(DocumentKind.group, each.key),
              onAll: each.value == _all || full ? null : () => unawaited(work.assign(_ids, each.key, assign: true)),
              allLabel: 'Give all ${each.key}',
              onRemove: () => unawaited(work.assign(_ids, each.key, assign: false)),
              wrong: editor.store.libraryEntry(DocumentKind.group, each.key) == null,
              note: editor.store.libraryEntry(DocumentKind.group, each.key) == null ? 'Not in this workspace' : null,
            ),
        ],
        add: FilePicker(
          id: 'many-groups',
          kind: DocumentKind.group,
          value: null,
          label: 'Add trait group',
          adds: true,
          opens: false,
          makes: false,
          typed: false,
          because: full ? 'One of them has $npcGroupLimit already' : null,
          where: (LibraryEntry entry) => groups[entry.id] != _all,
          whereKey: groups.toString(),
          onChanged: (String? group) {
            if (group != null) unawaited(work.assign(_ids, group, assign: true));
          },
        ),
      ),
    );
  }

  Widget _module(CastWork work, String key, int carried) {
    final String name = moduleName(key);
    final bool switches = toggleableModules.contains(key);
    final int on = switches ? widget.entries.where((NpcEntry each) => each.modules[key] is Map<String, Object?> && (each.modules[key]! as Map<String, Object?>)['enabled'] != false).length : 0;
    final int off = carried - on, without = _all - carried;
    return WorkProperty(
      label: name,
      tools: <Widget>[
        IconButton(
          icon: ArcaneIcon.x(size: IconSize.sm),
          tooltip: 'Remove $name',
          size: ButtonSize.iconSm,
          onPressed: () => unawaited(work.change(_ids, (List<NpcEntry> entries) => removeModule(entries, key), step: 'remove $name', done: '$name removed from', had: 'did not have it')),
        ),
      ],
      control: StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        if (switches)
          OnOff(
            label: name,
            value: on == _all ? true : (off == _all ? false : null),
            onChanged: (bool next) => unawaited(work.change(_ids, (List<NpcEntry> entries) => setModuleEnabled(entries, key, next), step: 'turn $name ${next ? 'on' : 'off'}', done: 'Turned ${next ? 'on' : 'off'} $name for', had: next ? 'had it on' : 'had it off')),
          ),
        if (!switches || without > 0 || (on > 0 && off > 0))
          MutedLine(<String>[
            if (!switches) 'On $carried of $_all' else ...<String>[
              if (on > 0) '$on on',
              if (off > 0) '$off off',
              if (without > 0) '$without without it',
            ],
          ].join(', ')),
      ]),
    );
  }
}
