import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import 'option_row.dart';
import 'pick_field.dart';

int _lists = 0;

/// From this many on a list has a line to search it.
const int _searched = 8;

/// From this many on only the rows in sight are built, without headings.
const int _many = 80;

/// How many rows are built of so many, and how many of them are out of sight
/// at each side.
const int _built = 48, _spare = 12;

/// The rows that the page keys move by.
const int _page = 8;

/// What a [PickField] opens. The focus stays in one place, the line to search
/// or the list itself, and the keys move the active row, which is what a screen
/// reader reads.
class PickList<T extends Object> extends StatefulWidget {
  const PickList(this.field, this.close, {super.key});

  final PickField<T> field;
  final VoidCallback close;

  @override
  State<PickList<T>> createState() => _PickListState<T>();
}

class _PickListState<T extends Object> extends State<PickList<T>> {
  final String _id = 'pick-${_lists++}';
  String get _list => '$_id-list';
  String get _scroll => '$_id-rows';
  String _query = '';

  /// Read once: a list of files does not change while somebody picks.
  late List<Pick<T>> _all = widget.field.picks();
  late List<Pick<T>> _found = _all;
  T? _typed;
  bool _loading = false;

  /// The row that Enter takes, or -1.
  int _active = -1;

  /// Whether the active row shows. A row that is only chosen has its mark.
  bool _keyed = false;

  /// The first row that is built of [_many].
  int _from = 0;
  bool _placed = false;
  VoidCallback? _follows;

  PickField<T> get _field => widget.field;
  bool get _typedFirst => _typed != null && _field.free;
  int get _lead => _typedFirst ? 1 : 0;
  int get _count => _found.length + (_typed == null ? 0 : 1);
  bool get _long => _found.length > _many && _found.every((Pick<T> each) => each.note == null);
  bool get _searches => _field.typed != null || _field.loading || _field.failed != null || _all.length >= _searched;

  /// The pick in a row, or null for the one that was typed.
  Pick<T>? _pickAt(int row) => row < _lead || row - _lead >= _found.length ? null : _found[row - _lead];
  bool _takes(int row) => row >= 0 && row < _count && !(_pickAt(row)?.disabled ?? false);

  @override
  void didChangeDependencies() {
    if (_placed) return;
    _placed = true;
    final T? value = _field.value;
    _active = value == null ? -1 : _all.indexWhere((Pick<T> each) => each.value == value);
    if (_active < 0 && !_searches) _active = _next(-1, 1);
    final PageWindow window = PageWindow.of(context);
    if (!_searches) window.afterBuild(() => window.focus(_list, scrolls: false));
    if (_active > 0) _reveal();
  }

  @override
  void didUpdateWidget(PickList<T> oldWidget) {
    if (_field.loading != _loading || _field.failed != oldWidget.field.failed) {
      _all = _field.picks();
      _find(_query);
    }
    _loading = _field.loading;
  }

  @override
  void dispose() => _follows?.call();

  void _find(String query) {
    _query = query;
    final String text = query.trim();
    _found = findPicks(_all, query);
    _typed = text.isEmpty || _field.typed == null || _found.any((Pick<T> each) => each.name == text || each.value == text) ? null : _field.typed!(text);
    _active = text.isEmpty ? -1 : _next(-1, 1);
    _keyed = text.isNotEmpty;
    _from = 0;
  }

  void _search(String query) {
    setState(() => _find(query));
    PageWindow.of(context).scrollOf(_scroll)?.moveTo(y: 0);
  }

  void _take(int row) {
    if (!_takes(row)) return;
    final T value = _pickAt(row)?.value ?? _typed as T;
    widget.close();
    _field.onPicked(value);
  }

  // Keys

  /// The nearest row that can be taken, from [row] on in steps of one.
  int _next(int row, int step) {
    for (int at = row + step; at >= 0 && at < _count; at += step) {
      if (_takes(at)) return at;
    }
    return _takes(row) ? row : -1;
  }

  void _move(int row) {
    if (row < 0) return;
    setState(() {
      _active = row;
      _keyed = true;
    });
    _reveal();
  }

  void _reveal() {
    final int at = _active - _lead;
    if (_long && at >= 0 && at < _found.length && (at < _from || at >= _from + _built)) _from = math.max(0, math.min(at - _built ~/ 2, _found.length - _built));
    final PageWindow window = PageWindow.of(context);
    window.afterBuild(() => window.reveal('$_id-$_active', nearest: true));
  }

