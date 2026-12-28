import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/shop_board.dart';
import '../../logic/gui/shop_offers.dart';
import '../../logic/gui/shop_words.dart';
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/plural.dart';
import '../../logic/words.dart';
import '../../model/animus_document.dart';

/// The offers of one mode of one page, in the order of their slots.
final class OfferGroup {
  const OfferGroup(this.page, this.grid, this.title, this.offers, this.ids);

  final int page;
  final String grid, title;
  final List<BoardOffer> offers;

  /// The row of each offer, which stays with it when it moves.
  final List<String> ids;

  bool get modeOn => offers.first.modeOn;
}

String _list(int page, String grid) => 'offers $page:$grid';

/// The name of the page at [index], as a person reads it.
String shopPageName(JsonMap shop, int index) {
  final String? name = asString(asMap(asList(shop['pages']).elementAtOrNull(index))['name']);
  return name == null || name.trim().isEmpty ? 'Page ${index + 1}' : name;
}

/// What the offers, their settings and the preview of one shop share. It stays
/// while the page is open.
final class ShopWork {
  ShopWork._();

  static final Expando<ShopWork> _kept = Expando<ShopWork>();

  static ShopWork of(FileContext file) => _kept[file.state] ??= ShopWork._();

  /// The row that was opened last. The preview marks its offer.
  String? opened;

  /// Several offers can be picked.
  bool picking = false;
  Set<String> picked = <String>{};
  String query = '';
  int page = 0;

  /// What the preview shows: the window, the mode and the pages of each, and
  /// a player who comes too late, may not buy or has nothing.
  String? window, mode;
  int shopPage = 0, listPage = 0;
  bool soldOut = false, locked = false, poor = false;

  /// Presses buy, and pick no offer.
  bool plays = false;

  /// The offers of the file as it was read last.
  AnimusDocument? _grouped;
  List<OfferGroup> _groups = const <OfferGroup>[];

  /// The offer that the preview turned to by itself.
  String? followed;

  /// The place in the file that the list has turned to.
  int _asked = 0;

  /// Answers false for a [request] that was followed before.
  bool asked(int request) {
    if (request == _asked) return false;
    _asked = request;
    return true;
  }

  /// What the list of offers draws, as one value.
  Object get list => (picking, (picked.toList()..sort()).join('\n'), query, page);

  /// What the preview draws.
  Object get preview => (opened, window, mode, shopPage, listPage, soldOut, locked, poor, plays);
}

/// Every offer in the order that the trading screen lists them, grouped by
/// mode and page.
List<OfferGroup> offerGroups(FileContext file) {
  final ShopWork work = ShopWork.of(file);
  if (!identical(work._grouped, file.document)) {
    work
      .._groups = _group(file)
      .._grouped = file.document;
  }
  return work._groups;
}

List<OfferGroup> _group(FileContext file) {
  final JsonMap shop = asMap(file.document.json);
  final bool pages = asList(shop['pages']).length > 1;
  final Map<(int, String), List<BoardOffer>> groups = <(int, String), List<BoardOffer>>{};
  for (final BoardOffer offer in boardOffers(shop)) {
    (groups[(offer.ref.page, offer.ref.grid)] ??= <BoardOffer>[]).add(offer);
  }
  return <OfferGroup>[
    for (final MapEntry<(int, String), List<BoardOffer>>(key: (int page, String grid), value: List<BoardOffer> offers) in groups.entries)
      OfferGroup(
        page,
        grid,
        pages ? '${offerGridTitles[grid]}, ${shopPageName(shop, page)}' : offerGridTitles[grid]!,
        offers,
        file.state.lists.of(_list(page, grid), <Object?>[for (final BoardOffer offer in offers) offer.entry]),
      ),
  ];
}

/// The place in the file of the offer whose row is [id], or null.
OfferRef? refOfRow(List<OfferGroup> groups, String? id) {
  if (id == null) return null;
  for (final OfferGroup group in groups) {
    final int at = group.ids.indexOf(id);
    if (at >= 0) return group.offers[at].ref;
  }
  return null;
}

/// The row that the offer at [ref] has.
String? rowOf(List<OfferGroup> groups, OfferRef? ref) {
  if (ref == null) return null;
  for (final OfferGroup group in groups) {
    if (group.page != ref.page || group.grid != ref.grid) continue;
    final int at = group.offers.indexWhere((BoardOffer offer) => offer.ref == ref);
    return at < 0 ? null : group.ids[at];
  }
  return null;
}

