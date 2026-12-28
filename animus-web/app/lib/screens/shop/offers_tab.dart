import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/shop_board.dart';
import '../../logic/gui/shop_checks.dart';
import '../../logic/gui/shop_entries.dart';
import '../../logic/gui/shop_words.dart';
import '../../logic/minecraft_ids.dart';
import '../../logic/page/setting_index.dart' show pathWithin;
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../parts/form/fault_count.dart';
import '../../parts/form/ordered_rows.dart' show PageTurner, rowsPerPage;
import '../../parts/form/setting_row.dart' show problemWords;
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/gui/gui_rows.dart';
import '../../parts/items/item_icon.dart';
import '../../parts/row_fact.dart';
import 'offer_form.dart';
import 'shop_work.dart';

/// The offers of a shop: a row for each, whose settings open under it.
class OffersTab extends StatelessWidget {
  const OffersTab(this.file, {super.key});

  final FileContext file;

  JsonMap get _shop => asMap(file.document.json);
  ShopWork get _work => ShopWork.of(file);

  @override
  Widget build(BuildContext context) => Watch<(Object, String, int?)>(
        read: (Editor editor) {
          final List<OfferGroup> groups = offerGroups(file);
          _follow(editor, groups);
          final OfferRef? lit = refOfRow(groups, _work.opened);
          return (
            _work.list,
            <String>[for (final OfferGroup group in groups) for (final String id in group.ids) if (file.state.open[id] ?? false) id].join('\n'),
            lit == null ? null : editor.reveal.lit(file.kind, file.id, lit.path),
          );
        },
        also: file,
        builder: (BuildContext context, Editor editor, (Object, String, int?) _) => _tab(editor),
      );

