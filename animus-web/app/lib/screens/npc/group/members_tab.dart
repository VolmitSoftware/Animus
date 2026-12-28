import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../frame/library/file_list.dart' show plainRows;
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/group_members.dart';
import '../../../logic/npc/npc_catalog.dart';
import '../../../logic/page/file_facts.dart' show npcLine;
import '../../../logic/page/setting_index.dart';
import '../../../logic/plural.dart';
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../parts/face.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show MutedLine;
import '../../../parts/row_fact.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../../cast/cast_work.dart';
import '../basics/tags_row.dart';
import '../loose_rows.dart';
import '../npc_values.dart';
import 'add_members.dart';

const String _tab = 'members', _first = 'Trait group';

/// The rows of the tab Members, which are those of the file itself.
const List<SettingEntry> memberSettings = <SettingEntry>[
  SettingEntry(r'$.description', 'Description', tab: _tab, group: _first, words: <String>['note', 'about'], tip: 'Shown by /animus groups list.', docs: Docs.groups),
  SettingEntry(r'$.values.tags', 'Tags', tab: _tab, group: _first, words: <String>['label'], tip: 'Every member has them besides its own.', docs: Docs.groupMerge),
];

/// How many letters a description can have.
const int _descriptionLimit = 256;

/// The NPCs that take the settings of a trait group.
class MembersTab extends StatelessWidget {
  const MembersTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => TabColumn(<Widget>[
        LooseRows(
          file,
          group: _first,
          paths: const <String>[r'$.description', r'$.values.tags'],
          also: file.store.libraryRevisionOf(DocumentKind.npc),
          rows: () {
            final FileContext values = file.inside(r'$.values');
            return <Widget>[_Description(file), TagsRow(values, NpcValues(values))];
          },
        ),
        if (!file.finding) _Members(file.id, key: ValueKey<String>('members ${file.id}')),
      ]);
}

class _Description extends StatelessWidget implements SettingPlace {
  const _Description(this.file);

  final FileContext file;

  static const String _path = r'$.description';

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  Widget build(BuildContext context) {
    final String text = asString(file.at(_path)) ?? '';
    return SettingRow(
      file,
      _path,
      warning: text.length > _descriptionLimit ? 'At most $_descriptionLimit letters, this has ${text.length}' : null,
      control: (String id) => WorkText(
        id: id,
        label: 'Description',
        value: text,
        placeholder: 'None',
        onChanged: (String next) => file.edit(_path, next.trim().isEmpty ? null : next, step: 'change description', coalesce: _path),
      ),
    );
  }
}

class _Members extends StatefulWidget {
  const _Members(this.group, {super.key});

  final String group;

  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends State<_Members> {
  Set<String> _picked = const <String>{};
  bool _adding = false;
  final WorkListPlace _place = WorkListPlace();

  static const BoxStyle _part = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero, padding: Insets.only(left: Length.px(4), top: Length.px(8), right: Length.px(4)));
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));
  static const BoxStyle _under = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(WorkSize.gap)));
  static const BoxStyle _long = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(480));

  @override
  Widget build(BuildContext context) => Watch<(Object?, int, bool)>(
        read: (Editor editor) => (editor.store.workspace?.documents, editor.store.libraryRevisionOf(DocumentKind.npc), editor.advanced),
        also: (widget.group, _picked, _adding),
        builder: (BuildContext context, Editor editor, (Object?, int, bool) now) => _list(editor),
      );

  void _remove(Editor editor, List<String> ids) {
    setState(() => _picked = const <String>{});
    unawaited(CastWork(editor).assign(ids, widget.group, assign: false));
  }

  Widget _list(Editor editor) {
    final List<NpcEntry> members = groupMembers(npcEntries(editor.store.workspace?.documents ?? const <AnimusDocument>[]), widget.group);
    final List<String> ids = <String>[for (final NpcEntry each in members) each.key];
    final Set<String> picked = _picked.intersection(ids.toSet());
    final int unread = editor.store.library(DocumentKind.npc).where((LibraryEntry each) => !each.loaded).length;
    return StyledBox(tag: BoxTag.section, styles: const <BoxStyle>[
      _part
    ], children: <Widget>[
      WorkHeading('Members', actions: <Widget>[
        if (members.isNotEmpty) WorkCount(members.length, label: countOf(members.length, 'member')),
        if (picked.isNotEmpty) Button.outline(label: 'Remove ${picked.length}', size: ButtonSize.sm, onPressed: () => _remove(editor, <String>[for (final String id in ids) if (picked.contains(id)) id])),
      ]),
      if (unread > 0) StyledBox(styles: const <BoxStyle>[_words], children: <Widget>[MutedLine('${countOf(unread, 'NPC')} not read yet')]),
      if (members.isEmpty)
        const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('No members yet')])
      else if (members.length > plainRows)
        StyledBox(styles: const <BoxStyle>[
          _long
        ], children: <Widget>[
          WorkLongList(label: 'Members', ids: ids, place: _place, selected: picked, onSelected: _pick, onKey: (KeyPress press, String id) => _key(editor, press, id, picked), row: (int at) => _row(editor, ids[at])),
        ])
      else
        WorkList(label: 'Members', selected: picked, onSelected: _pick, onKey: (KeyPress press, String id) => _key(editor, press, id, picked), children: <Widget>[for (final String id in ids) _row(editor, id)]),
      StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[
        Button.outline(id: 'add-members', label: 'Add members', icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => setState(() => _adding = true)),
      ]),
      if (_adding) AddMembers(group: widget.group, onClose: () => setState(() => _adding = false)),
    ]);
  }

  void _pick(Set<String> next) => setState(() => _picked = next);

  bool _key(Editor editor, KeyPress press, String id, Set<String> picked) {
    if (press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
    _remove(editor, picked.contains(id) ? picked.toList() : <String>[id]);
    return true;
  }

  WorkRow _row(Editor editor, String id) {
    final LibraryEntry? entry = editor.store.libraryEntry(DocumentKind.npc, id);
    return WorkRow(
      id: id,
      name: entry?.name ?? id,
      leading: entry == null ? null : FileFace(entry, size: 20),
      marks: <Widget>[if (entry != null) RowFact(<String>[?npcLine(entry.summary), if (editor.advanced) id].join(', '))],
      onTap: () => editor.actions.open(DocumentKind.npc, id),
      menu: <ArcaneMenuItem>[
        MenuItemAction(label: 'Open', onSelect: () => editor.actions.open(DocumentKind.npc, id)),
        MenuItemAction(label: 'Remove from trait group', shortcut: 'Del', onSelect: () => _remove(editor, <String>[id])),
      ],
    );
  }
}
