import 'gui_json.dart';
import 'gui_layout.dart';
import 'gui_text.dart';
import 'gui_values.dart';
import 'shop_board.dart';
import 'shop_layout.dart';
import 'shop_texts.dart';
import 'shop_viewer.dart';

/// A shop one player has open: what his window shows and where a click leads.
/// Every click gives the next [ShopVisit].
final class ShopVisit {
  ShopVisit(JsonMap shop, {ShopViewer viewer = const ShopViewer(), bool native = false, JsonMap? gui, GuiValues? values})
    : this._(shop, viewer, native: native, gui: gui != null && layoutHasList(gui) && !native ? gui : null, values: values);

  ShopVisit._(this.shop, this.viewer, {required this.native, this.gui, this.values, this.at = 0, String? mode, this.asked, this.taken}) {
    this.mode = mode ?? _firstMode();
  }

  final JsonMap shop;
  final ShopViewer viewer;

  /// The trading screen of a villager instead of a chest window.
  final bool native;

  /// The chest GUI the shop is drawn in.
  final JsonMap? gui;
  final GuiValues? values;

  /// The page: its place among those the viewer may see, or that of the list of
  /// [gui].
  final int at;
  late final String mode;

  /// The offer the window asks about before it is bought.
  final BoardOffer? asked;

  /// The offer the last click took.
  final BoardOffer? taken;

  late final List<int> pages = shopVisiblePages(shop, viewer);
  late final List<String> modes = shopFilledModes(shop, viewer);
  late final List<BoardOffer> offers = layoutOffers(shop, viewer: viewer);

  String _firstMode() {
    final String first = shopWord(shop['defaultMode']) ?? enabledShopModes(shop).first;
    return modes.contains(first) || modes.isEmpty ? first : modes.first;
  }

  /// Nobody has put an entry into the shop yet.
  late final bool empty = <JsonMap>[
    for (final Object? page in asList(shop['pages']))
      for (final String mode in enabledShopModes(shop)) asMap(asMap(page)[mode]),
  ].every((JsonMap grid) => grid.isEmpty);

  /// Why no window opens, as the player reads it in chat; null when one does.
  String? get refusal {
    final String? closed = asString(shop['closed']);
    if (closed != null) {
      final String reason = closed.isEmpty ? closed : '${closed[0].toLowerCase()}${closed.substring(1)}';
      return guiPlainText(shopText('closed', <String, String>{'shop': shopTitle(shop), 'reason': reason}));
    }
    if (!viewer.may(shop['permission'])) return guiPlainText(shopText('shopPermission'));
    return !empty && (modes.isEmpty || native && offers.isEmpty) ? guiPlainText(shopText('noPages')) : null;
  }

  /// Whether the trading screen shows and not a chest window.
  bool get trades => native && asked == null && !empty;

  ChestLayout get chest => switch (asked) {
    final BoardOffer offer => layoutShopConfirm(offer, viewer),
    _ when empty => layoutEmptyShop(shop),
    _ =>
      gui == null
          ? layoutShop(shop, page: pages[at], mode: mode, viewer: viewer)
          : layoutShopInGui(gui!, shop, page: at, variant: values == null ? null : chestVariant(gui!, values!), viewer: viewer, values: values).layout,
  };

  ShopVisit _next({int? at, String? mode, BoardOffer? asked, BoardOffer? taken}) =>
      ShopVisit._(shop, viewer, native: native, gui: gui, values: values, at: at ?? this.at, mode: mode ?? this.mode, asked: asked, taken: taken);

  /// The same window for the [viewer] as he is now.
  ShopVisit seenBy(ShopViewer viewer) => ShopVisit._(shop, viewer, native: native, gui: gui, values: values, at: at, mode: mode, asked: asked);

  /// The next page of the list of [gui], as its buttons turn it.
  ShopVisit turned(String target) => _next(
    at: chestTurned(target, page: at, pages: chest.pages),
  );

  /// After a click on [slot], or on the offer of that number in the trading
  /// screen; null when it closes the shop. The buttons of [gui] are its own:
  /// their actions come back through [turned].
  ShopVisit? clicked(int slot) {
    if (asked != null) return slot == shopConfirmSlot ? _next(taken: asked) : (slot == shopCancelSlot ? _next() : this);
    if (empty) return slot == shopEmptyCloseSlot ? null : this;
    if (native) return slot >= 0 && slot < offers.length ? _chosen(offers[slot]) : this;
    if (gui == null) {
      switch (shopControls(shopPageRows(shop, pages[at]), at: at, pages: pages.length, modes: modes.length)[slot]) {
        case 'previous':
          return _next(at: at - 1);
        case 'close':
          return null;
        case 'next':
          return _next(at: at + 1);
        case 'mode':
          return _next(mode: modes[(modes.indexOf(mode) + 1) % modes.length]);
      }
    }
    final ChestLayout window = chest;
    final OfferRef? ref = slot >= 0 && slot < window.cells.length ? offerAtCell(window.cell(slot)) : null;
    final BoardOffer? offer = ref == null ? null : offers.where((BoardOffer offer) => offer.ref == ref).firstOrNull;
    return offer == null ? this : _chosen(offer);
  }

  ShopVisit _chosen(BoardOffer offer) => shop['confirm'] == true ? _next(asked: offer) : _next(taken: offer);
}
