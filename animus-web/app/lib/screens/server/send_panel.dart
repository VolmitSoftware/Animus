import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../frame/library/list_filter.dart';
import '../../frame/same.dart';
import '../../logic/diagnostic_text.dart' show problemSentence;
import '../../logic/offline/sync_plan.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/file_facts.dart' show kindTitle;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/file_icon.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/fault_count.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/no_matches.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import '../../parts/row_fact.dart';
import '../../services/server/connection_status.dart';
import '../../services/server/server_profiles.dart';
import '../../state/workspace_route.dart';
import '../overview/overview_files.dart' show openAtProblem;
import '../pair/pair_return.dart';
import 'fact_row.dart';
import 'paired_panel.dart' show openCompare;
import 'sync_desk.dart';

/// The Server tab of a workspace of this browser: which server, what differs,
/// and the button that sends it there or gets it from there.
class SendPanel extends StatefulWidget {
  const SendPanel({super.key});

  @override
  State<SendPanel> createState() => _SendPanelState();
}

class _SendPanelState extends State<SendPanel> {
  Editor? _editor;

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    _editor = EditorScope.of(context)..addListener(_follow);
    _editor!.window.afterBuild(_follow);
  }

  @override
  void dispose() => _editor?.removeListener(_follow);

  void _follow() {
    if (mounted && _editor!.store.workspace != null) SyncDesk.of(_editor!).follow();
  }

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _block = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(8), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)), shrink: 0);
  static const BoxStyle _across = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), minWidth: Length.zero);
  static const BoxStyle _grow = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _end = BoxStyle(display: BoxDisplay.flex, wrap: true, justify: BoxAlign.end, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(WorkSize.gap));

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) {
          final SyncDesk desk = SyncDesk.of(editor);
          final ServerProfile? server = desk.server;
          if (server == null) {
            return WorkEmpty(title: 'No server paired', icon: ArcaneIcon.server, actions: <Widget>[
              Button.primary(label: 'Pair a server', size: ButtonSize.sm, onPressed: () => pairFor(editor, SyncRoute(desk.workspaceId))),
            ]);
          }
          final bool shows = desk.plan != null;
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            StyledBox(styles: const <BoxStyle>[
              _block
            ], children: <Widget>[
              _server(editor, desk, server, now.shown!),
              WorkChoice<DeskSide>(
                label: 'Direction',
                value: desk.side,
                disabled: desk.busy != null,
                options: const <WorkOption<DeskSide>>[WorkOption<DeskSide>(DeskSide.send, 'Send'), WorkOption<DeskSide>(DeskSide.get, 'Get')],
                onChanged: desk.turn,
              ),
              if (desk.unanswered && desk.busy == null)
                StyledBox(styles: const <BoxStyle>[
                  _across
                ], children: <Widget>[
                  const StyledBox(styles: <BoxStyle>[_grow], children: <Widget>[FaultLine('No answer to the last send.')]),
                  Button.outline(label: 'Check again', size: ButtonSize.sm, disabled: !now.link!.online, onPressed: () => unawaited(desk.checkPending())),
                ]),
              if (desk.result case final String result) FaultLine(result, tone: WorkTone.success),
              if (desk.failure case final String failure when shows) FaultLine(failure),
              if (shows && !now.shown!.online) FaultLine(awayLine(server.name, now.shown!), tone: WorkTone.warning),
            ]),
            if (shows) DeskList(desk) else _waits(editor, desk, server, now.shown!),
            if (shows) _bottom(editor, desk, now),
          ]);
        },
      );

  Widget _server(Editor editor, SyncDesk desk, ServerProfile server, ConnectionStatus link) {
    final List<ServerProfile> servers = editor.hub.servers;
    final (String words, WorkTone tone) = serverState(link);
    return StyledBox(styles: const <BoxStyle>[
      _across
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _grow
      ], children: <Widget>[
        if (servers.length == 1)
          StyledBox.text(server.name, tag: BoxTag.span, title: server.name, styles: const <BoxStyle>[BoxStyle(display: BoxDisplay.block, weight: 600, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true)])
        else
          ChoiceField<String>(
            id: 'desk-server',
            label: 'Server',
            value: server.id,
            beside: false,
            disabled: desk.busy != null,
            options: <Pick<String>>[for (final ServerProfile each in servers) Pick<String>(each.id, each.name)],
            onChanged: desk.choose,
          ),
      ]),
      StateWord(words, tone),
    ]);
  }

  /// What stands in the place of the list until there is something to compare.
  Widget _waits(Editor editor, SyncDesk desk, ServerProfile server, ConnectionStatus link) {
    if (link.phase == ConnectionPhase.needsPairing) {
      return WorkEmpty(title: 'The pairing with ${server.name} ended', icon: ArcaneIcon.unlink, actions: <Widget>[
        Button.primary(label: 'Pair again', size: ButtonSize.sm, onPressed: () => pairFor(editor, SyncRoute(desk.workspaceId), serverId: server.id)),
      ]);
    }
    if (desk.failure case final String failure when desk.busy == null) {
      return WorkEmpty.failed(title: 'The files were not compared', reason: failure, actions: <Widget>[
        Button.outline(label: 'Compare again', size: ButtonSize.sm, onPressed: () => unawaited(desk.compare())),
      ]);
    }
    if (link.online) return WorkLoading('Comparing with ${server.name}');
    if (link.phase == ConnectionPhase.connecting && link.attempt == 0) return WorkLoading('Connecting to ${server.name}');
    return WorkEmpty(title: awayLine(server.name, link), reason: stateReason(link), icon: ArcaneIcon.unplug, actions: <Widget>[_retry(editor, server, link)]);
  }

  static Widget _retry(Editor editor, ServerProfile server, ConnectionStatus link) => link.phase == ConnectionPhase.offline
      ? Button.outline(label: 'Connect', size: ButtonSize.sm, onPressed: () => unawaited(editor.hub.connect(server.id)))
      : Button.outline(label: 'Try now', size: ButtonSize.sm, onPressed: editor.hub.connection(server.id).retryNow);

  Widget _bottom(Editor editor, SyncDesk desk, _Facts now) {
    final bool sends = desk.side == DeskSide.send, idle = desk.busy == null && now.link!.online;
    final int count = desk.ticked.length;
    return StyledBox(children: <Widget>[
      if (desk.plan!.where(SyncState.conflict).isNotEmpty || sends && editor.advanced)
        WorkProperties(children: <Widget>[
          if (desk.plan!.where(SyncState.conflict).isNotEmpty)
            WorkProperty(
              label: 'When different',
              tip: sends ? 'For files that both sides have and that differ.' : 'For files that both sides have and that differ. Undo takes it back.',
              tipHref: Docs.sending.url,
              control: WorkChoice<bool>(
                label: 'When different',
                value: desk.overwrites,
                disabled: desk.busy != null,
                options: <WorkOption<bool>>[WorkOption<bool>(false, sends ? 'Keep server' : 'Keep mine'), WorkOption<bool>(true, sends ? 'Use mine' : 'Take server')],
                onChanged: (bool next) => desk.overwrites = next,
              ),
            ),
          if (sends && editor.advanced)
            WorkProperty(label: 'Change note', controlId: 'send-note', control: WorkText(id: 'send-note', value: desk.note, disabled: desk.busy != null, onChanged: desk.write)),
        ]),
      StyledBox(styles: const <BoxStyle>[
        _block,
        _end
      ], children: <Widget>[
        Button.ghost(label: 'Compare again', loadingLabel: 'Comparing', loading: desk.busy == 'Comparing', size: ButtonSize.sm, disabled: !idle, onPressed: () => unawaited(desk.compare())),
        if (sends && editor.advanced) Button.outline(label: 'Check', size: ButtonSize.sm, disabled: !idle || count == 0, onPressed: () => unawaited(desk.check())),
        Button.primary(
          id: 'desk-go',
          label: '${sends ? 'Send' : 'Get'}${count == 0 ? '' : ' $count'}',
          loadingLabel: desk.busy ?? '',
          loading: const <String>{'Checking', 'Sending', 'Getting'}.contains(desk.busy),
          size: ButtonSize.sm,
          disabled: !idle || count == 0 || desk.unanswered,
          onPressed: () => unawaited(sends ? desk.send() : desk.get()),
        ),
      ]),
    ]);
  }

  static _Facts _read(Editor editor) {
    if (editor.store.workspace == null) return (desk: 0, link: null, shown: null, servers: const Same(<Object?>[]), advanced: false);
    final SyncDesk desk = SyncDesk.of(editor);
    final ServerProfile? server = desk.server;
    return (
      desk: desk.revision,
      link: desk.link,
      shown: server == null ? null : editor.hub.link(server.id),
      servers: Same(<Object?>[for (final ServerProfile each in editor.hub.servers) ...<Object?>[each.id, each.name]]),
      advanced: editor.advanced,
    );
  }
}