  bool _onKey(KeyPress press) {
    if (press.control || press.alt || press.meta) return false;
    switch (press.key) {
      case BoxKey.arrowDown:
        final int next = _next(_active, 1);
        _move(next == _active ? _next(-1, 1) : next);
      case BoxKey.arrowUp:
        final int next = _active < 0 ? -1 : _next(_active, -1);
        _move(next == _active || next < 0 ? _next(_count, -1) : next);
      case BoxKey.pageDown:
        _move(_next(math.min(_active + _page, _count) - 1, 1));
      case BoxKey.pageUp:
        _move(_next(math.max(_active - _page, -1) + 1, -1));
      case _ when _searches:
        return false;
      case BoxKey.home:
        _move(_next(-1, 1));
      case BoxKey.end:
        _move(_next(_count, -1));
      case BoxKey.enter || BoxKey.space:
        _take(_active);
      case _:
        return _jump(press.character);
    }
    return true;
  }

  /// Goes to the next name that begins with a letter.
  bool _jump(String? letter) {
    if (letter == null || letter.trim().isEmpty) return false;
    for (int by = 1; by <= _count; by++) {
      final int at = (_active + by) % _count;
      if (_takes(at) && _found[at].name.toLowerCase().startsWith(letter.toLowerCase())) {
        _move(at);
        return true;
      }
    }
    return false;
  }

  // The rows in sight

  /// The height of a row, which a finger gets more of.
  double get _height => PageWindow.of(context).hovers ? WorkSize.row : FieldStyles.touchHeight;

  void _follow() {
    if (_follows != null || !_long) return;
    final PageWindow window = PageWindow.of(context);
    window.afterBuild(() {
      if (mounted) _follows ??= window.scrollOf(_scroll)?.follow(_look);
    });
  }

  void _look() {
    if (!mounted || !_long) return;
    final PageScroll? scroll = PageWindow.of(context).scrollOf(_scroll);
    if (scroll == null) return;
    final int first = scroll.y ~/ _height, last = (scroll.y + scroll.height) ~/ _height;
    if ((first >= _from + 2 || _from == 0) && last <= _from + _built - 2) return;
    final int from = math.max(0, math.min(first - _spare, _found.length - _built));
    if (from != _from) setState(() => _from = from);
  }