/// The offer that [path] is, or lies in.
OfferRef? offerAt(String? path) => switch (path == null ? null : parseJsonPath(path)) {
      <JsonStep>['pages', final int page, final String grid, final String slot, ...] when offerGridTitles.containsKey(grid) && int.tryParse(slot) != null => OfferRef(page, grid, int.parse(slot)),
      _ => null,
    };

/// Writes the shop that [edit] gives. An offer that changed its place keeps
/// its row open, also in another list.
void editShop(FileContext file, ShopEdit Function(JsonMap shop) edit, {required String step, String? opens}) {
  final FileContext now = file.latest;
  final JsonMap shop = asMap(now.document.json);
  final ShopEdit made = edit(shop);
  if (identical(made.shop, shop)) return;
  if (opens != null && made.ref != null) {
    final OfferRef ref = made.ref!;
    final ShopWork work = ShopWork.of(file);
    final List<OfferGroup> groups = offerGroups(now);
    // In its own list the row stays the same. Another list names it anew.
    final bool stays = refOfRow(groups, opens)?.sameGroup(ref) ?? false;
    final String row = stays ? opens : _nameNext(file, ref);
    file.editor.view.change(() {
      if (row != opens) _openAlike(file, opens, row);
      file.state.open[row] = true;
      work.opened = row;
    });
  }
  now.edit(r'$', made.shop, step: step);
}

/// Opens the groups of the row [to] that are open under the row [from].
void _openAlike(FileContext file, String from, String to) {
  for (final MapEntry<String, bool>(:String key, value: bool open) in file.state.open.entries.toList()) {
    if (key.contains(' $from')) file.state.open[key.replaceFirst(' $from', ' $to')] = open;
  }
}

String _nameNext(FileContext file, OfferRef ref) => file.state.lists.next(_list(ref.page, ref.grid));

/// The row that a new offer at [ref] will get, opened before it is there.
void openNext(FileContext file, OfferRef ref) {
  final String row = _nameNext(file, ref);
  file.state.open[row] = true;
  ShopWork.of(file).opened = row;
}

/// "4 bread".
String goodsWords(ShopGoods goods) {
  final String words = itemWords(goods.item);
  return goods.item.isEmpty ? words : '${goods.count} ${goods.count == 1 ? words : itemPlural(words)}';
}

/// What an offer is about, for its row under the heading of its kind.
String offerWords(BoardOffer offer) {
  final OfferSides sides = offerSides(offer.entry);
  switch (offer.type) {
    case 'trade':
      return offerSentence(offer.entry);
    case 'command':
      final String shown = guiPlainText(asString(asMap(offer.entry['display'])['name']) ?? '').trim();
      return '${shown.isEmpty ? idName(sides.gives.first.item) : shown}, runs ${countOf(sides.commands, 'command')}';
    case 'static':
      return idName(sides.gives.first.item);
    case 'sell':
      return goodsWords(sides.takes.first);
    default:
      return goodsWords(sides.gives.first);
  }
}

/// The item that stands for an offer on its row.
String offerItem(BoardOffer offer) {
  final OfferSides sides = offerSides(offer.entry);
  final List<ShopGoods> goods = offer.type == 'sell' ? sides.takes : sides.gives;
  return goods.isEmpty ? '' : goods.first.item;
}

/// "12", "Free" or "12, sale 9". Null for an offer without money.
String? offerPrice(BoardOffer offer) {
  final double? price = asDouble(offer.entry['price']);
  final int? levels = asInt(offer.entry['levels']);
  final bool paid = offer.type == 'buy' || offer.type == 'sell' || offer.type == 'command';
  final double? sale = asDouble(asMap(offer.entry['discount'])['price']);
  final String text = <String>[
    if (paid && (price ?? 0) == 0 && levels == null) 'Free' else if (price != null && price != 0) numberText(price),
    if (levels != null && levels > 0) countOf(levels, 'level'),
    if (sale != null) 'sale ${numberText(sale)}',
  ].join(', ');
  return text.isEmpty || offer.type == 'static' ? null : text;
}

/// Whether [offer] has every word of [query] in what it is about.
bool offerFits(BoardOffer offer, String query) {
  final String all = <String>[
    offerSentence(offer.entry),
    offer.id,
    offerItem(offer),
    guiPlainText(asString(asMap(offer.entry['display'])['name']) ?? ''),
    asString(offer.entry['permission']) ?? '',
  ].join(' ').toLowerCase();
  return query.trim().toLowerCase().split(RegExp(r'\s+')).every(all.contains);
}

/// A note says what it is about by where it stands.
String noteWords(Diagnostic note) => '${note.message[0].toUpperCase()}${note.message.substring(1)}';
