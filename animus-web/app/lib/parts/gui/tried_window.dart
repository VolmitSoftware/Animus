import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/play/action_run.dart';
import '../../logic/gui/play/window_visit.dart';
import '../../logic/gui/shop_texts.dart' show shopPrice;
import '../../logic/gui/gui_text.dart' show guiColorize;
import '../../logic/plural.dart';
import '../../mc/gui/screen/hud_state.dart';
import '../../model/document_kind.dart';
import '../form/value_rows.dart' show MutedLine;
import '../game_colors.dart';
import '../stage/playback.dart';
import 'chest_window.dart';
import 'game_window.dart';
import 'happened.dart';
import 'hud_view.dart';
import 'trading_window.dart';

/// The windows of the workspace that one of them leads to.
FindDocument windowsOf(Editor editor) =>
    (DocumentKind kind, String id) => switch (editor.store.document(kind, id)?.json) {
      final JsonMap json => json,
      _ => null,
    };

/// Turns a window between edited and used.
class PlaySwitch extends StatelessWidget {
  const PlaySwitch({required this.id, required this.on, required this.onChanged, this.words = true, super.key});

  final String id;
  final bool on, words;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) =>
      WorkToolButton(WorkTool('Play', id: id, icon: ArcaneIcon.play, words: words, pressed: on, onPressed: () => onChanged(!on)));
}

/// The window that [visit] has open, as a player uses it.
class WindowView extends StatelessWidget {
  const WindowView({required this.id, required this.visit, required this.press, this.share = .6, this.fills = false, this.behind, super.key});

  final String id;
  final WindowVisit visit;

  /// Runs what a press does to [visit].
  final void Function(void Function() work) press;
  final double share;
  final bool fills;
  final Widget? behind;

  static GuiClick _click(SpotPress how) => GuiClick.of(shift: how.shift, right: how.right);

  @override
  Widget build(BuildContext context) => visit.trades
      ? TradingWindow(
          id: id,
          title: guiColorize(visit.tradeTitle),
          offers: visit.offers,
          carried: visit.player.bag,
          chosen: visit.chosen,
          onOffer: (String key) => press(() => visit.choose(key)),
          onTake: (SpotPress how) => press(() => visit.takeResult(_click(how))),
          share: share,
          fills: fills,
          behind: behind,
        )
      : ChestWindow(
          id: id,
          layout: visit.chest!,
          label: 'Chest window',
          carried: visit.player.bag,
          plays: true,
          onPress: (int slot, SpotPress how) => press(() => visit.click(slot, _click(how))),
          share: share,
          fills: fills,
          behind: behind,
        );
}

/// A window that an action opened, over the stage where it was set off.
class OverWindow extends StatefulWidget {
  const OverWindow({required this.id, required this.visit, required this.press, required this.height, this.focuses = true, super.key});

  final String id;
  final WindowVisit visit;
  final void Function(void Function() work) press;

  /// Of the stage in pixels, as long as the window has not been measured.
  final double height;

  /// Takes the focus when it opens.
  final bool focuses;

  @override
  State<OverWindow> createState() => _OverWindowState();
}

class _OverWindowState extends State<OverWindow> {
  static const BoxStyle _over = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    right: Length.zero,
    bottom: Length.zero,
    left: Length.zero,
    outline: BoxLine.none,
    layer: 3,
  );

  String get _box => '${widget.id}-over';
  late double _height = widget.height;
  VoidCallback? _stop;

  @override
  void didChangeDependencies() {
    final PageWindow window = PageWindow.of(context);
    _stop?.call();
    _stop = window.onSize(_box, () => _look(window));
    window.afterBuild(() {
      if (!mounted) return;
      if (widget.focuses) window.focus(_box, scrolls: false);
      _look(window);
    });
  }

  void _look(PageWindow window) {
    final double? height = mounted ? window.areaOf(_box)?.height : null;
    if (height != null && height > 0 && height != _height) setState(() => _height = height);
  }

  @override
  void dispose() => _stop?.call();

  @override
  Widget build(BuildContext context) => StyledBox(
    id: _box,
    tabIndex: -1,
    semantics: const BoxSemantics(role: BoxRole.dialog, label: 'Window'),
    onKey: (KeyPress press) {
      if (press.key != BoxKey.escape) return false;
      widget.press(widget.visit.close);
      return true;
    },
    styles: const <BoxStyle>[_over],
    children: <Widget>[
      WindowView(
        id: widget.id,
        visit: widget.visit,
        press: widget.press,
        share: _height / PageWindow.of(context).height,
        fills: true,
        behind: const StyledBox(),
      ),
    ],
  );
}

