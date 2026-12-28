import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_actions.dart';
import '../../frame/editor_scope.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/start_rows.dart';
import '../../logic/plural.dart';
import '../../parts/face.dart';
import '../../parts/row_fact.dart';
import '../../services/server/connection_status.dart';
import '../../services/server/scope_words.dart';
import '../../services/server/server_profiles.dart';
import '../../state/editor_store.dart';
import '../../state/workspace_repository.dart';
import '../pair/pair_link.dart';
import '../server/fact_row.dart';
import 'examples.dart';
import 'start_facts.dart';

/// What the rows of Start do.
abstract interface class StartActs {
  void pair([String code = '', String? serverId]);
  void openFolder();
  void openZip();
  void openBlank();
  void openImport();

  /// An example was pressed.
  void press(Example example);

  /// Opens the workspace of the examples, at [example] when there is one.
  void openExample([Example? example]);

  /// The pointer or the focus is on a row, which shows its character soon.
  void rest(ContinueRow row);
  void look(Example example);
  void leave();
}

/// The ways to a workspace that is not here yet.
class StartWays extends StatelessWidget {
  const StartWays({required this.acts, required this.first, required this.paired, required this.reading, required this.reads, required this.folders, super.key});

  static const String folderId = 'start-folder', zipId = 'start-zip';

  final StartActs acts;

  /// Nothing is stored yet, and pairing has a form of its own.
  final bool first;

  /// With a server paired the way on is in its row.
  final bool paired;

  /// How many files of a pick were read so far, and the row that opened it.
  final int? reading;
  final String reads;

  /// Whether this browser can pick a folder.
  final bool folders;

  static const BoxStyle _main = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final bool busy = reading != null;
    return StyledBox(children: <Widget>[
      const WorkHeading('Open'),
      if (!first)
        StyledBox(styles: const <BoxStyle>[
          _main
        ], children: <Widget>[
          Button(id: 'start-pair', variant: paired ? ButtonVariant.outline : ButtonVariant.primary, label: 'Pair a server', icon: ArcaneIcon.link(size: IconSize.sm), size: ButtonSize.sm, fullWidth: true, onPressed: acts.pair),
        ]),
      WorkList(label: 'Open', children: <Widget>[
        if (folders) _way(folderId, 'Open folder', ArcaneIcon.folderOpen, acts.openFolder),
        _way(zipId, 'Open zip', ArcaneIcon.fileArchive, acts.openZip),
        WorkRow(id: 'start-blank', name: 'Blank workspace', leading: ArcaneIcon.filePlus(size: IconSize.sm), disabled: busy, onTap: acts.openBlank),
        WorkRow(id: 'start-import', name: 'Import', leading: ArcaneIcon.fileInput(size: IconSize.sm), disabled: busy, onTap: acts.openImport),
      ]),
    ]);
  }

  Widget _way(String id, String name, IconData icon, VoidCallback open) {
    final int? count = reads == id || !folders ? reading : null;
    return WorkRow(
      id: id,
      name: count == null ? name : (count == 0 ? 'Reading files' : 'Reading ${countOf(count, 'file')}'),
      leading: icon(size: IconSize.sm),
      disabled: reading != null,
      onTap: open,
    );
  }
}

/// Four of the characters that come with the editor, and the way to all.
class StartExamples extends StatelessWidget {
  const StartExamples({required this.acts, required this.shown, super.key});

  final StartActs acts;

  /// The row whose character shows.
  final String? shown;

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        const WorkHeading('Examples'),
        WorkList(
          label: 'Examples',
          onKey: (KeyPress press, String id) {
            if (press.key != BoxKey.enter) return false;
            acts.openExample(Example.shown.where((Example each) => 'example:${each.id}' == id).firstOrNull);
            return true;
          },
          children: <Widget>[
            for (final Example each in Example.shown)
              StyledBox(
                key: ValueKey<String>(each.id),
                onFocus: (bool on) => on ? acts.look(each) : acts.leave(),
                children: <Widget>[
                  WorkRow(
                    id: 'example:${each.id}',
                    name: each.name,
                    leading: Face(skin: each.summary.skin, body: each.summary.type, uuid: each.summary.uuid),
                    active: shown == 'example:${each.id}',
                    onTap: () => acts.press(each),
                  ),
                ],
              ),
            WorkRow(id: 'examples-all', name: 'All ${Example.all.length}', leading: RowPicture(ArcaneIcon.users(size: IconSize.sm)), onTap: acts.openExample),
          ],
        ),
      ]);
}

/// The paired servers and what this browser keeps. On a first visit the form
/// that pairs a server.
class StartStored extends StatelessWidget {
  const StartStored({required this.acts, required this.rows, required this.first, required this.facts, super.key});

  final StartActs acts;
  final List<ContinueRow> rows;
  final bool first;
  final StartReader facts;

