import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_fields.dart';
import '../../logic/npc/route_model.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/page/setting_index.dart' show pathWithin;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/fault_count.dart';
import '../../parts/form/ordered_rows.dart' show PageTurner, rowsPerPage;
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../state/editor_store.dart';
import 'point_form.dart';
import 'route_work.dart';

/// The points of a route in walking order, and its guides after them.
class RouteRows extends StatelessWidget {
  const RouteRows(this.file, {this.opens = false, super.key});

  final FileContext file;

  /// The picked point opens under its row. Otherwise the dock shows it.
  final bool opens;

  static const BoxStyle _heading = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        _RouteRowList(file, 'points', opens: opens),
        if (asList(file.at(r'$.guides')).isNotEmpty) ...<Widget>[const StyledBox(styles: <BoxStyle>[_heading], children: <Widget>[WorkHeading('Guides')]), _RouteRowList(file, 'guides', opens: opens)],
      ]);
}

class _RouteRowList extends StatelessWidget {
  const _RouteRowList(this.file, this.part, {required this.opens});

  final FileContext file;

  /// `points` or `guides`.
  final String part;
  final bool opens;

  String get _path => '\$.$part';
  String get _full => file.full(_path);

  int? _wanted(String? wanted) {
    if (wanted == null || !pathWithin(wanted, _full)) return null;
    final List<JsonStep> steps = parseJsonPath(wanted)!;
    final int own = parseJsonPath(_full)!.length;
    return steps.length > own && steps[own] is int ? steps[own] as int : null;
  }

  @override
  Widget build(BuildContext context) {
    final RouteWork work = RouteWork.of(file);
    final JsonMap route = asMap(file.at(r'$'));
    final List<String> ids = file.state.lists.of(_full, asList(route[part]));
    return Watch<(int, RouteSpot?, int, String)>(
      read: (Editor editor) {
        final int? wanted = _wanted(file.wanted);
        if (wanted != null && wanted < ids.length) {
          file.state.pages[_full] = wanted ~/ rowsPerPage;
          // A place inside of the point needs its settings on the page.
          if (file.wanted != indexPath(_full, wanted) && work.asked(editor.reveal.asked, (part, wanted)) && !opens && !file.phone) editor.window.afterBuild(() => editor.actions.showDock('point'));
        }
        return (math.min(file.state.pages[_full] ?? 0, math.max(0, (ids.length - 1) ~/ rowsPerPage)), work.picked(route), work.terrain?.revision ?? 0, _recordings(editor, route));
      },
      also: (file.key, file.part(r'$'), file.problemsAt(_path).map((Diagnostic each) => '${each.path} ${each.message}').join('\n'), file.phone, file.advanced),
      builder: (BuildContext context, Editor editor, (int, RouteSpot?, int, String) now) => _rows(editor, work, ids, now.$1, now.$2),
    );
  }

  /// The names of the recordings that the steps play a part of.
  String _recordings(Editor editor, JsonMap route) => <String>[
        for (final Object? point in asList(route[part]))
          if (asMap(point)['recording'] case final String id) _nameOf(editor, id),
      ].join('\n');