/// A chest GUI or a shop to use as a player would: clicks run, items and money
/// change hands, and what else happens stands behind the window and below it.
class TriedWindow extends StatefulWidget {
  const TriedWindow({required this.id, required this.open, required this.of, this.share = .6, super.key});

  final String id;
  final WindowVisit Function() open;

  /// What [open] opens. Another one begins anew.
  final Object of;
  final double share;

  @override
  State<TriedWindow> createState() => _TriedWindowState();
}

class _TriedWindowState extends State<TriedWindow> {
  late WindowVisit _visit = widget.open();
  final Playback _clock = Playback();

  @override
  void initState() => _clock.addListener(_pass);

  @override
  void didUpdateWidget(TriedWindow oldWidget) {
    if (oldWidget.of != widget.of) _begin();
  }

  @override
  void dispose() => _clock.dispose();

  void _begin() {
    _visit = widget.open();
    _clock.seek(0);
  }

  /// The time goes on only while something waits for it.
  void _pass() {
    if (!_clock.playing) return;
    if (_visit.passTo(_clock.tick.floor()) && mounted) setState(() {});
    if (_visit.idle && !HudState.of(_visit.events, _clock.tick).moving) _clock.pause();
  }

  /// Of the window that was closed, whose place stays as high.
  double _height = 240;

  String get _again => '${widget.id}-again';

  void _press(void Function() press) {
    final PageWindow window = PageWindow.of(context);
    final bool was = _visit.open;
    if (was) _height = window.areaOf(widget.id)?.height ?? _height;
    setState(press);
    _clock.play(window);
    // What had the focus is gone with the window, and comes back with it.
    if (was && !_visit.open) window.afterBuild(() => window.focus(_again));
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || !_visit.open) return false;
    _press(_visit.close);
    return true;
  }

  static const BoxStyle _column = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    align: BoxAlign.stretch,
    rowGap: Length.px(8),
    width: Length.full,
    minWidth: Length.zero,
  );
  static const BoxStyle _under = BoxStyle(
    display: BoxDisplay.flex,
    wrap: true,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    columnGap: Length.px(12),
    rowGap: Length.px(4),
  );

  static const BoxStyle _closed = BoxStyle(position: BoxPosition.relative, layer: 0, width: Length.full);

  Widget get _behind => HudView(events: () => _visit.events, clock: _clock, shade: GameColors.world);

  Widget get _window => _visit.open
      ? WindowView(id: widget.id, visit: _visit, press: _press, share: widget.share, behind: _behind)
      : StyledBox(
          id: widget.id,
          styles: <BoxStyle>[
            _closed,
            BoxStyle(height: Length.px(_height)),
          ],
          children: <Widget>[_behind],
        );

  @override
  Widget build(BuildContext context) => StyledBox(
    onKey: _key,
    styles: const <BoxStyle>[_column],
    children: <Widget>[
      _window,
      StyledBox(
        styles: const <BoxStyle>[_under],
        children: <Widget>[
          MutedLine('${shopPrice(_visit.player.money)} money, ${countOf(_visit.player.levels, 'level')}'),
          if (!_visit.open) Button.secondary(id: _again, label: 'Open again', size: ButtonSize.sm, onPressed: () => _press(_visit.reopen)),
          Button.ghost(
            label: 'Again',
            icon: ArcaneIcon.rotateCcw(size: IconSize.sm),
            size: ButtonSize.sm,
            onPressed: () => setState(_begin),
          ),
        ],
      ),
      Happened(_visit.events),
    ],
  );
}
