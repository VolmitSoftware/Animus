import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/npc/npc_paths.dart';
import '../../logic/page/npc_list_rows.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import 'cast_work.dart';

/// Every folder that holds NPCs, in the order of the tree.
List<(String, int)> castFolders(Editor editor) => npcFolderCounts(npcListItems('', editor.store.library(DocumentKind.npc)));

/// A folder of the cast: one that is there, a new one by its path, or none.
class FolderField extends StatelessWidget {
  const FolderField({required this.onPicked, this.value, this.id, this.label = 'Folder', this.without, this.placeholder = 'Choose or type one', super.key});

  final ValueChanged<String> onPicked;

  /// The chosen path, empty for no folder, or null while nothing is.
  final String? value;
  final String? id;
  final String label;

  /// Not offered, with everything below it.
  final String? without;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return PickField<String>(
      id: id,
      label: label,
      value: value,
      shown: value == null ? null : castFolderName(value!),
      placeholder: placeholder,
      nothing: 'Use lowercase letters, digits, _ and -, with / between folders',
      picks: () => <Pick<String>>[
        const Pick<String>('', 'No folder'),
        for (final (String folder, int count) in castFolders(editor))
          if (without == null || !npcFolderWithin(folder, without!)) Pick<String>(folder, folder, detail: countOf(count, 'NPC')),
      ],
      free: true,
      typed: (String text) {
        final String folder = typedFolder(text);
        return folder.isEmpty || npcFolderProblem(folder) != null ? null : folder;
      },
      onPicked: onPicked,
    );
  }
}

/// Asks where NPCs or a whole folder should go.
class MoveDialog extends StatefulWidget {
  const MoveDialog.npcs(this.ids, {required this.onClose, super.key}) : folder = null;
  const MoveDialog.folder(String this.folder, {required this.onClose, super.key}) : ids = const <String>[];

  final List<String> ids;
  final String? folder;
  final VoidCallback onClose;

  @override
  State<MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<MoveDialog> {
  String? _to, _fault;
  bool _busy = false;

  Future<void> _move(Editor editor) async {
    final CastWork work = CastWork(editor);
    setState(() => _busy = true);
    String? fault;
    if (widget.folder case final String from) {
      fault = await work.moveFolder(from, npcIdIn(_to!, npcFolderName(from)));
    } else {
      await work.move(widget.ids, _to!);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _fault = fault;
    });
    if (fault == null) widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return ArcaneDialog(
      isOpen: true,
      title: widget.folder == null ? 'Move ${widget.ids.length == 1 ? editor.actions.nameOf(DocumentKind.npc, widget.ids.single) : countOf(widget.ids.length, 'NPC')}' : 'Move the folder ${widget.folder}',
      maxWidth: 420,
      onClose: widget.onClose,
      actions: <Widget>[
        Button.outline(label: 'Cancel', size: ButtonSize.sm, onPressed: widget.onClose),
        Button(label: 'Move', loadingLabel: 'Moving', size: ButtonSize.sm, loading: _busy, disabled: _to == null, onPressed: () => _move(editor)),
      ],
      child: StyledBox(children: <Widget>[
        WorkProperties(children: <Widget>[
          WorkProperty(
            label: 'To',
            controlId: 'move-to',
            control: FolderField(
              id: 'move-to',
              label: 'To',
              value: _to,
              without: widget.folder,
              onPicked: (String folder) => setState(() {
                _to = folder;
                _fault = null;
              }),
            ),
          ),
        ]),
        if (_fault case final String fault) FaultLine(fault),
      ]),
    );
  }
}