  @override
  Widget build(BuildContext context) {
    if (first) {
      return StyledBox(children: <Widget>[const WorkHeading('Pair a server'), PairLinkForm(command: pairCommand(), onCode: acts.pair)]);
    }
    final Editor editor = EditorScope.of(context);
    final EditorStore store = editor.store;
    final List<ContinueRow> servers = rows.where((ContinueRow each) => each.isServer || each.orphan).toList(), here = rows.where((ContinueRow each) => !each.isServer && !each.orphan).toList();
    final WorkspaceSnapshot? deleted = store.workspaces.any((WorkspaceSummary each) => each.id == store.deleted?.id) ? null : store.deleted;
    final String? gone = store.deletedElsewhere;
    return StyledBox(children: <Widget>[
      if (servers.isNotEmpty) ...<Widget>[
        const WorkHeading('Servers'),
        WorkList(label: 'Servers', children: <Widget>[for (final ContinueRow each in servers) _around(each, _server(editor, each))]),
      ],
      if (store.listProblem case final String problem)
        WorkEmpty.failed(title: 'Workspaces did not load', reason: problem, actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => unawaited(store.refreshWorkspaces()))])
      else if (!store.workspacesListed)
        const WorkLoading('Loading workspaces')
      else if (here.isNotEmpty || deleted != null || gone != null) ...<Widget>[
        const WorkHeading('In this browser'),
        WorkList(label: 'In this browser', children: <Widget>[
          for (final ContinueRow each in here) _around(each, _workspace(editor, each.workspace!)),
          if (deleted != null)
            WorkRow(id: 'start-restore', name: 'Restore ${deleted.name}', leading: ArcaneIcon.undo2(size: IconSize.sm), onTap: () => unawaited(store.restoreDeleted())),
          if (gone != null) WorkRow(id: 'start-gone', name: gone, leading: ArcaneIcon.trash2(size: IconSize.sm), marks: const <Widget>[RowFact('Deleted in another tab')], disabled: true),
        ]),
      ],
    ]);
  }

  Widget _around(ContinueRow row, Widget child) => StyledBox(
        key: ValueKey<String>(row.key),
        onHover: (bool on) => on ? acts.rest(row) : acts.leave(),
        onFocus: (bool on) => on ? acts.rest(row) : acts.leave(),
        children: <Widget>[child],
      );

  Widget _server(Editor editor, ContinueRow row) {
    final EditorActions actions = editor.actions;
    final ServerProfile? server = row.server;
    final WorkspaceSummary? stored = row.workspace;
    final int pending = stored == null ? 0 : facts[stored.id]?.pending ?? 0;
    final ConnectionStatus? status = server == null ? null : editor.hub.status(server.id);
    final bool ended = status == null || status.phase == ConnectionPhase.needsPairing;
    final (String, WorkTone) state = status == null ? ('Not paired', WorkTone.neutral) : serverState(status);
    return WorkRow(
      id: row.key,
      name: row.name,
      leading: ArcaneIcon.server(size: IconSize.sm),
      note: pending == 0 ? null : '${countOf(pending, 'file')} not applied',
      marks: <Widget>[StateWord(state.$1, state.$2)],
      onTap: () => server == null ? actions.openWorkspace(stored!.id) : actions.openServer(server),
      menu: <ArcaneMenuItem>[
        if (ended) MenuItemAction(label: 'Pair again', icon: ArcaneIcon.link(size: IconSize.sm), onSelect: () => acts.pair('', server?.id ?? stored?.serverId)),
        if (stored != null) MenuItemAction(label: 'Export zip', icon: ArcaneIcon.download(size: IconSize.sm), onSelect: () => unawaited(actions.exportZip(stored.id))),
        server != null
            ? MenuItemAction(label: 'Forget server', icon: ArcaneIcon.unlink(size: IconSize.sm), destructive: true, onSelect: () => actions.forgetServer(server, pending: pending))
            : MenuItemAction(label: 'Delete workspace', icon: ArcaneIcon.trash2(size: IconSize.sm), destructive: true, onSelect: () => unawaited(actions.deleteWorkspace(stored!.id, stored.name, stored.documentCount))),
      ],
    );
  }

  Widget _workspace(Editor editor, WorkspaceSummary stored) {
    final EditorActions actions = editor.actions;
    return WorkRow(
      id: 'workspace:${stored.id}',
      name: stored.name,
      leading: ArcaneIcon.folder(size: IconSize.sm),
      marks: <Widget>[RowFact(documentsLine(stored.documentCount))],
      onTap: () => actions.openWorkspace(stored.id),
      onRename: (String name) => unawaited(editor.store.renameWorkspace(stored.id, name)),
      menu: <ArcaneMenuItem>[
        const WorkRenameItem(),
        MenuItemAction(label: 'Duplicate', icon: ArcaneIcon.copy(size: IconSize.sm), onSelect: () => unawaited(actions.duplicateWorkspace(stored.id, stored.name))),
        MenuItemAction(label: 'Export zip', icon: ArcaneIcon.download(size: IconSize.sm), onSelect: () => unawaited(actions.exportZip(stored.id))),
        MenuItemAction(label: 'Delete workspace', icon: ArcaneIcon.trash2(size: IconSize.sm), destructive: true, onSelect: () => unawaited(actions.deleteWorkspace(stored.id, stored.name, stored.documentCount))),
      ],
    );
  }
}
