import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../state/workspace_route.dart';
import 'editor_scope.dart';

/// An address that leads nowhere.
class MissingPage extends StatelessWidget {
  const MissingPage({super.key});

  @override
  Widget build(BuildContext context) => Watch<EditorRoute>(
        read: (Editor editor) => editor.route,
        builder: (BuildContext context, Editor editor, EditorRoute route) => WorkEmpty(
          title: 'This page does not exist',
          reason: route is NotFoundRoute ? route.address : null,
          icon: ArcaneIcon.fileX,
          actions: <Widget>[
            if (route.workspaceIdOrNull case final String id)
              Button.outline(label: 'Show NPCs', size: ButtonSize.sm, onPressed: () => editor.go(NpcListRoute(id)))
            else
              Button.outline(label: 'All workspaces', size: ButtonSize.sm, onPressed: () => editor.go(const HomeRoute())),
          ],
        ),
      );
}
