import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/page/search_items.dart';
import '../../parts/face.dart';
import '../../parts/no_matches.dart';
import '../../parts/pick/option_row.dart';
import '../../parts/row_fact.dart';
import '../../state/library.dart';
import '../editor_scope.dart';
import 'search_sources.dart';

/// The search field of the window.
const String searchFieldId = 'search-field';

/// Finds files, settings and actions by typing.
class SearchWindow extends StatelessWidget {
  const SearchWindow({super.key});

  @override
  Widget build(BuildContext context) => Watch<(bool,)>(
        read: (Editor editor) => (editor.view.searching,),
        builder: (BuildContext context, Editor editor, (bool,) now) => ArcaneDialog(
          id: 'search',
          isOpen: now.$1,
          title: 'Search',
          maxWidth: 680,
          showCloseButton: false,
          showTitleCloseButton: true,
          nearTop: true,
          onClose: () => editor.view.change(() => editor.view.searching = false),
          child: now.$1 ? _Search(editor) : const StyledBox(),
        ),
      );
}

class _Search extends StatefulWidget {
  const _Search(this.editor);

  final Editor editor;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  /// The most rows of a tab. More of them nobody reads.
  static const int _most = 60;

  late final SearchSources _sources = SearchSources(widget.editor);
  String _text = '';
  SearchPart? _part;
  int _at = 0;

  /// Everything that fits, for the counts, and the rows of the tab.
  List<SearchItem> _found = const <SearchItem>[], _rows = const <SearchItem>[];

  @override
  void initState() => _look();

  void _look() {
    final bool empty = _text.trim().isEmpty;
    _found = empty ? (_part == null ? _sources.start : _sources.all) : findItems(_sources.all, _text);
    final SearchPart? part = _part;
    _rows = part == null ? mixed(_found, _most) : _found.where((SearchItem each) => each.part == part).take(_most).toList();
    _at = _at.clamp(0, math.max(0, _rows.length - 1));
  }

  void _type(String text) => setState(() {
        _text = text;
        _at = 0;
        _look();
      });

  void _turn(SearchPart? part) => setState(() {
        _part = part;
        _at = 0;
        _look();
      });

  void _step(int by) {
    if (_rows.isEmpty) return;
    setState(() => _at = (_at + by) % _rows.length);
    widget.editor.window.afterBuild(() => widget.editor.window.reveal('search-$_at', nearest: true));
  }

  void _run(SearchItem item) {
    widget.editor.view.change(() => widget.editor.view.searching = false);
    item.run();
  }

  bool _onKey(KeyPress press) {
    switch (press.key) {
      case BoxKey.arrowDown:
        _step(1);
      case BoxKey.arrowUp:
        _step(-1);
      case BoxKey.enter:
        if (_at < _rows.length) _run(_rows[_at]);
      case BoxKey.tab:
        const List<SearchPart?> tabs = <SearchPart?>[null, ...SearchPart.values];
        _turn(tabs[(tabs.indexOf(_part) + (press.shift ? -1 : 1)) % tabs.length]);
      case _:
        return false;
    }
    return true;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6), minWidth: Length.zero);

  static const BoxStyle _tabs = BoxStyle(display: BoxDisplay.flex);

  /// Faces are wider than icons, and the names stand under each other.
  static const BoxStyle _picture = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, width: Length.px(20), shrink: 0);

  static const String _results = 'search-results';
  static const BoxStyle _list = BoxStyle(maxHeight: Length.min(<Length>[Length.px(440), Length.dvh(58)]), overflowY: BoxOverflow.auto, overflowX: BoxOverflow.hidden);

  @override
  Widget build(BuildContext context) {
    final bool typed = _text.trim().isNotEmpty;
    int count(SearchPart part) => _found.where((SearchItem each) => each.part == part).length;
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      WorkSearch(
        id: searchFieldId,
        label: 'Search files, settings and actions',
        value: _text,
        autofocus: true,
        matches: _found.length,
        semantics: BoxSemantics(role: BoxRole.combobox, popup: BoxPopup.listbox, controls: _rows.isEmpty ? null : _results, expanded: _rows.isNotEmpty, activeChild: _rows.isEmpty ? null : 'search-$_at'),
        onChanged: _type,
        onKey: _onKey,
      ),
      StyledBox(styles: <BoxStyle>[
        _tabs,
        BoxStyle(border: BoxLines.only(bottom: BoxLine(1, WorkColors.of(context).divider))),
      ], children: <Widget>[
        WorkTabs<SearchPart?>(
          id: 'search-tabs',
          label: 'Search in',
          selected: _part,
          tabs: <WorkTab<SearchPart?>>[
            const WorkTab<SearchPart?>(null, 'All'),
            for (final SearchPart part in SearchPart.values) WorkTab<SearchPart?>(part, part.label, mark: typed && count(part) > 0 ? WorkCount(count(part)) : null),
          ],
          onSelected: _turn,
        ),
      ]),
      WorkTabPanel(
        tabs: 'search-tabs',
        label: _part?.label ?? 'All',
        child: _rows.isNotEmpty
            ? StyledBox(id: _results, semantics: const BoxSemantics(role: BoxRole.listbox, label: 'Results'), styles: const <BoxStyle>[_list], children: <Widget>[for (final (int at, SearchItem each) in _rows.indexed) _row(context, at, each)])
            : typed
                ? NoMatches(() {
                    _type('');
                    widget.editor.window.focus(searchFieldId);
                  })
                : const WorkEmpty(title: 'Nothing here'),
      ),
    ]);
  }

  Widget _row(BuildContext context, int at, SearchItem item) {
    final String? content = contentMatch(item, _text);
    final String note = content != null ? 'has $content' : <String>[?item.note, if (item.owner case final String owner) 'of $owner'].join(' ');
    final Widget? picture = switch (item.about) {
      final LibraryEntry entry => FileFace(entry),
      final IconData icon => Icon.catalogue(icon, size: IconSize.sm, tint: WorkColors.of(context).muted),
      _ => null,
    };
    return OptionRow(
      id: 'search-$at',
      name: item.label,
      leading: StyledBox(styles: const <BoxStyle>[_picture], children: <Widget>[?picture]),
      marks: <Widget>[
        if (note.isNotEmpty) RowFact(note),
        if (item.keys case final String keys) WorkKeys(WorkShortcut(keys, item.label).words(context)),
      ],
      active: at == _at,
      onTap: () => _run(item),
    );
  }
}
