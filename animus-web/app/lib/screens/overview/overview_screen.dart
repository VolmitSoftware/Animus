import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/editor_mode.dart';
import '../../logic/page/hidden_kinds.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../services/server/connection_status.dart';
import '../../services/server/scope_words.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/live_session.dart';
import '../../state/server_hub.dart';
import '../../state/workspace_repository.dart';
import '../../state/workspace_route.dart';
import '../pair/pair_link.dart';
import 'overview_files.dart';
import 'page_bar.dart';
import 'server_rows.dart';
import 'workspace_rows.dart';

/// The open workspace as a whole: its files with problems, its name or its
/// server, and what of it was not read.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) => switch (now.absence) {
          Absence.unpaired => _Unpaired(now.workspaceId!),
          Absence.gone => _Gone(now.workspaceId!),
          Absence.opening => const WorkLoading('Opening the workspace'),
          null => StyledBox(styles: const <BoxStyle>[
              _fill
            ], children: <Widget>[
              const PageBar('Overview'),
              WorkScroll(
                id: 'overview',
                maxWidth: 760,
                child: StyledBox(styles: const <BoxStyle>[
                  _fill
                ], children: <Widget>[
                  if (now.own) const WorkspaceRows(),
                  const ProblemFiles(),
                  if (!now.own) const ServerRows(),
                  if (now.state != _Files.shown) _state(editor, now) else const FileLists(),
                ]),
              ),
            ]),
        },
      );

  static Widget _state(Editor editor, _Facts now) => switch (now.state) {
        _Files.loading => WorkLoading('Reading the files of ${now.name}'),
        _Files.failed => WorkEmpty.failed(title: 'The files of ${now.name} could not be listed', reason: now.reason, actions: <Widget>[
            Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => editor.session?.loadCatalog()),
          ]),
        _Files.unpaired => WorkEmpty(title: 'The files of ${now.name} need a new pairing', icon: ArcaneIcon.unplug),
        _Files.away => WorkEmpty(title: now.away!, icon: ArcaneIcon.unplug),
        _Files.none => WorkEmpty(title: 'No files yet', icon: ArcaneIcon.filePlus, actions: <Widget>[
            Button.primary(label: 'New NPC', size: ButtonSize.sm, onPressed: () => editor.actions.newFile(const NewFile(kind: DocumentKind.npc))),
            Button.outline(label: 'Import', size: ButtonSize.sm, onPressed: () => editor.go(CitizensRoute(workspaceId: now.workspaceId))),
          ]),
        _Files.advanced => WorkEmpty(title: '${countOf(now.hidden, 'file')} in Advanced', icon: ArcaneIcon.files, actions: <Widget>[
            Button.primary(label: 'Switch to Advanced', size: ButtonSize.sm, onPressed: () => _toAdvanced(editor)),
          ]),
        _Files.shown => const StyledBox(),
      };

  static void _toAdvanced(Editor editor) {
    final String? workspaceId = editor.store.workspace?.id;
    final EditorRoute? landing = workspaceId == null ? null : hiddenLanding(workspaceId, editor.store.libraryCounts());
    editor.view.setMode(EditorMode.advanced);
    if (landing != null) editor.go(landing);
  }

  static _Facts _read(Editor editor) {
    final Absence? absence = editor.absence;
    final String? id = editor.route.workspaceIdOrNull;
    final WorkspaceSnapshot? open = editor.store.workspace;
    final LiveSession? session = editor.session;
    if (absence != null || open == null) return (absence: absence, workspaceId: id, name: '', own: true, state: _Files.shown, reason: null, away: null, hidden: 0);
    final Map<DocumentKind, int> counts = editor.store.libraryCounts();
    final bool any = counts.values.any((int count) => count > 0);
    final int hidden = editor.advanced ? 0 : hiddenOnly(counts);
    final ConnectionStatus? status = session == null ? null : editor.hub.link(session.serverId);
    final _Files state = any
        ? (hidden > 0 ? _Files.advanced : _Files.shown)
        : session == null || session.catalogLoaded
            ? _Files.none
            : session.catalogProblem != null
                ? _Files.failed
                : status!.online || status.phase == ConnectionPhase.connecting && status.attempt == 0
                    ? _Files.loading
                    : status.phase == ConnectionPhase.needsPairing
                        ? _Files.unpaired
                        : _Files.away;
    return (
      absence: null,
      workspaceId: open.id,
      name: open.name,
      own: !ServerHub.isServerWorkspace(open.id),
      state: state,
      reason: state == _Files.failed ? session?.catalogProblem?.text : null,
      away: state == _Files.away ? awayLine(open.name, status!) : null,
      hidden: hidden,
    );
  }
}

/// What stands in the place of the files.
enum _Files { shown, none, advanced, loading, failed, away, unpaired }

typedef _Facts = ({Absence? absence, String? workspaceId, String name, bool own, _Files state, String? reason, String? away, int hidden});

/// The workspace of a server that this browser has no pairing for.
class _Unpaired extends StatelessWidget {
  const _Unpaired(this.workspaceId);

  final String workspaceId;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.inset), grow: 1);
  static const BoxStyle _title = BoxStyle(fontSize: Length.px(16), weight: 600, margin: Insets.all(Length.zero), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset)));
  static const BoxStyle _back = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return WorkScroll(
      maxWidth: 560,
      padding: WorkSize.inset,
      child: StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        StyledBox.text('Server not paired', tag: BoxTag.h1, styles: const <BoxStyle>[_title]),
        PairLinkForm(command: pairCommand(), onCode: (String code) => editor.go(PairRoute(code, workspaceId.substring(ServerHub.workspaceIdOf('').length)))),
        StyledBox(styles: const <BoxStyle>[
          _back
        ], children: <Widget>[
          Button.ghost(label: 'All workspaces', icon: ArcaneIcon.house(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => editor.go(const HomeRoute())),
        ]),
      ]),
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone(this.workspaceId);

  final String workspaceId;

  @override
  Widget build(BuildContext context) => WorkEmpty(
        title: 'There is no workspace "$workspaceId" in this browser',
        icon: ArcaneIcon.folderX,
        actions: <Widget>[Button.outline(label: 'All workspaces', size: ButtonSize.sm, onPressed: () => EditorScope.of(context).go(const HomeRoute()))],
      );
}
