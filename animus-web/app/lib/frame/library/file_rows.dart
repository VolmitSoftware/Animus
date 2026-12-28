import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/change_sets.dart' show DraftState;
import '../../logic/page/file_facts.dart' show draftLabel;
import '../../logic/page/file_names.dart';
import '../../model/animus_document.dart';
import '../../parts/form/fault_count.dart';
import '../../state/library.dart';
import '../editor_actions.dart';
import '../editor_scope.dart';

const BoxStyle _struck = BoxStyle(decoration: TextDecoration.lineThrough, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

/// How a file stands, at the end of its row: a dot for what is not applied
/// or was changed on the server too, and the number of its problems.
List<Widget> fileMarks(LibraryEntry entry) => <Widget>[
      if (entry.stale)
        const WorkMark('Changed on the server too', tone: WorkTone.warning)
      else if (draftLabel(entry.draft) case final String words)
        WorkMark(words == 'Not applied' ? words : '$words, not applied', tone: WorkTone.accent),
      if (entry.problems > 0) FaultCount(entry.problems),
    ];

/// The name of a file that is deleted here and not on the server yet; null
/// for any other, whose row draws the name itself.
Widget? struckName(LibraryEntry entry) => entry.draft == DraftState.deleted ? StyledBox.text(entry.name, tag: BoxTag.span, styles: const <BoxStyle>[_struck]) : null;

/// What can be done with a file from its row. [more] stands before Delete.
List<ArcaneMenuItem> fileRowMenu(Editor editor, LibraryEntry entry, {List<ArcaneMenuItem> more = const <ArcaneMenuItem>[]}) {
  final EditorActions actions = editor.actions;
  final AnimusDocument? document = editor.store.document(entry.kind, entry.id);
  final bool changed = entry.changed && entry.loaded;
  return <ArcaneMenuItem>[
    MenuItemAction(label: 'Open', icon: ArcaneIcon.squareArrowOutUpRight(size: IconSize.sm), onSelect: () => actions.open(entry.kind, entry.id)),
    if (document != null && canDuplicate(entry.kind))
      MenuItemAction(label: 'Duplicate', icon: ArcaneIcon.copy(size: IconSize.sm), onSelect: () => actions.duplicate(editor.store.shown(entry.kind, entry.id) ?? document)),
    ...more,
    if (changed) MenuItemAction(label: 'Discard changes', icon: ArcaneIcon.undo2(size: IconSize.sm), onSelect: () => unawaited(actions.discard(entry.kind, entry.id))),
    if (entry.draft != DraftState.deleted)
      MenuItemAction(label: 'Delete', icon: ArcaneIcon.trash2(size: IconSize.sm), shortcut: 'Del', destructive: true, onSelect: () => unawaited(actions.delete(entry.kind, entry.id))),
  ];
}

/// F2 and Delete on the row of a file. A name that is a setting is edited in
/// the file; other files are renamed by their id.
bool fileRowKey(Editor editor, KeyPress press, LibraryEntry entry) {
  switch (press.key) {
    case BoxKey.delete || BoxKey.backspace when entry.draft != DraftState.deleted:
      unawaited(editor.actions.delete(entry.kind, entry.id));
      return true;
    case BoxKey.f2 when namePathOf(entry.kind) != null:
      editor.actions.openAt(entry.kind, entry.id, namePathOf(entry.kind)!);
      return true;
    case _:
      return false;
  }
}

/// Renames a file that goes by its id; null for one whose name is a setting.
void Function(String name)? fileRowRename(Editor editor, LibraryEntry entry) => namePathOf(entry.kind) != null || !canChangeId(entry.kind) || !entry.loaded
    ? null
    : (String name) => unawaited(editor.actions.renameFile(entry.kind, entry.id, name));
