import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/same.dart';
import '../../logic/change_sets.dart';
import '../../logic/json_merge.dart';
import '../../logic/offline/sync_plan.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/compare_rows.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart';
import '../../services/server/connection_status.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/live_session.dart';
import '../overview/page_bar.dart';
import 'compare_table.dart';
import 'compare_words.dart';
import 'fact_row.dart';
import 'sync_desk.dart';

/// One changed file against the server, field by field.
class CompareScreen extends StatefulWidget {
  const CompareScreen({required this.fileKey, super.key});

  /// The `kind:id` of the file, from `Editor.comparing`.
  final String fileKey;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _actions = BoxStyle(display: BoxDisplay.flex, wrap: true, justify: BoxAlign.end, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(WorkSize.gap), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)), shrink: 0);
  static const BoxStyle _line = BoxStyle(padding: Insets.only(left: Length.px(16), right: Length.px(16), top: Length.px(10), bottom: Length.px(4)));

  /// The file whose server version was asked for.
  String? _asked;
  bool _failed = false;

  @override
  void didUpdateWidget(CompareScreen oldWidget) {
    if (oldWidget.fileKey != widget.fileKey) _failed = false;
  }

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: (Editor editor) => _read(editor, widget.fileKey),
        also: (widget.fileKey, _failed),
        builder: (BuildContext context, Editor editor, _Facts _) {
          final (DocumentKind, String)? file = parseDocumentKey(widget.fileKey);
          if (file == null) return const WorkEmpty(title: 'Nothing to compare');
          final LiveSession? session = editor.session;
          final _View view = session == null ? _browser(editor, file.$1) : _paired(editor, session);
          final bool phone = editor.phone;
          final List<Widget> actions = <Widget>[...view.head, ...view.foot];
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            PageBar('Compare ${editor.actions.nameOf(file.$1, file.$2)}', back: () => _close(editor), backLabel: 'Back', end: phone ? const <Widget>[] : actions),
            if (view.body case final Widget body) StyledBox(styles: const <BoxStyle>[_fill], children: <Widget>[body]) else WorkScroll(id: 'compare', child: StyledBox(children: view.rows)),
            if (phone && actions.isNotEmpty) StyledBox(styles: <BoxStyle>[_actions, BoxStyle(border: BoxLines.only(top: BoxLine(1, WorkColors.of(context).border)))], children: actions),
          ]);
        },
      );

  /// What settled a file closes its page, unless somebody went on meanwhile.
  void _close(Editor editor) {
    if (editor.comparing == widget.fileKey) editor.leaveCompare();
  }

  static Widget _button(String label, bool ready, VoidCallback act, {bool main = false}) =>
      main ? Button.primary(label: label, size: ButtonSize.sm, disabled: !ready, onPressed: act) : Button.outline(label: label, size: ButtonSize.sm, disabled: !ready, onPressed: act);

  // A paired server.

  _View _paired(Editor editor, LiveSession session) {
    final ConflictView? both = session.conflicts[widget.fileKey];
    if (both != null) return _both(editor, session, both);
    if (session.stale.contains(widget.fileKey)) return _asks(editor, session);
    final DraftChange? draft = session.drafts.where((DraftChange each) => each.key == widget.fileKey).firstOrNull;
    if (draft == null) return const _View(body: WorkEmpty(title: 'No differences', icon: ArcaneIcon.circleCheck));
    return _draft(editor, session, draft);
  }

  /// The server's version is needed before the two can stand side by side.
  _View _asks(Editor editor, LiveSession session) {
    if (!session.online) {
      return _View(
        body: WorkEmpty(title: awayLine(session.connection.profile.name, session.connection.status), icon: ArcaneIcon.unplug, actions: <Widget>[
          _button(session.connection.status.phase == ConnectionPhase.offline ? 'Connect' : 'Try now', session.connection.status.phase != ConnectionPhase.connecting, () => unawaited(session.connection.connect())),
        ]),
      );
    }
    if (_failed) {
      return _View(body: WorkEmpty.failed(title: 'The server\'s version was not read', actions: <Widget>[_button('Try again', session.busy == null, () => unawaited(_ask(session)))]));
    }
    if (_asked != widget.fileKey && session.busy == null) {
      _asked = widget.fileKey;
      editor.window.afterBuild(() => unawaited(_ask(session)));
    }
    return const _View(body: WorkLoading('Reading the server\'s version'));
  }

  Future<void> _ask(LiveSession session) async {
    final String key = widget.fileKey;
    if (_failed) setState(() => _failed = false);
    await session.merge(key);
    if (mounted && key == widget.fileKey && session.stale.contains(key) && !session.conflicts.containsKey(key)) setState(() => _failed = true);
  }

  _View _both(Editor editor, LiveSession session, ConflictView view) {
    final bool gone = view.server == null, deleted = isAbsent(view.mine);
    final bool ready = session.owned && session.busy == null;
    void settle(Future<void> Function() work) => unawaited(work().then((void _) => _close(editor)));
    void keep() => settle(() {
          for (final MergeConflict each in view.merge.conflicts) {
            view.choices[each.path] = MergeSide.mine;
          }
          return session.resolve(view.key);
        });
    void take() => settle(() => session.resolve(view.key, dropDraft: true));
    void mix() => settle(() => session.resolve(view.key));
    if (gone || deleted) {
      return _View(
        head: <Widget>[_button('Keep mine', ready, keep), _button('Take server', ready, take)],
        rows: <Widget>[
          CompareTable(label: 'The whole file', fields: <CompareField>[
            CompareField(label: 'The whole file', path: r'$', yours: deleted ? 'Deleted here' : 'Changed here', server: gone ? 'Deleted on the server' : 'Changed on the server'),
          ]),
        ],
      );
    }
    final ({List<FieldChange> server, List<FieldChange> mine}) merged = mergedFields(view.base?.source, view.mine, view.server!.source, view.merge.conflicts);
    final List<CompareField> clashes = <CompareField>[
      for (final MergeConflict each in view.merge.conflicts)
        CompareField.of(each.segments, each.mine, each.server, clashes: true, taken: view.choices[each.path] ?? MergeSide.mine),
    ];
    final List<CompareField> free = <CompareField>[
      for (final FieldChange each in merged.mine) CompareField.of(each.segments, each.after, each.before, taken: MergeSide.mine),
      for (final FieldChange each in merged.server) CompareField.of(each.segments, each.before, each.after, taken: MergeSide.server),
    ];
    return _View(
      head: <Widget>[if (clashes.isNotEmpty) _button('Keep mine', ready, keep), _button('Take server', ready, take)],
      foot: <Widget>[_button(clashes.isEmpty ? 'Keep both' : 'Use this mix', ready, mix, main: true)],
      rows: <Widget>[
        if (clashes.isNotEmpty)
          ..._part('Changed on both sides', clashes, choose: ready ? (CompareField field, MergeSide side) => session.choose(view.key, field.path, side) : null),
        if (free.isNotEmpty) ..._part('Changed on one side', free),
      ],
    );
  }

  static List<Widget> _part(String title, List<CompareField> fields, {void Function(CompareField, MergeSide)? choose}) => <Widget>[
        WorkHeading(title, actions: <Widget>[WorkCount(fields.length, label: countOf(fields.length, 'field'))]),
        CompareTable(label: title, fields: fields, code: true, disabled: choose == null, onChoose: choose),
      ];

  _View _draft(Editor editor, LiveSession session, DraftChange draft) {
    final bool deleted = draft.state == DraftState.deleted;
    final Object? base = reviewBase(draft, session.binding!);
    final Object? mine = editor.store.document(draft.kind, draft.id)?.json;
    final bool discards = editor.actions.discardable(draft.kind, draft.id)?.isNotEmpty ?? false;
    final List<Widget> head = <Widget>[
      if (!deleted) _button('Open', true, () => editor.actions.open(draft.kind, draft.id)),
      if (discards) _button('Discard changes', session.owned, () => unawaited(editor.actions.discard(draft.kind, draft.id).then((void _) => _close(editor)))),
    ];
    if (draft.problem != null || deleted) {
      return _View(head: head, rows: <Widget>[
        CompareTable(label: 'The whole file', server: 'On the server', fields: <CompareField>[
          CompareField(label: 'The whole file', path: r'$', yours: deleted ? 'Deleted here' : 'Not valid JSON', server: draft.state == DraftState.created ? 'Not there' : 'There'),
        ]),
      ]);
    }
    return _View(head: head, rows: <Widget>[
      if (draft.state != DraftState.modified) StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[Fact(changeLine(draft))]),
      if (base == null)
        const StyledBox(styles: <BoxStyle>[_line], children: <Widget>[Fact('The server\'s version is not stored here')])
      else
        ..._changes(fieldChanges(base, mine)),
    ]);
  }

  static List<Widget> _changes(List<FieldChange> changes) {
    final List<CompareField> fields = <CompareField>[
      for (final FieldChange each in changes) CompareField.of(each.segments, each.after, each.before),
    ];
    return <Widget>[
      if (fields.isEmpty) const WorkEmpty(title: 'No differences', icon: ArcaneIcon.circleCheck) else CompareTable(label: 'Changed fields', server: 'On the server', fields: fields, code: true),
    ];
  }

  // A workspace of this browser.

  _View _browser(Editor editor, DocumentKind kind) {
    final SyncDesk desk = SyncDesk.of(editor);
    final PushEntry? entry = desk.entry(widget.fileKey);
    if (entry == null && desk.busy != null) return const _View(body: WorkLoading('Comparing'));
    if (entry == null || entry.server == null || entry.state != SyncState.conflict) return const _View(body: WorkEmpty(title: 'No differences', icon: ArcaneIcon.circleCheck));
    final bool sends = desk.side == DeskSide.send;
    final Object? mine = editor.store.document(kind, entry.document.id)?.json;
    return _View(
      head: <Widget>[
        if (entry.problem == null)
          WorkChoice<bool>(
            label: 'When different',
            value: desk.ticked.contains(widget.fileKey),
            disabled: desk.busy != null,
            options: <WorkOption<bool>>[WorkOption<bool>(false, sends ? 'Keep server' : 'Keep mine'), WorkOption<bool>(true, sends ? 'Use mine' : 'Take server')],
            onChanged: (bool on) => desk.tick(widget.fileKey, on: on),
          ),
        _button('Open', true, () => editor.actions.open(kind, entry.document.id)),
      ],
      rows: _changes(fieldChanges(entry.server!.source, mine)),
    );
  }

  static _Facts _read(Editor editor, String key) {
    final LiveSession? session = editor.session;
    final ConflictView? both = session?.conflicts[key];
    return (
      both: both,
      choices: Same(<Object?>[...?both?.choices.values, both?.choices.length]),
      stale: session?.stale.contains(key) ?? false,
      drafts: session?.drafts,
      ready: session == null ? null : (session.owned, session.busy == null, session.connection.status.phase),
      desk: session == null && editor.store.workspace != null ? SyncDesk.of(editor).revision : 0,
      library: editor.store.libraryRevision,
      phone: editor.phone,
    );
  }
}

/// What stands on the page: rows, or one thing that fills it.
class _View {
  const _View({this.head = const <Widget>[], this.foot = const <Widget>[], this.rows = const <Widget>[], this.body});

  final List<Widget> head, foot, rows;
  final Widget? body;
}

typedef _Facts = ({
  ConflictView? both,
  Same choices,
  bool stale,
  List<DraftChange>? drafts,
  (bool, bool, ConnectionPhase)? ready,
  int desk,
  int library,
  bool phone,
});
