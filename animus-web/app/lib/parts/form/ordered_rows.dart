import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/diagnostic_text.dart' show rowSentence;
import '../../logic/gui/gui_json.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/plural.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import 'fault_count.dart';
import 'json_field.dart' show FaultLine;
import 'setting_row.dart';
import 'value_rows.dart' show MutedLine;

/// How one item of an [OrderedRows] shows.
final class OrderedItem {
  const OrderedItem(this.name, {this.content, this.field, this.leading, this.marks = const <Widget>[], this.tools = const <Widget>[], this.menu = const <ArcaneMenuItem>[], this.tone = WorkTone.neutral, this.body, this.onTap});

  /// What the row says, and what Undo and the toast call the item.
  final String name;

  /// Drawn in place of [name].
  final Widget? content;

  /// Takes the focus in place of [name]. Such an item has no [body].
  final Widget? field;
  final Widget? leading;
  final List<Widget> marks, tools;

  /// Entries before Duplicate and Remove.
  final List<ArcaneMenuItem> menu;
  final WorkTone tone;

  /// The settings of the item, under its row while it is open. Null for an
  /// item that its row shows in full.
  final Widget Function()? body;

  /// What a press on a row without settings does.
  final VoidCallback? onTap;
}

/// How many rows a page has.
const int rowsPerPage = 30;

/// Brings the button under a list to the left edge of the names of settings.
const BoxStyle addEdge = BoxStyle(padding: Insets.only(left: Length.px(WorkSize.inset - 4)));

/// A list of the file whose order counts: rows with a grip, that open in
/// place, move by drag and with Alt and the arrow keys, and go with Delete.
///
/// Long lists come in pages, and a place that somebody asks to see turns to
/// its page and opens its row.
class OrderedRows extends StatelessWidget implements SettingPlace {
  const OrderedRows(
    this.file,
    this.path, {
    required this.label,
    required this.noun,
    required this.item,
    this.blank,
    this.addLabel,
    this.adds,
    this.min = 0,
    this.max,
    this.keeps = false,
    this.duplicates = true,
    this.copy,
    this.removed,
    this.also,
    this.nothing,
    this.inRow = false,
    super.key,
  });

  final FileContext file;
  final String path;

  /// The row around the list is the place of [path] already, and says what is
  /// wrong with the list itself.
  final bool inRow;

  /// What the items are, such as `Stages`, and one of them: `stage`.
  final String label, noun;
  final OrderedItem Function(int index, Object? value) item;

  /// Makes a new item for the button that adds one. Null without a button.
  final Object? Function()? blank;
  final String? addLabel;

  /// Stands in place of the button that adds one, such as a picker for the
  /// kind of the new item. It gets the way to add a value.
  final Widget Function(void Function(Object? value) add, {String? disabledBecause})? adds;
  final int min;
  final int? max;

  /// Leaves an empty list in the file after the last item went.
  final bool keeps;
  final bool duplicates;

  /// Changes the copy of an item, such as an id that has to be free.
  final Object? Function(Object? value)? copy;

  /// What the toast says after an item went that took work to make. Null
  /// removes without a word.
  final String? Function(Object? value)? removed;

  /// What [item] reads besides the list, compared with `==`.
  final Object? also;

  /// Shown while the list is empty.
  final String? nothing;

  @override
  Iterable<String> get places => <String>[path];

  String get _full => file.full(path);

  /// The index in this list that a place asked for lies in, or null.
  int? _indexIn(String? wanted) {
    if (wanted == null) return null;
    final List<JsonStep>? steps = parseJsonPath(wanted), own = parseJsonPath(_full);
    if (steps == null || own == null || steps.length <= own.length) return null;
    for (int at = 0; at < own.length; at++) {
      if (steps[at] != own[at]) return null;
    }
    return steps[own.length] is int ? steps[own.length] as int : null;
  }

