import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_layout.dart';
import '../../logic/gui/gui_text.dart' show guiColorize;
import '../../logic/gui/play/window_visit.dart';
import '../../logic/gui/shop_board.dart';
import '../../logic/gui/shop_checks.dart' show effectiveShopStyle;
import '../../logic/gui/shop_layout.dart';
import '../../logic/gui/shop_offers.dart';
import '../../logic/gui/shop_viewer.dart';
import '../../logic/gui/shop_words.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/gui/chest_window.dart';
import '../../parts/gui/trading_window.dart';
import '../../parts/gui/tried_window.dart';
import '../../parts/pick/pick_field.dart';
import 'settings_tab.dart' show shopStyles;
import 'shop_work.dart';

/// The shop as a player sees it. A press on an offer opens its row, or buys
/// it while the shop is played.
class ShopPreview extends StatelessWidget {
  const ShopPreview(this.file, {super.key});

  final FileContext file;

  ShopWork get _work => ShopWork.of(file);

  /// The chest GUI that the shop is drawn in, when it has a list to fill.
  static JsonMap? _layout(Editor editor, JsonMap shop) {
    final String? id = asString(shop['layout']);
    final Object? gui = id == null ? null : editor.store.document(DocumentKind.inventory, id)?.json;
    return gui is JsonMap && layoutHasList(gui) ? gui : null;
  }