  // Drawing

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minHeight: Length.zero);
  static const BoxStyle _searchLine = BoxStyle(padding: Insets.only(left: Length.px(6), right: Length.px(6), top: Length.px(6), bottom: Length.px(2)), shrink: 0);
  static const BoxStyle _listbox = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minHeight: Length.zero, padding: Insets.all(Length.px(4)), outline: BoxLine.none);
  static const BoxStyle _rows = BoxStyle(maxHeight: Length.px(320), overflowY: BoxOverflow.auto, overflowX: BoxOverflow.hidden, holdsScrollY: true, minHeight: Length.zero);
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));
  static const BoxStyle _group = BoxStyle(padding: Insets.only(left: Length.px(7), right: Length.px(7), top: Length.px(8), bottom: Length.px(3)), fontSize: Length.px(12), weight: 600);
  static const BoxStyle _detail = BoxStyle(fontSize: Length.px(12), maxWidth: Length.percent(45), shrink: 0, display: BoxDisplay.block, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

  Widget _drawRow(int row, FieldLook look, {required bool detail}) {
    final Pick<T>? pick = _pickAt(row);
    final String? words = detail ? pick?.detail ?? pick?.group : pick?.detail;
    return OptionRow(
      key: ValueKey<String>('$row'),
      id: '$_id-$row',
      name: pick?.name ?? 'Use ${_query.trim()}',
      note: pick?.note,
      leading: pick?.leading,
      marks: <Widget>[if (words != null) StyledBox.text(words, styles: <BoxStyle>[_detail, look.muted])],
      chosen: pick != null && pick.value == _field.value,
      active: row == _active && _keyed,
      disabled: pick?.disabled ?? false,
      onTap: () => _take(row),
    );
  }

  List<Widget> _short(FieldLook look, {required bool searched}) {
    final List<Widget> all = <Widget>[];
    List<Widget> rows = all;
    String? group;
    for (int row = _lead; row < _lead + _found.length; row++) {
      final String? next = searched ? null : _pickAt(row)?.group;
      if (next != group) {
        group = next;
        rows = next == null ? all : <Widget>[];
        if (next != null) {
          rows.add(StyledBox.text(next, tag: BoxTag.div, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_group, look.muted]));
          all.add(StyledBox(semantics: BoxSemantics(role: BoxRole.group, label: next), children: rows));
        }
      }
      rows.add(_drawRow(row, look, detail: searched));
    }
    return all;
  }

  /// Rows of one height, with room for those that are not built.
  List<Widget> _sight(FieldLook look) {
    final int end = math.min(_from + _built, _found.length);
    Widget room(String side, int rows) => StyledBox(key: ValueKey<String>(side), semantics: BoxSemantics.decoration, moving: BoxStyle(height: Length.px(rows * _height)));
    return <Widget>[room('above', _from), for (int at = _from; at < end; at++) _drawRow(at + _lead, look, detail: true), room('below', _found.length - end)];
  }

  @override
  Widget build(BuildContext context) {
    final PickField<T> field = _field;
    final FieldLook look = FieldLook(WorkColors.of(context));
    final String text = _query.trim();
    final List<PickAct> acts = field.acts?.call(text) ?? const <PickAct>[];
    final bool empty = _count == 0;
    final String? active = _active < 0 ? null : '$_id-$_active';
    _follow();
    return StyledBox(
      styles: const <BoxStyle>[_box],
      children: <Widget>[
        if (_searches) ...<Widget>[
          StyledBox(styles: const <BoxStyle>[
            _searchLine
          ], children: <Widget>[
            WorkSearch(
              label: 'Search',
              value: _query,
              autofocus: true,
              semantics: BoxSemantics(role: BoxRole.combobox, expanded: !empty, popup: BoxPopup.listbox, controls: empty ? null : _list, activeChild: active),
              onChanged: _search,
              onSubmitted: () => _take(_active),
              onKey: _onKey,
            ),
          ]),
          StyledBox(semantics: const BoxSemantics(role: BoxRole.status), styles: const <BoxStyle>[
            BoxStyle.spokenOnly
          ], children: <Widget>[
            if (text.isNotEmpty) TextRun(empty ? field.nothing : (_count == 1 ? '1 match' : '$_count matches')),
          ]),
        ],
        if (field.loading) const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[WorkLoading('Reading the list')]),
        if (empty && !field.loading)
          StyledBox.text(field.nothing, semantics: text.isEmpty ? const BoxSemantics() : BoxSemantics.decoration, styles: <BoxStyle>[_words, look.muted])
        else if (!empty)
          StyledBox(
            id: _list,
            semantics: BoxSemantics(role: BoxRole.listbox, label: field.label, activeChild: _searches ? null : active),
            tabIndex: _searches ? null : 0,
            onKey: _searches ? null : _onKey,
            styles: const <BoxStyle>[_listbox],
            children: <Widget>[
              // What was typed stays in sight beside however many finds.
              if (_typedFirst) _drawRow(0, look, detail: false),
              if (_found.isNotEmpty) StyledBox(id: _scroll, styles: const <BoxStyle>[_rows], children: _long ? _sight(look) : _short(look, searched: text.isNotEmpty)),
              if (_typed != null && !_typedFirst) _drawRow(_count - 1, look, detail: false),
            ],
          ),
        if (field.failed case final String failed)
          StyledBox(styles: const <BoxStyle>[
            _words,
            BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8)),
          ], children: <Widget>[
            StyledBox.text(failed, styles: <BoxStyle>[const BoxStyle(grow: 1), BoxStyle(color: look.c.warning)]),
            if (field.onRetry case final VoidCallback retry) Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: retry),
          ]),
        if (acts.isNotEmpty)
          StyledBox(styles: <BoxStyle>[
            const BoxStyle(shrink: 0, padding: Insets.all(Length.px(4))),
            BoxStyle(border: BoxLines.only(top: BoxLine(1, look.c.divider))),
          ], children: <Widget>[
            WorkList(label: 'More', children: <Widget>[
              for (final PickAct act in acts)
                WorkRow(
                  name: act.label,
                  leading: Icon.catalogue(act.icon, size: IconSize.sm, tint: look.c.muted),
                  onTap: () {
                    widget.close();
                    act.onPressed();
                  },
                ),
            ]),
          ]),
      ],
    );
  }
}