  @override
  Widget build(BuildContext context) {
    final List<Object?> values = asList(file.at(path));
    final List<String> ids = file.state.lists.of(_full, values);
    final List<Diagnostic> problems = file.problemsAt(path);
    return Watch<(int, String)>(
      read: (Editor editor) {
        final int? wanted = _indexIn(file.wanted);
        if (wanted != null && wanted < ids.length) {
          file.state.pages[_full] = wanted ~/ rowsPerPage;
          // Only a place inside of the item needs it open.
          if (file.wanted != indexPath(_full, wanted)) file.state.open[ids[wanted]] = true;
        }
        final int last = math.max(0, (ids.length - 1) ~/ rowsPerPage);
        final int page = math.min(file.state.pages[_full] ?? 0, last);
        return (page, <String>[for (final String id in ids.skip(page * rowsPerPage).take(rowsPerPage)) if (file.state.open[id] ?? false) id].join('\n'));
      },
      also: (file.key, _full, JsonPart(values), problems.map((Diagnostic each) => '${each.path} ${each.message}').join('\n'), file.advanced, file.found, file.phone, also),
      builder: (BuildContext context, Editor editor, (int, String) now) => _rows(editor, values, ids, now.$1, problems),
    );
  }

  Widget _rows(Editor editor, List<Object?> values, List<String> ids, int page, List<Diagnostic> problems) {
    final int start = page * rowsPerPage, end = math.min(values.length, start + rowsPerPage);
    final bool full = max != null && values.length >= max!;
    final String? because = full ? 'At most ${countOf(max!, noun)}' : null;
    return StyledBox(
      id: inRow ? null : fieldIdOf(file, path),
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        if (!inRow) ...ownFaults(file, _full, problems),
        if (values.isEmpty && nothing != null) StyledBox(styles: const <BoxStyle>[_words], children: <Widget>[MutedLine(nothing!)]),
        WorkOrder(
          label: label,
          onMove: (int from, int to) => _move(start + from, start + to),
          onKey: (KeyPress press, String id) {
            if (press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
            final int at = ids.indexOf(id);
            if (at < 0 || values.length <= min) return false;
            _remove(at);
            return true;
          },
          items: <WorkOrderItem>[for (int at = start; at < end; at++) _item(editor, values, ids[at], at, problems, because)],
          add: switch (_adds(because)) {
            null => null,
            final Widget button => StyledBox(styles: <BoxStyle>[if (!inRow) addEdge], children: <Widget>[button]),
          },
        ),
        if (values.length > rowsPerPage) PageTurner(start: start, end: end, count: values.length, what: inSentence(label), onTurn: (int by) => editor.view.change(() => file.state.pages[_full] = page + by)),
      ],
    );
  }

  Widget? _adds(String? because) =>
      adds?.call(_add, disabledBecause: because) ??
      (blank == null
          ? null
          : Button(
              label: addLabel ?? 'Add $noun',
              icon: ArcaneIcon.plus(size: IconSize.sm),
              variant: ButtonVariant.outline,
              size: ButtonSize.sm,
              disabled: because != null,
              tooltip: because,
              onPressed: () => _add(blank!()),
            ));

