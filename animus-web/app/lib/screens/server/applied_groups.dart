import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/page/save_line.dart' show clock;
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart';
import '../../parts/fold_group.dart';
import '../../parts/row_fact.dart';
import '../../state/live_session.dart';
import '../overview/server_rows.dart' show dayOf;

/// Under which the open groups of the Server tab are kept.
const String _state = 'server';

/// What was applied last, each with its way back, and what the session said.
class AppliedGroups extends StatelessWidget {
  const AppliedGroups({required this.session, required this.ready, required this.leads, required this.activity, super.key});

  final LiveSession session;

  /// Online, held by this tab, and nothing runs.
  final bool ready;

  /// Nothing waits above it, so what was applied stands open.
  final bool leads;

  /// Shows what the session said as well.
  final bool activity;

  static const int _applies = 10, _lines = 30;
  static const BoxStyle _rows = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));
  static const BoxStyle _log = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(14), vertical: Length.px(6)), margin: Insets.all(Length.zero));
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, columnGap: Length.px(8), leading: 1.35);
  static const BoxStyle _time = BoxStyle(shrink: 0, tabularFigures: true, fontSize: Length.px(12));
  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.anywhere);

  @override
  Widget build(BuildContext context) => Watch<(bool?, bool, int, Object?)>(
        read: (Editor editor) {
          final Map<String, bool> open = editor.view.fileState(_state).open;
          return (open['applied'], open['activity'] ?? false, session.log.length, session.binding?.history);
        },
        also: (session, ready, leads, activity),
        builder: (BuildContext context, Editor editor, (bool?, bool, int, Object?) now) {
          final List<AppliedChange> history = (session.binding?.history ?? const <AppliedChange>[]).reversed.take(_applies).toList();
          return StyledBox(children: <Widget>[
            if (history.isNotEmpty)
              FoldGroup(
                label: 'Applied',
                open: now.$1 ?? leads,
                onToggle: (bool open) => _open(editor, 'applied', open),
                marks: <Widget>[WorkCount(history.length, label: countOf(history.length, 'apply', plural: 'applies'))],
                builder: () => StyledBox(styles: const <BoxStyle>[
                  _rows
                ], children: <Widget>[
                  WorkList(label: 'Applied', children: <Widget>[for (final AppliedChange each in history) _applied(editor, each)]),
                ]),
              ),
            if (activity && session.log.isNotEmpty)
              FoldGroup(
                label: 'Activity',
                open: now.$2,
                onToggle: (bool open) => _open(editor, 'activity', open),
                builder: () => _activity(context),
              ),
          ]);
        },
      );

  static void _open(Editor editor, String group, bool open) => editor.view.change(() => editor.view.fileState(_state).open[group] = open);

  Widget _applied(Editor editor, AppliedChange change) {
    final List<String> names = <String>[
      for (final String key in change.documents)
        if (parseDocumentKey(key) case (final DocumentKind kind, final String id)) editor.actions.nameOf(kind, id) else key,
    ];
    final String line = names.isEmpty ? 'Nothing' : namesLine(names);
    final bool undoes = change.undoOf != null;
    return WorkRow(
      id: 'applied:${change.changeId}',
      name: undoes ? 'Undid $line' : line,
      marks: <Widget>[RowFact('${change.undone ? 'Undone, ' : ''}${_when(change.appliedAt)}')],
      menu: <ArcaneMenuItem>[
        if (!undoes && !change.undone && ready)
          MenuItemAction(label: 'Undo on the server', icon: ArcaneIcon.undo2(size: IconSize.sm), destructive: true, onSelect: () => unawaited(editor.actions.undoOnServer(change))),
        MenuItemAction(label: 'Copy change id', icon: ArcaneIcon.copy(size: IconSize.sm), onSelect: () => unawaited(editor.actions.copyText(change.changeId, 'Copied the change id'))),
      ],
    );
  }

  static String _when(DateTime at) {
    final DateTime here = at.toLocal(), now = DateTime.now();
    final bool today = here.year == now.year && here.month == now.month && here.day == now.day;
    return today ? clock(at) : '${dayOf(at, now: now)}, ${clock(at)}';
  }

  Widget _activity(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(tag: BoxTag.ul, styles: const <BoxStyle>[
      _log
    ], children: <Widget>[
      for (final LiveNotice each in session.log.reversed.take(_lines))
        StyledBox(tag: BoxTag.li, styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          StyledBox.text(clock(each.at, seconds: true), tag: BoxTag.span, styles: <BoxStyle>[_time, BoxStyle(color: c.muted)]),
          StyledBox.text(each.message, tag: BoxTag.span, styles: <BoxStyle>[
            _words,
            if (each.level == NoticeLevel.error) BoxStyle(color: c.inkOf(WorkTone.problem)),
          ]),
        ]),
    ]);
  }
}
