import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../state/server_hub.dart';
import 'paired_panel.dart';
import 'send_panel.dart';

/// The Server tab of the side column: what differs from the paired server, or
/// sending a workspace of this browser to one.
class ServerPanel extends StatelessWidget {
  const ServerPanel({super.key});

  @override
  Widget build(BuildContext context) => Watch<(String?,)>(
        read: (Editor editor) => (editor.store.workspace?.id,),
        builder: (BuildContext context, Editor editor, (String?,) now) => switch (now.$1) {
          null => const StyledBox(),
          final String id when ServerHub.isServerWorkspace(id) => const PairedPanel(),
          final String id => SendPanel(key: ValueKey<String>(id)),
        },
      );
}