  WorkOrderItem _item(Editor editor, List<Object?> values, String id, int at, List<Diagnostic> problems, String? full) {
    final OrderedItem shown = item(at, values[at]);
    final String place = indexPath(_full, at);
    final List<Diagnostic> own = <Diagnostic>[for (final Diagnostic each in problems) if (each.path == place || each.path.startsWith('$place.') || each.path.startsWith('$place[')) each];
    final int errors = own.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;
    final bool canRemove = values.length > min;
    final Widget Function()? body = shown.body;
    final bool open = body != null && (file.state.open[id] ?? false);
    return WorkOrderItem(
      WorkRow(
        id: id,
        name: shown.name,
        content: shown.content,
        field: shown.field,
        leading: shown.leading,
        tone: shown.tone,
        expanded: body == null ? null : open,
        onTap: body == null ? shown.onTap : () => editor.view.change(() => file.state.open[id] = !(file.state.open[id] ?? false)),
        lit: editor.reveal.lit(file.kind, file.id, place),
        marks: <Widget>[
          ...shown.marks,
          ...FaultCount.of(errors, own.length - errors),
        ],
        tools: <Widget>[
          ...shown.tools,
          if (canRemove) IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove ${shown.name}', size: ButtonSize.iconSm, onPressed: () => _remove(at)),
        ],
        keepsTools: true,
        // A single row that only goes away has the x for that.
        menu: values.length < 2 && !duplicates && shown.menu.isEmpty ? const <ArcaneMenuItem>[] : <ArcaneMenuItem>[
          ...shown.menu,
          const WorkMoveItem.up(),
          const WorkMoveItem.down(),
          // The keys and the drag stay on one page.
          if (values.length > rowsPerPage && at > 0) MenuItemAction(label: 'Move to the top', onSelect: () => _moveFar(at, 0)),
          if (values.length > rowsPerPage && at < values.length - 1) MenuItemAction(label: 'Move to the end', onSelect: () => _moveFar(at, values.length - 1)),
          if (duplicates) MenuItemAction(label: 'Duplicate', description: full, disabled: full != null, onSelect: () => _duplicate(at)),
          if (canRemove) MenuItemAction(label: 'Remove', shortcut: 'Del', destructive: true, onSelect: () => _remove(at)),
        ],
      ),
      builder: body,
    );
  }

  List<Object?> get _now => asList(file.latest.at(path));

  void _write(List<Object?> next, String step) => file.edit(path, next.isEmpty && min == 0 && !keeps ? null : next, step: step);

  void _move(int from, int to) => _write(moveItem(_now, from, to), 'move $noun');

  void _moveFar(int from, int to) {
    file.state.pages[_full] = to ~/ rowsPerPage;
    _move(from, to);
  }

  void _add(Object? value) {
    final List<Object?> now = _now;
    if (max != null && now.length >= max!) return;
    file.expect(indexPath(path, now.length));
    file.state.pages[_full] = now.length ~/ rowsPerPage;
    file.state.open[file.state.lists.next(_full)] = true;
    _write(<Object?>[...now, value], 'add $noun');
  }

  void _duplicate(int at) {
    final List<Object?> now = _now;
    if (at >= now.length) return;
    final Object? twin = deepCopy(now[at]);
    _write(<Object?>[...now.take(at + 1), copy == null ? twin : copy!(twin), ...now.skip(at + 1)], 'duplicate $noun');
  }

  void _remove(int at) {
    final List<Object?> now = _now;
    if (at >= now.length || now.length <= min) return;
    final String? said = removed?.call(now[at]);
    _write(<Object?>[...now]..removeAt(at), 'remove $noun');
    if (said != null) file.editor.toasts.undoable(said);
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0, minWidth: Length.zero);
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));
}

/// What is wrong with the list or the map at [place] itself, and not with one
/// of its items.
Iterable<Widget> ownFaults(FileContext file, String place, List<Diagnostic> problems) => <Widget>[
      for (final Diagnostic each in problems)
        if (each.path == place)
          StyledBox(styles: const <BoxStyle>[OrderedRows._words], children: <Widget>[
            FaultLine(rowSentence(each, advanced: file.advanced), tone: each.severity == DiagnosticSeverity.error ? WorkTone.problem : WorkTone.warning),
          ]),
    ];

/// Which rows of a long list show, with the ways to the others.
class PageTurner extends StatelessWidget {
  const PageTurner({required this.start, required this.end, required this.count, required this.what, required this.onTurn, super.key});

  final int start, end, count;
  final String what;
  final void Function(int by) onTurn;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        MutedLine('${start + 1} to $end of $count'),
        IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), tooltip: 'Previous $what', size: ButtonSize.iconSm, disabled: start == 0, onPressed: () => onTurn(-1)),
        IconButton(icon: ArcaneIcon.chevronRight(size: IconSize.sm), tooltip: 'Next $what', size: ButtonSize.iconSm, disabled: end >= count, onPressed: () => onTurn(1)),
      ]);
}
