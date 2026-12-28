import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../state/library.dart';
import '../../state/workspace_route.dart';
import '../editor_actions.dart';
import '../editor_scope.dart';
import 'file_editor.dart';
import 'file_names.dart';

/// "..." of the open file: what can be done with it as a whole.
class FileMenu extends StatelessWidget {
  const FileMenu(this.file, {required this.beside, required this.onChangeId, super.key});

  final FileContext file;

  /// There is room for the code beside the form.
  final bool beside;

  /// Lets the header edit the id in place of the name.
  final VoidCallback onChangeId;

  @override
  Widget build(BuildContext context) => ArcaneDropdownMenu(
        id: 'file-menu',
        trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'More for this file'),
        alignment: DropdownAlignment.right,
        items: _items(),
      );

  List<ArcaneMenuItem> _items() {
    final Editor editor = file.editor;
    final EditorActions actions = editor.actions;
    final LibraryEntry? entry = fileEntry(file);
    final DocumentRoute route = editor.file!;
    final bool split = route.view == ViewMode.split;
    final List<ArcaneMenuItem> own = editor.editorOf(file.kind).menu(file);
    return <ArcaneMenuItem>[
      if (canDuplicate(file.kind)) MenuItemAction(label: 'Duplicate', icon: ArcaneIcon.copy(size: IconSize.sm), onSelect: () => actions.duplicate(file.latest.document)),
      if (editor.advanced && canChangeId(file.kind)) MenuItemAction(label: 'Change id', icon: ArcaneIcon.pencil(size: IconSize.sm), onSelect: onChangeId),
      if (editor.advanced) MenuItemAction(label: 'Copy id', icon: ArcaneIcon.clipboard(size: IconSize.sm), onSelect: () => unawaited(actions.copyText(file.id, 'Copied ${file.id}'))),
      ...own,
      if (editor.advanced && beside)
        MenuItemCheckbox(
          label: 'Code beside the form',
          checked: split,
          onChanged: (bool _) => editor.go(route.withView(split ? ViewMode.visual : ViewMode.split), replace: true),
        ),
      if (entry != null && entry.changed && editor.session != null)
        MenuItemAction(label: 'Discard changes', icon: ArcaneIcon.undo2(size: IconSize.sm), onSelect: () => unawaited(actions.discard(file.kind, file.id))),
      const MenuItemSeparator(),
      MenuItemAction(label: 'Delete', icon: ArcaneIcon.trash2(size: IconSize.sm), destructive: true, onSelect: () => unawaited(actions.delete(file.kind, file.id))),
    ];
  }
}