  static String _nameOf(Editor editor, String recording) => editor.store.libraryEntry(DocumentKind.recording, recording)?.name ?? recording;

  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));

  Widget _rows(Editor editor, RouteWork work, List<String> ids, int page, RouteSpot? picked) {
    final RouteSpec spec = RouteSpec(asMap(file.at(r'$')));
    final Map<(String, int), List<String>> warnings = work.terrain?.warnings(spec) ?? const <(String, int), List<String>>{};
    final int start = page * rowsPerPage, end = math.min(ids.length, start + rowsPerPage);
    final RouteEdits edits = RouteEdits(file);
    if (ids.isEmpty) return const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('No points yet')]);
    return StyledBox(children: <Widget>[
      WorkOrder(
        label: part == 'guides' ? 'Guides' : 'Points',
        onMove: part == 'guides' ? null : (int from, int to) => edits.move(start + from, start + to),
        onKey: (KeyPress press, String id) {
          final int at = ids.indexOf(id);
          if (at < 0 || press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
          edits.remove((part, at));
          return true;
        },
        items: <WorkOrderItem>[for (int at = start; at < end; at++) _row(editor, edits, spec, ids[at], at, picked, warnings[(part, at)] ?? const <String>[])],
      ),
      if (ids.length > rowsPerPage) PageTurner(start: start, end: end, count: ids.length, what: part, onTurn: (int by) => editor.view.change(() => file.state.pages[_full] = page + by)),
    ]);
  }

  WorkOrderItem _row(Editor editor, RouteEdits edits, RouteSpec spec, String id, int at, RouteSpot? picked, List<String> warnings) {
    final RouteSpot spot = (part, at);
    final RouteEntry entry = part == 'guides' ? spec.guides[at] : spec.points[at];
    final JsonMap json = asMap(asList(file.at(_path)).elementAtOrNull(at));
    final String name = spotName(spec, spot), place = indexPath(_full, at), where = _where(editor, entry);
    final int problems = file.problemsAt(indexPath(_path, at)).length;
    final bool open = opens && picked == spot;
    return WorkOrderItem(
      WorkRow(
        id: id,
        name: '$name, $where',
        content: _RowFacts(number: part == 'guides' ? spec.points.length + at + 1 : at + 1, where: where, facts: _facts(entry, json)),
        active: picked == spot,
        expanded: opens ? open : null,
        lit: editor.reveal.lit(file.kind, file.id, place),
        onTap: () {
          edits.work.pick(open ? null : spot);
          if (!opens) editor.actions.showDock('point');
        },
        marks: <Widget>[
          if (warnings.isNotEmpty) WorkMark(warnings.join('. '), tone: WorkTone.warning, icon: ArcaneIcon.triangleAlert),
          if (problems > 0) FaultCount(problems),
        ],
        tools: <Widget>[IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove ${name.toLowerCase()}', size: ButtonSize.iconSm, onPressed: () => edits.remove(spot))],
        keepsTools: true,
        menu: <ArcaneMenuItem>[
          if (part == 'points') ...const <ArcaneMenuItem>[WorkMoveItem.up(), WorkMoveItem.down()],
          MenuItemAction(label: 'Remove', shortcut: 'Del', destructive: true, onSelect: () => edits.remove(spot)),
        ],
      ),
      builder: opens ? () => PointForm(file, spot, depth: 1, warnings: warnings) : null,
    );
  }

  static String _where(Editor editor, RouteEntry entry) => switch (entry) {
        RouteNode() => '${_short(entry.x)}, ${_short(entry.y)}, ${_short(entry.z)}',
        RouteStep() => '${entry.recording.isEmpty ? 'No recording' : _nameOf(editor, entry.recording)}, ${secondsText(entry.fromTick)} to ${entry.toTick == null ? 'end' : secondsText(entry.toTick!)}',
        RouteOther() => 'Missing X, Y or Z',
      };

  static String _short(double value) => '${jsonNumber((value * 100).roundToDouble() / 100)}';

  List<String> _facts(RouteEntry entry, JsonMap json) => <String>[
        if (entry.waitTicks case final RouteWait wait) 'waits ${waitText(wait)}',
        if (json['style'] case final String style) (movementStyleLabels[style] ?? style).toLowerCase(),
        if (json['teleport'] is JsonMap) 'teleports',
        if (_nexts(json) case final List<int> next when next.isNotEmpty) 'then ${next.join(' or ')}',
      ];
}

List<int> _nexts(JsonMap json) => <int>[
      for (final Object? junction in asList(json['next']))
        if (asInt(asMap(junction)['to']) case final int to) to + 1,
    ];

/// "3   12, 64, -8   waits 2 s".
class _RowFacts extends StatelessWidget {
  const _RowFacts({required this.number, required this.where, required this.facts});

  final int number;
  final String where;
  final List<String> facts;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.baseline, columnGap: Length.px(10), grow: 1, minWidth: Length.zero, tabularFigures: true);
  static const BoxStyle _number = BoxStyle(minWidth: Length.px(18), shrink: 0, textAlign: TextAlign.right);
  static const BoxStyle _where = BoxStyle(shrink: 1, minWidth: Length.zero, overflowX: BoxOverflow.hidden, whiteSpace: WhiteSpace.nowrap, ellipsis: true);
  static const BoxStyle _more = BoxStyle(shrink: 4, minWidth: Length.zero, overflowX: BoxOverflow.hidden, whiteSpace: WhiteSpace.nowrap, ellipsis: true, fontSize: Length.px(12));

  @override
  Widget build(BuildContext context) {
    final BoxStyle muted = BoxStyle(color: WorkColors.of(context).muted);
    return StyledBox(styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      StyledBox.text('$number', styles: <BoxStyle>[_number, muted]),
      StyledBox.text(where, styles: const <BoxStyle>[_where]),
      if (facts.isNotEmpty) StyledBox.text(facts.join(', '), styles: <BoxStyle>[_more, muted]),
    ]);
  }
}