typedef _Facts = ({int desk, ConnectionStatus? link, ConnectionStatus? shown, Same servers, bool advanced});

/// The files that differ, with ticks in Advanced.
class DeskList extends StatelessWidget {
  const DeskList(this.desk, {super.key});

  final SyncDesk desk;

  static const int _many = 200;
  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.px(160), minWidth: Length.zero);
  static const BoxStyle _top = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset)), shrink: 0);
  static const BoxStyle _search = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _line = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(4)), fontSize: Length.px(12), shrink: 0);
  static const BoxStyle _rows = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => Watch<(Object, int, bool, String?, Same)>(
        read: (Editor editor) => (editor.view.listState('desk').stamp, desk.revision, editor.advanced, editor.comparing, Same(<Object?>[for (final MapEntry<String, List<Diagnostic>> each in desk.problems.entries) ...<Object?>[each.key, each.value]])),
        also: desk,
        builder: (BuildContext context, Editor editor, (Object, int, bool, String?, Same) now) {
          final ListState state = editor.view.listState('desk');
          final Map<String, List<Diagnostic>> problems = <String, List<Diagnostic>>{
            for (final MapEntry<String, List<Diagnostic>> each in desk.problems.entries)
              if (each.value.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).toList() case final List<Diagnostic> errors when errors.isNotEmpty) each.key: errors,
          };
          final List<DeskRow> all = desk.rows, shown = _shown(state, all, problems, advanced: now.$3);
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            StyledBox.text(desk.line!, semantics: const BoxSemantics(role: BoxRole.status), styles: <BoxStyle>[_line, BoxStyle(color: WorkColors.of(context).muted)]),
            StyledBox(styles: const <BoxStyle>[
              _top
            ], children: <Widget>[
              StyledBox(styles: const <BoxStyle>[_search], children: <Widget>[WorkSearch(label: 'Search files', value: state.query, onChanged: (String next) => editor.view.change(() => state.query = next))]),
              ListFilterButton(
                state: state,
                onChanged: editor.changed,
                shows: <FilterOption>[
                  if (now.$3) (id: 'same', label: 'Same files'),
                  if (problems.isNotEmpty) (id: 'problems', label: 'Has problems'),
                ],
                choices: <FilterChoice>[(id: 'kind', label: 'Kind', options: <FilterOption>[for (final DocumentKind kind in <DocumentKind>{for (final DeskRow each in all) each.kind}) (id: kind.wireName, label: kindTitle(kind))])],
              ),
            ]),
            _list(editor, state, shown, all, problems, advanced: now.$3, compare: now.$4),
          ]);
        },
      );

  List<DeskRow> _shown(ListState state, List<DeskRow> all, Map<String, List<Diagnostic>> problems, {required bool advanced}) {
    final String query = state.query.trim().toLowerCase();
    final String? kind = state.choices['kind'];
    return <DeskRow>[
      for (final DeskRow each in all)
        if (each.state != SyncState.same || advanced && state.filters.contains('same'))
          if (kind == null || each.kind.wireName == kind)
            if (!state.filters.contains('problems') || problems.containsKey(each.key))
              if (query.isEmpty || each.name.toLowerCase().contains(query) || each.id.toLowerCase().contains(query)) each,
    ];
  }

  Widget _list(Editor editor, ListState state, List<DeskRow> shown, List<DeskRow> all, Map<String, List<Diagnostic>> problems, {required bool advanced, required String? compare}) {
    if (shown.isEmpty) {
      if (state.filtered || state.query.trim().isNotEmpty) {
        return NoMatches(() => editor.view.change(state.clear));
      }
      final String name = desk.server?.name ?? 'the server';
      return desk.side == DeskSide.send
          ? WorkEmpty(title: all.isEmpty ? 'No files yet' : 'Everything here is on $name', icon: all.isEmpty ? ArcaneIcon.filePlus : ArcaneIcon.circleCheck)
          : WorkEmpty(title: 'Everything on $name is here', icon: ArcaneIcon.circleCheck);
    }
    final Set<String>? ticked = advanced ? desk.ticked : null;
    void select(Set<String> next) {
      // A plain press opens the row and would end the selection; the ticks
      // stay for the button under the list.
      if (identical(next, const <String>{})) return;
      desk.ticked = next;
    }

    if (shown.length > _many) {
      return StyledBox(styles: const <BoxStyle>[
        _fill,
        _rows
      ], children: <Widget>[
        WorkLongList(
          label: 'Files',
          place: state.place,
          ids: <String>[for (final DeskRow each in shown) each.key],
          selected: ticked,
          onSelected: ticked == null ? null : select,
          checks: ticked == null ? null : true,
          row: (int at) => _row(editor, shown[at], compare, problems[shown[at].key]),
        ),
      ]);
    }
    return WorkScroll(
      child: StyledBox(styles: const <BoxStyle>[
        _rows
      ], children: <Widget>[
        WorkList(
          label: 'Files',
          selected: ticked,
          onSelected: ticked == null ? null : select,
          checks: ticked == null ? null : true,
          children: <Widget>[for (final DeskRow each in shown) _row(editor, each, compare, problems[each.key])],
        ),
      ]),
    );
  }

  WorkRow _row(Editor editor, DeskRow row, String? compare, List<Diagnostic>? problems) {
    final bool sends = desk.side == DeskSide.send;
    final String? broken = sends ? desk.entry(row.key)?.problem : null;
    final List<String> found = <String>[for (final Diagnostic each in problems ?? const <Diagnostic>[]) problemSentence(each, row.kind, advanced: editor.advanced)];
    final bool here = sends || row.state != SyncState.added;
    return WorkRow(
      id: row.key,
      name: row.name,
      leading: RowPicture(switch (row.kind) {
        DocumentKind.npc => Face(skin: row.look.skin, body: row.look.type, uuid: row.look.uuid),
        DocumentKind.skin => Face.skin(row.id, texture: row.look.texture),
        _ => FileIcon(row.kind),
      }),
      active: compare == row.key,
      disabled: broken != null,
      marks: <Widget>[
        RowFact(
          broken != null
              ? 'Not valid JSON'
              : found.firstOrNull ??
                  switch (row.state) {
                    SyncState.added => sends ? 'New' : 'Not here',
                    SyncState.conflict => sends ? 'Changed' : 'Also here',
                    SyncState.same => 'Same',
                  },
          tip: found.isEmpty ? null : found.join('\n'),
        ),
        if (found.isNotEmpty) FaultCount(found.length),
      ],
      onTap: found.isNotEmpty
          ? () => openAtProblem(editor, row.kind, row.id)
          : row.state == SyncState.conflict
          ? () => openCompare(editor, row.key)
          : here
              ? () => editor.actions.open(row.kind, row.id)
              : null,
      menu: <ArcaneMenuItem>[
        if (row.state == SyncState.conflict) MenuItemAction(label: 'Compare', icon: ArcaneIcon.gitCompare(size: IconSize.sm), onSelect: () => openCompare(editor, row.key)),
        if (here) MenuItemAction(label: 'Open', icon: ArcaneIcon.squareArrowOutUpRight(size: IconSize.sm), onSelect: () => editor.actions.open(row.kind, row.id)),
      ],
    );
  }
}
