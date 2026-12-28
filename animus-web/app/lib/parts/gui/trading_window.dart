import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/gui/shop_offers.dart';
import '../../mc/gui/screen/chest_screen.dart' show Carried, plainWords;
import '../../mc/gui/screen/screen_sheet.dart';
import '../../mc/gui/screen/trade_screen.dart';
import 'game_window.dart';

/// The trading screen of a villager with a button for each offer in sight. The
/// list scrolls with the wheel, a finger and the arrow keys.
class TradingWindow extends StatefulWidget {
  const TradingWindow({
    required this.id,
    required this.title,
    required this.offers,
    this.carried = const <Never>[],
    this.chosen,
    this.selected,
    this.onOffer,
    this.onTake,
    this.share = .6,
    this.fills = false,
    this.behind,
    super.key,
  });

  final String id;

  /// Coloured already.
  final String title;
  final List<ShopOffer> offers;
  final Carried carried;

  /// The [ShopOffer.key] of the offer whose goods lie in the slots, and of the
  /// one that is worked on.
  final String? chosen, selected;
  final ValueChanged<String>? onOffer;

  /// Hears a press on what the chosen offer gives.
  final ValueChanged<SpotPress>? onTake;
  final double share;
  final bool fills;
  final Widget? behind;

  @override
  State<TradingWindow> createState() => _TradingWindowState();
}

class _TradingWindowState extends State<TradingWindow> {
  double _scroll = 0;

  /// Where a held pointer began: its height, the scroll at that time, and
  /// whether it holds the bar.
  (double, double, bool)? _held;

  int get _count => widget.offers.length;
  int _indexOf(Object? key) => widget.offers.indexWhere((ShopOffer offer) => offer.key == key);

  @override
  void initState() => _show(widget.selected);

  @override
  void didUpdateWidget(TradingWindow oldWidget) {
    if (widget.selected != oldWidget.selected) _show(widget.selected);
    _scroll = _scroll.clamp(0, TradeScreen.reach(_count)).toDouble();
  }

  void _show(String? key) {
    final int index = _indexOf(key);
    if (index >= 0) _scroll = TradeScreen.shows(index, _scroll, _count);
  }

  bool _scrollTo(double scroll) {
    final double to = scroll.clamp(0, TradeScreen.reach(_count)).toDouble();
    if (to == _scroll) return false;
    setState(() => _scroll = to);
    return true;
  }

  bool _key(Object spot, KeyPress press) {
    final int at = _indexOf(spot);
    final int next = switch (press.key) {
      BoxKey.arrowUp => at - 1,
      BoxKey.arrowDown => at + 1,
      BoxKey.home => 0,
      BoxKey.end => _count - 1,
      _ => -1,
    };
    if (at < 0 || next < 0 || next >= _count) return false;
    final String id = '${widget.id}-${widget.offers[next].key}';
    _scrollTo(TradeScreen.shows(next, _scroll, _count));
    PageWindow.of(context).afterBuild(() => PageWindow.of(context).focus(id));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final ValueChanged<String>? tell = widget.onOffer;
    final bool scrolls = TradeScreen.reach(_count) > 0;
    return GameWindow(
      id: widget.id,
      label: 'Trading screen: ${plainWords(widget.title)}',
      width: TradeScreen.width,
      height: TradeScreen.height,
      draw: (ScreenSheet sheet) =>
          TradeScreen.draw(sheet, title: widget.title, offers: widget.offers, chosen: widget.chosen, scroll: _scroll, carried: widget.carried, takes: widget.onTake != null),
      selected: widget.selected,
      share: widget.share,
      fills: widget.fills,
      behind: widget.behind,
      onPress: tell == null ? null : (Object spot, SpotPress how) => spot == TradeScreen.result ? widget.onTake?.call(how) : tell(spot as String),
      onKey: _key,
      onWheel: (double rows) => _scrollTo(_scroll + rows * 20),
      drag: !scrolls
          ? null
          : ScreenDrag(
              slack: 6,
              onPress: (double x, double y) => _held = TradeScreen.inList(x, y) ? (y, _scroll, TradeScreen.onBar(x, y)) : null,
              onMove: (double x, double y) {
                if (_held case (final double from, final double scroll, final bool bar)) {
                  _scrollTo(bar ? scroll + (y - from) * TradeScreen.perBarPixel(_count) : scroll + from - y);
                }
              },
              onEnd: () => _held = null,
            ),
    );
  }
}
