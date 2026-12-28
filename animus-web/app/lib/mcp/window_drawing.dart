/// Shops and chest GUIs as the windows of the game, drawn off the page.
library;

import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../logic/gui/gui_json.dart';
import '../logic/gui/gui_layout.dart';
import '../logic/gui/gui_text.dart' show guiColorize, guiPlainText;
import '../logic/gui/play/window_visit.dart';
import '../logic/gui/shop_board.dart' show shownShopModes;
import '../logic/gui/shop_checks.dart' show effectiveShopStyle;
import '../logic/gui/shop_layout.dart';
import '../logic/offline/stage_event.dart';
import '../mc/gui/screen/chest_screen.dart';
import '../mc/gui/screen/screen_sheet.dart';
import '../mc/gui/screen/trade_screen.dart';
import '../mc/gui/screen/window_place.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../parts/gui/screen_controller.dart';
import '../parts/gui/tried_window.dart' show windowsOf;
import '../services/screen_pack.dart';

/// What of a window is asked for. [page] counts from 1.
typedef WindowPart = ({int? page, int? variant, String? mode, int? slot, int tick});

typedef WindowDrawing = ({ScreenController screen, Json facts});

/// [document] in a picture of [width] by [height]. [pack] is loaded.
WindowDrawing windowDrawing(Editor editor, ScreenPack pack, AnimusDocument document, WindowPart part, {required double width, required double height}) {
  final JsonMap json = asMap(document.json);
  final WindowVisit visit;
  if (document.kind == DocumentKind.shop) {
    visit = WindowVisit.shop(document.id, json, find: windowsOf(editor));
  } else {
    final int variants = asList(json['variants']).length;
    if (part.variant case final int variant when variant >= variants) throw Refusal(variants == 0 ? 'This file has no variants.' : 'No variant $variant. The last is ${variants - 1}.');
    visit = WindowVisit.gui(document.id, json, find: windowsOf(editor), variant: part.variant);
  }
  if (!visit.open) throw Refusal('No window opens: ${_reason(visit)}');
  visit.passTo(part.tick);
  final ChestLayout? chest = visit.trades ? null : _chest(document, json, visit, part);
  final String title = guiPlainText(chest?.shownTitle ?? visit.tradeTitle);
  void draw(ScreenSheet sheet) => chest == null
      ? TradeScreen.draw(sheet, title: guiColorize(visit.tradeTitle), offers: visit.offers, chosen: visit.chosen, carried: visit.player.bag)
      : chestScreen(sheet, chest, carried: visit.player.bag, reveals: false);
  final ScreenController screen = ScreenController(pack)
    ..density = 1
    ..shade = _sky
    ..shadeBelow = _grass
    ..place = WindowPlace.fit(
      width: chest == null ? TradeScreen.width : WindowShape.width,
      height: chest == null ? TradeScreen.height : WindowShape.of(chest.width, chest.rows).height,
      roomWidth: width,
      roomHeight: height,
      density: 1,
    )
    ..draw = draw;
  if (part.slot case final int slot) {
    final List<ScreenSpot> spots = screen.sheet().spots;
    final ScreenSpot? spot = chest == null ? spots.elementAtOrNull(slot) : spots.where((ScreenSpot each) => each.id == slot).firstOrNull;
    if (spot == null) throw Refusal('Nothing to point at in slot $slot.');
    screen.rest((spot.middle.$1.toDouble(), spot.middle.$2.toDouble()));
  }
  return (screen: screen, facts: <String, Object?>{'title': title});
}

/// Behind a window, as the previews have it.
const int _sky = 0xFF383F4B, _grass = 0xFF1E2319;

String _reason(WindowVisit visit) =>
    guiPlainText(asString(visit.events.where((StageEvent each) => each.kind == 'message').lastOrNull?.values['text']) ?? 'its conditions do not hold for the sample player.');

ChestLayout _chest(AnimusDocument document, JsonMap json, WindowVisit visit, WindowPart part) {
  final ChestLayout first = visit.chest!;
  final bool own = document.kind == DocumentKind.shop && !_inGui(visit, json);
  final int pages = own ? asList(json['pages']).length : first.pages, page = part.page ?? 1;
  if (page < 1 || page > pages) throw Refusal('No page $page. ${pages == 1 ? 'There is 1' : 'There are $pages'}.');
  if (!own) {
    if (part.mode != null) throw const Refusal('This shop shows all its offers in one list, whatever the mode.');
    if (page > 1) visit.navigate('page', '${page - 1}');
    return visit.chest!;
  }
  final List<String> modes = shownShopModes(json);
  final String? mode = part.mode;
  if (mode != null && !modes.contains(mode)) throw Refusal('No mode $mode. There are ${modes.join(', ')}.');
  if (part.page == null && mode == null) return first;
  final String usual = asString(json['defaultMode']) ?? '';
  return layoutShop(json, page: page - 1, mode: mode ?? (modes.contains(usual) ? usual : modes.first));
}

/// Whether the shop is drawn in a chest GUI of its own.
bool _inGui(WindowVisit visit, JsonMap shop) => switch (visit.find(DocumentKind.inventory, asString(shop['layout']) ?? '')) {
      final JsonMap gui => effectiveShopStyle(shop) != 'native' && layoutHasList(gui),
      null => false,
    };
