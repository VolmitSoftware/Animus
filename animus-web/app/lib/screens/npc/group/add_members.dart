import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/editor_scope.dart';
import '../../../logic/npc/group_members.dart';
import '../../../logic/npc/npc_catalog.dart';
import '../../../logic/page/file_facts.dart' show npcLine;
import '../../../logic/plural.dart';
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../parts/face.dart';
import '../../../parts/no_matches.dart';
import '../../../parts/row_fact.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../../cast/cast_work.dart';

/// Every NPC that is no member yet. A press adds one and the list stays
/// open; with checks several are added in one step.
class AddMembers extends StatefulWidget {
  const AddMembers({required this.group, required this.onClose, super.key});

  final String group;
  final VoidCallback onClose;

  @override
  State<AddMembers> createState() => _AddMembersState();
}

class _AddMembersState extends State<AddMembers> {
  String _query = '';
  Set<String> _picked = const <String>{};
  List<String> _ids = const <String>[];

  static const BoxStyle _body = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(8), height: Length.px(420), maxHeight: Length.vh(60), minHeight: Length.zero);
  static const BoxStyle _list = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<(Object?, bool)>(
        read: (Editor editor) => (editor.store.workspace?.documents, editor.advanced),
        also: (widget.group, _query, _picked),
        builder: (BuildContext context, Editor editor, (Object?, bool) now) => _dialog(editor),
      );

  void _add(Editor editor, List<String> ids) {
    setState(() => _picked = const <String>{});
    unawaited(CastWork(editor).assign(ids, widget.group, assign: true));
  }

  bool _fits(LibraryEntry entry, List<String> words) {
    final String text = '${entry.name} ${entry.id} ${entry.summary.tags.join(' ')} ${npcLine(entry.summary) ?? ''}'.toLowerCase();
    return words.every(text.contains);
  }

  Widget _dialog(Editor editor) {
    final List<NpcEntry> free = groupCandidates(npcEntries(editor.store.workspace?.documents ?? const <AnimusDocument>[]), widget.group);
    final List<String> words = _query.toLowerCase().split(RegExp(r'\s+')).where((String word) => word.isNotEmpty).toList();
    final List<LibraryEntry> shown = <LibraryEntry>[
      for (final NpcEntry each in free)
        if (editor.store.libraryEntry(DocumentKind.npc, each.key) case final LibraryEntry entry when _fits(entry, words)) entry,
    ]..sort((LibraryEntry a, LibraryEntry b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final List<String> ids = <String>[for (final LibraryEntry each in shown) each.id];
    // The list looks at new ids only in a new list.
    if (ids.join('\n') != _ids.join('\n')) _ids = ids;
    final Set<String> picked = _picked.intersection(ids.toSet());
    return ArcaneDialog(
      isOpen: true,
      title: 'Add members',
      maxWidth: 520,
      onClose: widget.onClose,
      actions: <Widget>[
        if (picked.isNotEmpty) Button(label: 'Add ${countOf(picked.length, 'NPC')}', size: ButtonSize.sm, onPressed: () => _add(editor, <String>[for (final String id in ids) if (picked.contains(id)) id])),
        Button.outline(label: 'Done', size: ButtonSize.sm, onPressed: widget.onClose),
      ],
      child: StyledBox(styles: const <BoxStyle>[
        _body
      ], children: <Widget>[
        WorkSearch(
          label: 'Search NPCs',
          value: _query,
          autofocus: true,
          matches: words.isEmpty ? null : shown.length,
          onChanged: (String text) => setState(() => _query = text),
          onSubmitted: () {
            if (shown.firstOrNull case final LibraryEntry first) _add(editor, <String>[first.id]);
          },
        ),
        StyledBox(styles: const <BoxStyle>[
          _list
        ], children: <Widget>[
          if (free.isEmpty)
            const WorkEmpty(title: 'Every NPC is a member already')
          else if (shown.isEmpty)
            NoMatches(() => setState(() => _query = ''))
          else
            WorkLongList(
              label: 'NPCs',
              ids: _ids,
              checks: true,
              selected: picked,
              onSelected: (Set<String> next) => setState(() => _picked = next),
              row: (int at) => WorkRow(
                id: shown[at].id,
                name: shown[at].name,
                leading: FileFace(shown[at], size: 20),
                marks: <Widget>[RowFact(<String>[?npcLine(shown[at].summary), if (editor.advanced) shown[at].id].join(', '))],
                onTap: () => _add(editor, <String>[shown[at].id]),
              ),
            ),
        ]),
      ]),
    );
  }
}
