import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../logic/page/connection_words.dart';
import '../logic/page/start_rows.dart';
import '../services/server/server_profiles.dart';
import '../state/live_session.dart';
import '../state/server_hub.dart';
import '../state/workspace_repository.dart';
import '../state/workspace_route.dart';
import 'editor_actions.dart';
import 'editor_scope.dart';
import 'same.dart';

/// The name of the open workspace. Its menu leads to every other one, and
/// has what can be done with this one as a whole.
class WorkspaceMenu extends StatelessWidget {
  const WorkspaceMenu({super.key});

  static const int _letters = 30, _newest = 8;

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) => ArcaneDropdownMenu(
          id: 'workspace-menu',
          menuLabel: 'Workspaces',
          width: 260,
          trigger: Button.ghost(
            label: now.name.length > _letters ? '${now.name.substring(0, _letters - 1).trimRight()}\u2026' : now.name,
            semanticLabel: '${now.name}, workspaces',
            tooltip: now.name.length > _letters ? now.name : null,
            icon: ArcaneIcon.chevronDown(size: IconSize.xs),
            iconPosition: ButtonIconPosition.trailing,
            size: ButtonSize.sm,
            truncate: true,
          ),
          onOpenChange: (bool open) {
            if (!open) return;
            editor.hub.probeServers();
            unawaited(editor.store.refreshWorkspaces());
          },
          items: _items(editor, now),
        ),
      );

  static List<ArcaneMenuItem> _items(Editor editor, _Facts now) {
    final EditorActions actions = editor.actions;
    final List<ContinueRow> rows = continueRows(editor.hub.servers, editor.store.workspaces);
    final List<ContinueRow> servers = rows.where((ContinueRow each) => each.isServer).toList();
    final List<ContinueRow> here = rows.where((ContinueRow each) => !each.isServer && !each.orphan).take(_newest).toList();
    final WorkspaceSnapshot? open = now.id == null ? null : editor.store.workspace;
    return <ArcaneMenuItem>[
      if (servers.isNotEmpty) const MenuItemLabel(label: 'Servers'),
      for (final ContinueRow each in servers)
        MenuItemCheckbox(
          label: each.name,
          checked: ServerHub.workspaceIdOf(each.server!.id) == now.id,
          shortcut: serverState(editor.hub.status(each.server!.id)).$1,
          onChanged: (bool _) => actions.openServer(each.server!),
        ),
      if (here.isNotEmpty) const MenuItemLabel(label: 'Workspaces'),
      for (final ContinueRow each in here)
        MenuItemCheckbox(label: each.name, checked: each.workspace!.id == now.id, onChanged: (bool _) => actions.openWorkspace(each.workspace!.id)),
      if (rows.isNotEmpty) const MenuItemSeparator(),
      MenuItemAction(label: 'All workspaces', icon: ArcaneIcon.house(size: IconSize.sm), onSelect: () => editor.go(const HomeRoute())),
      MenuItemAction(label: 'Pair a server', icon: ArcaneIcon.link(size: IconSize.sm), onSelect: () => editor.go(const PairRoute())),
      if (open != null) ...<ArcaneMenuItem>[const MenuItemSeparator(), ..._this(editor, open)],
    ];
  }

  static List<ArcaneMenuItem> _this(Editor editor, WorkspaceSnapshot open) {
    final EditorActions actions = editor.actions;
    final ServerProfile? server = editor.hub.serverOfWorkspace(open.id);
    final bool own = !ServerHub.isServerWorkspace(open.id);
    return <ArcaneMenuItem>[
      const MenuItemLabel(label: 'This workspace'),
      MenuItemAction(label: 'Overview', icon: ArcaneIcon.layoutDashboard(size: IconSize.sm), onSelect: actions.overview),
      if (own) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Rename', icon: ArcaneIcon.pencil(size: IconSize.sm), onSelect: actions.renameWorkspace),
        MenuItemAction(label: 'Duplicate', icon: ArcaneIcon.copy(size: IconSize.sm), onSelect: () => unawaited(actions.duplicateWorkspace(open.id, open.name))),
      ] else
        MenuItemAction(label: 'Read files again', icon: ArcaneIcon.refreshCw(size: IconSize.sm), onSelect: () => unawaited(editor.session?.loadCatalog())),
      MenuItemAction(label: 'Import', icon: ArcaneIcon.fileInput(size: IconSize.sm), onSelect: () => editor.go(CitizensRoute(workspaceId: open.id))),
      if (!own) MenuItemAction(label: 'Export zip', icon: ArcaneIcon.download(size: IconSize.sm), onSelect: () => unawaited(actions.exportZip())),
      if (editor.advanced) MenuItemAction(label: 'Export Gloss bundle', icon: ArcaneIcon.fileOutput(size: IconSize.sm), onSelect: () => unawaited(actions.exportGloss())),
      const MenuItemSeparator(),
      if (own)
        MenuItemAction(
          label: 'Delete workspace',
          icon: ArcaneIcon.trash2(size: IconSize.sm),
          destructive: true,
          onSelect: () => unawaited(actions.deleteWorkspace(open.id, open.name, open.documents.length)),
        )
      else if (server != null)
        MenuItemAction(label: 'Forget server', icon: ArcaneIcon.unlink(size: IconSize.sm), destructive: true, onSelect: () => actions.forgetServer(server)),
    ];
  }

  static _Facts _read(Editor editor) {
    // An import into a workspace belongs to it, although it has the whole page.
    final bool imports = editor.route is CitizensRoute && editor.route.workspaceIdOrNull != null && editor.route.workspaceIdOrNull == editor.store.workspace?.id;
    final WorkspaceSnapshot? open = editor.inWorkspace || imports ? editor.store.workspace : null;
    return (
      id: open?.id,
      name: open?.name ?? 'All workspaces',
      advanced: editor.advanced,
      servers: Same(<Object?>[for (final ServerProfile each in editor.hub.servers) ...<Object?>[each.id, each.name, serverState(editor.hub.status(each.id)).$1]]),
      workspaces: Same(<Object?>[for (final WorkspaceSummary each in editor.store.workspaces) ...<Object?>[each.id, each.name]]),
    );
  }
}

typedef _Facts = ({String? id, String name, bool advanced, Same servers, Same workspaces});
