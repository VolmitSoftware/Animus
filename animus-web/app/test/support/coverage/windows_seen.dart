/// What a person sees of a chest window or a shop, and what each click does.
library;

import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart';
import 'package:animus_editor/logic/gui/play/sample_player.dart';
import 'package:animus_editor/logic/gui/play/window_visit.dart';
import 'package:animus_editor/logic/gui/shop_offers.dart';
import 'package:animus_editor/logic/gui/shop_viewer.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/gui/screen/chest_screen.dart';
import 'package:animus_editor/mc/gui/screen/screen_font.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/mc/gui/screen/tooltip.dart';
import 'package:animus_editor/mc/gui/screen/trade_screen.dart';

import '../screen_font.dart';

final ScreenFont _font = testFont();

ScreenSheet _sheet({(double, double)? pointer}) => ScreenSheet(_font, left: -200, top: -100, right: 500, bottom: 400, pointer: pointer);

String _tooltip(WindowItem item) {
  final ScreenSheet sheet = _sheet(pointer: const (40, 40));
  itemTooltip(sheet, item);
  return sheet.marks.join('\n');
}

String chestSeen(ChestLayout layout) {
  final ScreenSheet sheet = _sheet();
  chestScreen(sheet, layout, reveals: false);
  return <Object?>[
    ...sheet.marks,
    for (final ChestCell cell in layout.cells)
      if (cell.item case final WindowItem item when !cell.hidden) _tooltip(item),
  ].join('\n');
}

String _trades(WindowVisit visit) {
  final ScreenSheet sheet = _sheet();
  TradeScreen.draw(sheet, title: visit.tradeTitle, offers: visit.offers, chosen: visit.chosen, takes: true);
  return <Object?>[
    ...sheet.marks,
    for (final ShopOffer offer in visit.offers)
      for (final ShopGoods? goods in <ShopGoods?>[offer.costA, offer.costB, offer.result])
        if (goods?.shown case final WindowItem item) _tooltip(item),
  ].join('\n');
}

String windowSeen(WindowVisit visit) => !visit.open ? 'closed' : (visit.trades ? _trades(visit) : chestSeen(visit.chest!));

String playerSeen(SamplePlayer player) =>
    '${player.money} ${player.levels} ${<String>[for (final WindowItem? item in player.bag) item == null ? '-' : '${item.id} ${item.count} ${item.name} ${item.lore} ${item.components}'].join(',')}';

String eventsSeen(Iterable<StageEvent> events) => events.join('\n');

/// Ticks that pass after each click, for what an action puts off.
const int _after = 120;

typedef _Press = ({int slot, GuiClick how});

/// Clicks everything in a window, and in those that open from it, up to
/// [depth] clicks. [again] clicks each slot twice, and once more later.
String windowTried(WindowVisit Function() open, {int depth = 2, List<GuiClick> clicks = GuiClick.values, bool again = false}) {
  final StringBuffer out = StringBuffer();
  final Set<String> known = <String>{};
  WindowVisit replay(List<_Press> way) {
    final WindowVisit visit = open();
    for (final _Press press in way) {
      _press(visit, press, again: again);
    }
    return visit;
  }

  // The shortest way to each window is the one that goes on.
  final List<List<_Press>> ways = <List<_Press>>[const <_Press>[]];
  for (int at = 0; at < ways.length; at++) {
    final List<_Press> way = ways[at];
    final WindowVisit visit = replay(way);
    final String look = windowSeen(visit);
    out
      ..writeln(look)
      ..writeln(eventsSeen(visit.events))
      ..writeln(playerSeen(visit.player));
    if (!known.add(look) || way.length >= depth || !visit.open) continue;
    final int count = visit.trades ? visit.offers.length : visit.chest!.cells.length;
    for (int slot = 0; slot < count; slot++) {
      if (!visit.trades && (visit.chest!.cells[slot].hidden || visit.chest!.cells[slot].item == null)) continue;
      for (final GuiClick how in way.isEmpty ? clicks : const <GuiClick>[GuiClick.left]) {
        ways.add(<_Press>[...way, (slot: slot, how: how)]);
      }
    }
  }
  return '$out';
}

void _press(WindowVisit visit, _Press press, {required bool again}) {
  if (visit.trades) {
    visit
      ..choose(visit.offers[press.slot].key)
      ..takeResult(press.how);
  } else {
    visit.click(press.slot, press.how);
    if (again) {
      visit
        ..click(press.slot, press.how)
        ..passTo(visit.tick + _after ~/ 2)
        ..click(press.slot, press.how);
    }
  }
  visit.passTo(visit.tick + _after);
}

/// Midday of a day that lies in every discount of the examples.
final DateTime shopDay = DateTime.utc(2026, 6, 15, 12);

/// The player as somebody has him after a while of buying and selling.
void _almostOut(SamplePlayer player) {
  for (final WindowItem item in player.bag.nonNulls.toList()) {
    player.remove(item, player.count(item) - 1);
  }
}

void noRoom(SamplePlayer player) => player.add(const WindowItem('minecraft:cobblestone'), 64 * SamplePlayer.slots);

String shopSeen(JsonMap json, {required FindDocument find}) {
  const List<GuiClick> left = <GuiClick>[GuiClick.left];
  WindowVisit Function() visit({bool spent = false, bool locked = false, bool rich = true, String? style, void Function(SamplePlayer player)? after}) => () {
    final ShopViewer as = ShopViewer.without(json, goods: spent, permissions: locked);
    final WindowVisit made = WindowVisit.shop(
      'town:bakery',
      json,
      find: find,
      viewer: ShopViewer(now: shopDay, refused: as.refused, used: as.used, all: as.all, stock: as.stock),
      rich: rich,
      style: style,
    );
    after?.call(made.player);
    return made;
  };
  return <String>[
    windowTried(visit(), depth: 3, clicks: const <GuiClick>[GuiClick.left, GuiClick.shiftLeft]),
    windowTried(visit(rich: false), clicks: left),
    windowTried(visit(spent: true), clicks: left),
    windowTried(visit(locked: true), clicks: left),
    windowTried(visit(after: _almostOut), clicks: left),
    windowTried(visit(after: noRoom), clicks: left),
    windowTried(visit(style: 'native'), depth: 1, clicks: left),
  ].join('\n--\n');
}

String chestGuiSeen(JsonMap json, {required FindDocument find}) {
  WindowVisit Function() visit({bool rich = true, int seed = 1, int? variant, void Function(SamplePlayer player)? after}) => () {
    final WindowVisit made = WindowVisit.gui('town:hub', json, find: find, rich: rich, seed: seed, variant: variant);
    after?.call(made.player);
    return made;
  };
  const List<GuiClick> left = <GuiClick>[GuiClick.left];
  return <String>[
    windowTried(visit(), clicks: const <GuiClick>[GuiClick.left, GuiClick.right], again: true),
    windowTried(visit(rich: false, seed: 5), clicks: left),
    windowTried(visit(after: noRoom), depth: 1, clicks: left),
    for (int variant = 0; variant < asList(json['variants']).length; variant++) windowTried(visit(variant: variant), depth: 1, clicks: left),
  ].join('\n--\n');
}