  /// Turns to an offer that somebody asked to see, and opens it.
  void _follow(Editor editor, List<OfferGroup> groups) {
    final OfferRef? ref = offerAt(file.wanted);
    final String? row = rowOf(groups, ref);
    if (row == null || !_work.asked(editor.reveal.asked)) return;
    final List<String> rows = <String>[for (final OfferGroup group in groups) ...group.ids];
    file.state.open[row] = true;
    _work
      ..opened = row
      ..picking = false
      ..query = ''
      ..page = rows.indexOf(row) ~/ rowsPerPage;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0, minWidth: Length.zero);
  static const BoxStyle _under = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)), shrink: 0);
  static const BoxStyle _heading = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));
  static const BoxStyle _groups = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(12), shrink: 0, minWidth: Length.zero);

  Widget _tab(Editor editor) {
    final ShopWork work = _work;
    final List<OfferGroup> all = offerGroups(file);
    final int count = all.fold(0, (int sum, OfferGroup each) => sum + each.offers.length);
    final bool searches = count > rowsPerPage ~/ 4 && !file.finding;
    final String query = searches ? work.query.trim() : '';
    final List<(OfferGroup, int)> rows = <(OfferGroup, int)>[
      for (final OfferGroup group in all)
        for (int at = 0; at < group.offers.length; at++)
          if (query.isEmpty || offerFits(group.offers[at], query)) (group, at),
    ];
    final int page = math.min(work.page, math.max(0, (rows.length - 1) ~/ rowsPerPage));
    final int start = page * rowsPerPage, end = math.min(rows.length, start + rowsPerPage);
    final List<(OfferGroup, int)> here = rows.sublist(start, end);
    final Map<String, List<Diagnostic>> notes = _notes();
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      if (!file.finding) ...<Widget>[
        if (isContainerShop(_shop)) ChestShopLine(file),
        if (count > 0) _bar(editor, count, searches ? rows.length : null),
      ],
      for (final Diagnostic each in _loose(all)) GuiNotice(problemWords(file, each), tone: each.severity == DiagnosticSeverity.error ? WorkTone.problem : WorkTone.warning),
      for (final Diagnostic each in notes[''] ?? const <Diagnostic>[]) GuiNotice(noteWords(each), tone: WorkTone.neutral),
      if (count == 0)
        const WorkEmpty(title: 'No offers yet')
      else if (rows.isEmpty)
        WorkEmpty(title: 'No offer fits "$query"')
      else
        StyledBox(styles: const <BoxStyle>[
          _groups
        ], children: <Widget>[
          for (final OfferGroup group in all)
            if (<int>[for (final (OfferGroup each, int at) in here) if (identical(each, group)) at] case final List<int> places when places.isNotEmpty)
              StyledBox(key: ValueKey<String>('${group.page}:${group.grid}'), styles: const <BoxStyle>[_column], children: <Widget>[
                StyledBox(styles: const <BoxStyle>[_heading], children: <Widget>[WorkHeading(group.title, actions: <Widget>[if (!group.modeOn) const RowFact('Mode off', tip: 'Players do not see these: the shop has no such mode')])]),
                _rows(editor, group, places, notes, moves: query.isEmpty && !work.picking),
              ]),
        ]),
      if (rows.length > rowsPerPage) PageTurner(start: start, end: end, count: rows.length, what: 'offers', onTurn: (int by) => editor.view.change(() => work.page = page + by)),
      if (!file.finding && !work.picking) StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[AddOffer(file)]),
    ]);
  }

  // ---- the bar above the list -----------------------------------------------

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(6), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)), shrink: 0);
  static const BoxStyle _count = BoxStyle(weight: 600, whiteSpace: WhiteSpace.nowrap, shrink: 0);
  static const BoxStyle _search = BoxStyle(display: BoxDisplay.grid, grow: 1, shrink: 1, basis: Length.px(140), maxWidth: Length.px(260), minWidth: Length.zero);
  static const BoxStyle _space = BoxStyle(grow: 1);

  Widget _bar(Editor editor, int count, int? matches) {
    final ShopWork work = _work;
    if (work.picking) return _picked(editor);
    return StyledBox(styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      StyledBox.text(countOf(count, 'offer'), tag: BoxTag.span, styles: const <BoxStyle>[_count]),
      if (matches != null)
        StyledBox(styles: const <BoxStyle>[
          _search
        ], children: <Widget>[
          WorkSearch(
            id: 'shop-offers-search',
            label: 'Search offers',
            value: work.query,
            matches: work.query.trim().isEmpty ? null : matches,
            onChanged: (String text) => editor.view.change(() => work
              ..query = text
              ..page = 0),
          ),
        ]),
      const StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_space]),
      if (file.advanced && count > 1) Button.ghost(label: 'Select', size: ButtonSize.sm, onPressed: () => editor.view.change(() => work.picking = true)),
    ]);
  }

  Widget _picked(Editor editor) {
    final ShopWork work = _work;
    final List<String> all = <String>[for (final OfferGroup group in offerGroups(file)) ...group.ids];
    final int count = work.picked.where(all.contains).length;
    void pick(Iterable<String> ids) => editor.view.change(() => work.picked = ids.toSet());
    return StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Selected offers'), styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      StyledBox.text('$count selected', tag: BoxTag.span, semantics: const BoxSemantics(role: BoxRole.status), styles: const <BoxStyle>[_count]),
      Button(label: 'Remove', variant: ButtonVariant.outline, size: ButtonSize.sm, disabled: count == 0, onPressed: _deletePicked),
      if (count < all.length) Button.ghost(label: 'Select all', size: ButtonSize.sm, onPressed: () => pick(all)),
      if (count > 0) Button.ghost(label: 'Clear', size: ButtonSize.sm, onPressed: () => pick(const <String>[])),
      const StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_space]),
      Button.ghost(label: 'Done', size: ButtonSize.sm, onPressed: () => editor.view.change(() => work
        ..picking = false
        ..picked = <String>{})),
    ]);
  }

  void _deletePicked() {
    final FileContext now = file.latest;
    final List<OfferGroup> groups = offerGroups(now);
    final List<OfferRef> refs = <OfferRef>[for (final String id in _work.picked) ?refOfRow(groups, id)];
    if (refs.isEmpty) return;
    _remove(refs, 'Removed ${countOf(refs.length, 'offer')}');
    file.editor.view.change(() => _work.picked = <String>{});
  }

  void _remove(List<OfferRef> refs, String said) {
    editShop(file, (JsonMap shop) => (shop: removeOffers(shop, refs), ref: null), step: refs.length == 1 ? 'remove offer' : 'remove ${refs.length} offers');
    file.editor.toasts.undoable(said);
  }

  // ---- the rows -------------------------------------------------------------

  Widget _rows(Editor editor, OfferGroup group, List<int> places, Map<String, List<Diagnostic>> notes, {required bool moves}) => WorkOrder(
        label: group.title,
        checks: true,
        selected: _work.picking ? _work.picked : null,
        // Each list knows only its own rows.
        onSelected: (Set<String> next) => editor.view.change(() => _work.picked = <String>{..._work.picked.difference(group.ids.toSet()), ...next.where(group.ids.contains)}),
        onMove: !moves ? null : (int from, int to) => editShop(file, (JsonMap shop) => reorderOffer(shop, group.offers[places[from]].ref, places.first + to), step: 'move offer'),
        onKey: (KeyPress press, String id) {
          if (press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
          if (_work.picking) {
            _deletePicked();
            return true;
          }
          final int at = group.ids.indexOf(id);
          if (at < 0) return false;
          _removeOne(group.offers[at]);
          return true;
        },
        items: <WorkOrderItem>[for (final int at in places) _row(editor, group.offers[at], group.ids[at], notes)],
      );

  static Widget? _icon(BoardOffer offer) => switch (offerItem(offer)) { '' => null, final String item => ItemIcon(withNamespace(item), size: 20) };

  WorkOrderItem _row(Editor editor, BoardOffer offer, String id, Map<String, List<Diagnostic>> notes) {
    final String path = offer.ref.path, words = offerWords(offer);
    final List<Diagnostic> problems = file.problemsAt(path);
    final int errors = problems.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;
    final bool open = file.state.open[id] ?? false;
    final Widget? icon = _icon(offer);
    final List<Widget> facts = <Widget>[
      if (asInt(asMap(offer.entry['stock'])['maximum']) case final int stock) RowFact('$stock in stock'),
      if (offerPrice(offer) case final String price) RowFact(price),
    ];
    if (_work.picking) {
      final Set<String> picked = _work.picked;
      // The list ends its selection at a plain tap, so the tap starts from the
      // one that was there before it.
      return WorkOrderItem(WorkRow(
        id: id,
        name: words,
        leading: icon,
        marks: facts,
        onTap: () => editor.view.change(() => _work.picked = picked.contains(id) ? picked.difference(<String>{id}) : <String>{...picked, id}),
      ));
    }
    return WorkOrderItem(
      WorkRow(
        id: id,
        name: words,
        leading: icon,
        expanded: open,
        onTap: () => editor.view.change(() {
          file.state.open[id] = !open;
          if (!open) {
            _work.opened = id;
          } else if (_work.opened == id) {
            _work.opened = null;
          }
        }),
        lit: editor.reveal.lit(file.kind, file.id, path),
        marks: <Widget>[
          ...facts,
          ...FaultCount.of(errors, problems.length - errors),
        ],
        tools: <Widget>[IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $words', size: ButtonSize.iconSm, onPressed: () => _removeOne(offer))],
        keepsTools: true,
        menu: <ArcaneMenuItem>[
          const WorkMoveItem.up(),
          const WorkMoveItem.down(),
          MenuItemAction(label: 'Duplicate', onSelect: () => editShop(file, (JsonMap shop) => duplicateOffer(shop, offer.ref), step: 'duplicate offer')),
          MenuItemAction(label: 'Remove', shortcut: 'Del', destructive: true, onSelect: () => _removeOne(offer)),
        ],
      ),
      builder: () => StyledBox(id: fieldId(path), children: <Widget>[OfferForm(file, offer, id, notes: notes[path] ?? const <Diagnostic>[])]),
    );
  }

  void _removeOne(BoardOffer offer) => _remove(<OfferRef>[offer.ref], 'Removed ${offerWords(offer)}');

  // ---- what is wrong, and what one window does not show --------------------

  /// Problems of the pages that no offer and no setting has a row for.
  List<Diagnostic> _loose(List<OfferGroup> groups) {
    final List<Diagnostic> all = file.problemsAt(r'$.pages');
    if (all.isEmpty || file.finding) return const <Diagnostic>[];
    final List<String> offers = <String>[for (final OfferGroup group in groups) for (final BoardOffer offer in group.offers) offer.ref.path];
    bool ofPage(String path) => <String>[r'$.pages[*].name', r'$.pages[*].rows', r'$.pages[*].permission'].any((String each) => pathWithin(path, each));
    return <Diagnostic>[
      for (final Diagnostic each in all)
        if (!ofPage(each.path) && !offers.any((String path) => pathWithin(each.path, path))) each,
    ];
  }

  /// What the window of the shop cannot show, by offer. Those of the whole
  /// shop have an empty key.
  Map<String, List<Diagnostic>> _notes() {
    final Map<String, List<Diagnostic>> notes = <String, List<Diagnostic>>{};
    if (file.finding) return notes;
    for (final Diagnostic each in shopStyleNotes(_shop, effectiveShopStyle(_shop))) {
      if (each.path == r'$.layout') continue;
      (notes[each.path == r'$.pages' ? '' : each.path] ??= <Diagnostic>[]).add(each);
    }
    return notes;
  }
}

/// Adds an offer of the kind that is picked, and opens it.
class AddOffer extends StatelessWidget {
  const AddOffer(this.file, {super.key});

  final FileContext file;

  void _add(String kind) {
    final FileContext now = file.latest;
    final OfferRef? near = refOfRow(offerGroups(now), ShopWork.of(file).opened);
    final JsonMap shop = asMap(now.document.json);
    final ShopEdit made = addOffer(shop, kind, page: near?.page ?? 0);
    final OfferRef ref = made.ref!;
    openNext(file, ref);
    ShopWork.of(file)
      ..query = ''
      ..page = boardOffers(made.shop).indexWhere((BoardOffer each) => each.ref == ref) ~/ rowsPerPage;
    now.expect(ref.path);
    now.edit(r'$', made.shop, step: 'add offer');
  }

  @override
  Widget build(BuildContext context) {
    final bool chests = isContainerShop(asMap(file.document.json));
    return ArcaneDropdownMenu(
      trigger: Button(label: 'Add offer', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm),
      items: <ArcaneMenuItem>[
        for (final String kind in shopOfferKinds)
          if (!chests || kind == 'trade' || kind == 'static') MenuItemAction(label: offerKindTags[kind]!, onSelect: () => _add(kind)),
      ],
    );
  }
}

/// Whose chests a chest shop sells from.
class ChestShopLine extends StatelessWidget {
  const ChestShopLine(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<Map<String, String>>(
        read: (Editor editor) => editor.names.sources.players,
        also: file.part(r'$'),
        builder: (BuildContext context, Editor editor, Map<String, String> players) {
          final JsonMap shop = asMap(file.document.json);
          final List<Object?> chests = asList(shop['containers']);
          final String owner = shopOwnerName(shop, players);
          final JsonMap first = asMap(chests.first);
          final String whose = owner == unknownShopOwner ? 'its' : '$owner\'s';
          final String where = chests.length == 1 ? '$whose chest at ${<String>[for (final String axis in const <String>['x', 'y', 'z']) '${first[axis] ?? 0}'].join(', ')}' : '$whose ${chests.length} chests';
          return WorkProperties(children: <Widget>[
            WorkProperty(label: 'Chest shop', control: MutedLine('Trades come from $where'), tip: 'The chests hold the stock and take what players pay with.', tipHref: Docs.chestShops.url),
          ]);
        },
      );
}