  @override
  Widget build(BuildContext context) => Watch<(Object, JsonPart)>(
        read: (Editor editor) => (_work.preview, JsonPart(_layout(editor, asMap(file.document.json)))),
        also: (file.key, file.advanced, file.phone, file.part(r'$')),
        builder: (BuildContext context, Editor editor, (Object, JsonPart) now) => _preview(context, editor, now.$2.value as JsonMap?),
      );

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(12), padding: Insets.all(Length.px(12)), minWidth: Length.zero);
  static const BoxStyle _tools = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(8), minWidth: Length.zero);
  static const BoxStyle _select = BoxStyle(display: BoxDisplay.grid, grow: 1, shrink: 1, basis: Length.px(130), maxWidth: Length.px(220), minWidth: Length.zero);
  static const BoxStyle _under = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, justify: BoxAlign.center, columnGap: Length.px(6), rowGap: Length.px(4), textAlign: TextAlign.center);

  /// Turns every window to the offer that was opened last, once.
  void _follow(JsonMap shop, OfferRef? selected, JsonMap? gui) {
    final ShopWork work = _work;
    final String? at = selected == null ? null : '${work.opened} ${selected.key}';
    if (at == work.followed) return;
    work.followed = at;
    if (selected == null) return;
    work
      ..shopPage = selected.page
      ..mode = selected.grid;
    final int index = gui == null ? -1 : layoutOffers(shop).indexWhere((BoardOffer offer) => offer.ref == selected);
    if (index < 0) return;
    final String? letter = asString(asMap(gui!['list'])['area']);
    final int size = layoutChest(gui, listEntries: 0).cells.where((ChestCell cell) => cell.maskChar == letter).length;
    if (size > 0) work.listPage = index ~/ size;
  }

  Widget _preview(BuildContext context, Editor editor, JsonMap? gui) {
    final ShopWork work = _work;
    final JsonMap shop = asMap(file.document.json);
    final OfferRef? selected = refOfRow(offerGroups(file), work.opened);
    _follow(shop, selected, gui);
    final String style = effectiveShopStyle(shop), window = file.advanced ? work.window ?? style : style;
    void change(void Function() to) => editor.view.change(to);

    final bool native = window == 'native';
    final JsonMap? inside = native ? null : gui;
    // The pages and the modes of the shop, which only its own window has.
    final List<String> modes = native || inside != null ? const <String>[] : shownShopModes(shop);
    final List<Object?> pages = native || inside != null ? const <Object?>[] : asList(shop['pages']);
    final String first = asString(shop['defaultMode']) ?? '';
    final String mode = modes.isEmpty ? '' : (modes.contains(work.mode) ? work.mode! : (modes.contains(first) ? first : modes.first));
    final int page = pages.isEmpty ? 0 : work.shopPage.clamp(0, pages.length - 1);

    final ({ChestLayout layout, int pages})? drawn = inside == null || work.plays ? null : layoutShopInGui(inside, shop, page: work.listPage);
    final int count = drawn?.pages ?? 1, shown = work.listPage.clamp(0, count - 1);

    void open(OfferRef? ref) {
      if (ref != null) editor.actions.openAt(file.kind, file.id, ref.path);
    }

    Widget chest(ChestLayout layout) {
      final int? slot = selected == null ? null : layout.cells.where((ChestCell cell) => offerAtCell(cell) == selected).firstOrNull?.slot;
      return ChestWindow(
        id: 'shop-window',
        layout: shopShownAs(layout, shop, soldOut: work.soldOut, noPermission: work.locked),
        label: 'Chest window',
        rests: slot,
        selected: slot,
        onSlot: (int at) => open(offerAtCell(layout.cells[at])),
      );
    }

    return WorkScroll(
      id: 'shop-preview',
      child: StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _tools
        ], children: <Widget>[
          PlaySwitch(id: 'shop-play', on: work.plays, onChanged: (bool on) => change(() => work.plays = on)),
          if (file.advanced)
            StyledBox(styles: const <BoxStyle>[
              _select
            ], children: <Widget>[
              ChoiceField<String>(label: 'Shown as', beside: false, value: window, options: shopStyles, onChanged: (String next) => change(() => work.window = next)),
            ]),
          if (modes.length > 1 && !work.plays) ChoiceField<String>(label: 'Mode', value: mode, options: <Pick<String>>[for (final String each in modes) Pick<String>(each, shopModeLabels[each] ?? each)], onChanged: (String next) => change(() => work.mode = next)),
          if (pages.length > 1 && !work.plays)
            StyledBox(styles: const <BoxStyle>[
              _select
            ], children: <Widget>[
              ChoiceField<int>(label: 'Page', beside: false, value: page, options: <Pick<int>>[for (int at = 0; at < pages.length; at++) Pick<int>(at, shopPageName(shop, at))], onChanged: (int next) => change(() => work.shopPage = next)),
            ]),
        ]),
        if (work.plays)
          TriedWindow(
            id: 'shop-window',
            of: (JsonPart(shop), window, JsonPart(gui), work.soldOut, work.locked, work.poor),
            open: () => WindowVisit.shop(
              file.id,
              shop,
              find: windowsOf(editor),
              viewer: ShopViewer.without(shop, goods: work.soldOut, permissions: work.locked),
              style: window,
              rich: !work.poor,
            ),
          )
        else if (native)
          TradingWindow(
            id: 'shop-window',
            title: guiColorize(shopTradeTitle(shop)),
            offers: nativeShopOffers(shop, viewer: ShopViewer.without(shop, goods: work.soldOut, permissions: work.locked)),
            chosen: selected?.key,
            selected: selected?.key,
            onOffer: (String key) => open(OfferRef.parse(key)),
          )
        else
          chest(drawn?.layout ?? layoutShop(shop, page: page, mode: mode)),
        StyledBox(styles: const <BoxStyle>[
          _under
        ], children: <Widget>[
          if (count > 1) ...<Widget>[
            IconButton(icon: ArcaneIcon.chevronLeft(size: IconSize.sm), tooltip: 'Previous page', size: ButtonSize.iconSm, disabled: shown == 0, onPressed: () => change(() => work.listPage = shown - 1)),
            MutedLine('Page ${shown + 1} of $count'),
            IconButton(icon: ArcaneIcon.chevronRight(size: IconSize.sm), tooltip: 'Next page', size: ButtonSize.iconSm, disabled: shown >= count - 1, onPressed: () => change(() => work.listPage = shown + 1)),
          ],
          if (window != style) MutedLine('Players get the ${style == 'native' ? 'trading screen' : 'chest window'}'),
        ]),
      ]),
    );
  }
}

/// The player that the preview is drawn for.
class ShopPreviewMenu extends StatelessWidget {
  const ShopPreviewMenu(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(bool, bool, bool)>(
        read: (Editor editor) => (ShopWork.of(file).soldOut, ShopWork.of(file).locked, ShopWork.of(file).poor),
        also: file.key,
        builder: (BuildContext context, Editor editor, (bool, bool, bool) now) {
          final ShopWork work = ShopWork.of(file);
          return ArcaneDropdownMenu(
            trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), tooltip: 'Show as', size: ButtonSize.iconSm),
            menuLabel: 'Show as',
            alignment: DropdownAlignment.right,
            items: <ArcaneMenuItem>[
              MenuItemCheckbox(label: 'Sold out', checked: now.$1, onChanged: (bool on) => editor.view.change(() => work.soldOut = on)),
              MenuItemCheckbox(label: 'Missing permission', checked: now.$2, onChanged: (bool on) => editor.view.change(() => work.locked = on)),
              MenuItemCheckbox(label: 'Nothing to pay with', checked: now.$3, onChanged: (bool on) => editor.view.change(() => work.poor = on)),
            ],
          );
        },
      );
}
