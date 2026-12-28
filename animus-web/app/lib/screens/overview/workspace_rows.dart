import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_actions.dart' show workspaceNameId;
import '../../frame/editor_scope.dart';
import '../../state/workspace_repository.dart';
import '../server/fact_row.dart';

/// The name of a workspace of this browser, and that no server has it.
class WorkspaceRows extends StatefulWidget {
  const WorkspaceRows({super.key});

  @override
  State<WorkspaceRows> createState() => _WorkspaceRowsState();
}

class _WorkspaceRowsState extends State<WorkspaceRows> {
  /// What somebody types, until it is kept.
  String? _typed;

  void _keep(Editor editor, WorkspaceSnapshot open) {
    final String? typed = _typed?.trim();
    if (typed == null) return;
    setState(() => _typed = null);
    if (typed.isEmpty || typed == open.name) return;
    unawaited(editor.store.renameWorkspace(open.id, typed));
  }

  @override
  Widget build(BuildContext context) => Watch<(String, String)>(
        read: (Editor editor) => (editor.store.workspace?.id ?? '', editor.store.workspace?.name ?? ''),
        also: _typed,
        builder: (BuildContext context, Editor editor, (String, String) now) {
          final WorkspaceSnapshot? open = editor.store.workspace;
          if (open == null) return const StyledBox();
          return WorkProperties(children: <Widget>[
            WorkProperty(
              label: 'Name',
              controlId: workspaceNameId,
              control: WorkText(
                key: ValueKey<String>(open.id),
                id: workspaceNameId,
                value: _typed ?? open.name,
                onChanged: (String next) => setState(() => _typed = next),
                onSubmitted: (String _) => _keep(editor, open),
                onFocus: (bool on) {
                  if (!on) _keep(editor, open);
                },
                onKey: (KeyPress press) {
                  if (press.key != BoxKey.escape || _typed == null) return false;
                  setState(() => _typed = null);
                  return true;
                },
              ),
            ),
            WorkProperty(
              label: 'Server',
              control: FactLine(const Fact('Not sent anywhere'), act: Button.outline(label: 'Send to a server', size: ButtonSize.sm, onPressed: editor.actions.showServer)),
            ),
          ]);
        },
      );
}
