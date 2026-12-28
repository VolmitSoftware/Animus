import 'dart:async';
import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import '../../mc/gui/screen/screen_sheet.dart';
import '../../mc/gui/screen/window_place.dart';
import '../../services/screen_pack.dart';
import '../game_colors.dart';
import '../mono.dart';
import 'head_skins.dart';
import 'screen_controller.dart';

/// Follows a pointer that is held on a window. Places are pixels of the game.
final class ScreenDrag {
  const ScreenDrag({required this.onMove, this.onPress, this.onEnd, this.slack = 0});

  final void Function(double x, double y) onMove;
  final void Function(double x, double y)? onPress;
  final VoidCallback? onEnd;

  /// How many pixels of the page it moves before it counts as held.
  final double slack;
}

/// How a spot was pressed: the right button, or a long press, and Shift.
typedef SpotPress = ({bool right, bool shift});

/// A window of the game as the client draws it, in the largest whole pixels
/// that fit. Each of its spots is a button, and one stop of the Tab key leads
/// into the window, where the arrow keys go on.
class GameWindow extends StatefulWidget {
  const GameWindow({
    required this.id,
    required this.label,
    required this.width,
    required this.height,
    required this.draw,
    this.selected,
    this.onSpot,
    this.onPress,
    this.onKey,
    this.letterOf,
    this.lettersStay = false,
    this.drag,
    this.onWheel,
    this.rests,
    this.share = .6,
    this.fills = false,
    this.behind,
    super.key,
  });

  /// Of the room around the window. The window has `<id>-slots`, a spot
  /// `<id>-<spot>`.
  final String id;
  final String label;

  /// Its size in pixels of the game.
  final int width, height;
  final void Function(ScreenSheet sheet) draw;

  /// The spot that is worked on.
  final Object? selected;

  /// Hears which spot was pressed. Null leaves a window to look at.
  final ValueChanged<Object>? onSpot;

  /// Hears how it was pressed as well, the right button too.
  final void Function(Object spot, SpotPress how)? onPress;

  /// Answers whether it used the key; the arrow keys go on otherwise.
  final bool Function(Object spot, KeyPress press)? onKey;

  /// A letter over a spot. It shows while somebody works on the window, or all
  /// the time with [lettersStay].
  final String? Function(Object spot)? letterOf;
  final bool lettersStay;
  final ScreenDrag? drag;

  /// Answers whether the window scrolled by this many rows.
  final bool Function(double rows)? onWheel;

  /// The spot whose words show while no pointer is on the window.
  final Object? rests;

  /// How much of the height of the page the room may take, and whether it takes
  /// that much for a small window as well.
  final double share;
  final bool fills;

  /// What the player sees behind the window.
  final Widget? behind;

  @override
  State<GameWindow> createState() => _GameWindowState();
}

class _GameWindowState extends State<GameWindow> {
  PageWindow? _window;
  VoidCallback? _stopRoom, _stopPage;
  double? _room;
  ScreenController? _screen;
  List<ScreenSpot> _spots = const <ScreenSpot>[];

  /// The spot that the arrow keys are at.
  Object? _at;
  bool _focused = false;

  @override
  void didChangeDependencies() {
    final ScreenPack pack = ScreenPack.of(EditorScope.of(context).host);
    if (!identical(pack, _screen?.pack)) {
      _screen?.pack.removeListener(_again);
      pack.addListener(_again);
      _screen = ScreenController(pack)..onDensity = _again;
    }
    final PageWindow window = PageWindow.of(context);
    if (identical(window, _window)) return;
    _stop();
    _window = window;
    _room = window.areaOf(widget.id)?.width;
    _stopRoom = window.onSize(widget.id, _look);
    _stopPage = window.onResize(_again);
  }

  void _again() => _window?.afterBuild(() {
    if (mounted) setState(() {});
  });

  void _look() {
    if (!mounted) return;
    final double? room = _window?.areaOf(widget.id)?.width;
    if (room != null && room > 0 && room != _room) setState(() => _room = room);
  }

  void _stop() {
    _stopRoom?.call();
    _stopPage?.call();
  }

  @override
  void dispose() {
    _stop();
    _screen?.pack.removeListener(_again);
  }

  String _idOf(Object spot) => '${widget.id}-$spot';

  (double, double)? _inGame(PointerSpot spot) {
    final BoxArea? window = _window!.areaOf('${widget.id}-slots');
    final double scale = _screen!.place.scale;
    return window == null ? null : ((spot.x - window.left) / scale, (spot.y - window.top) / scale);
  }

  BoxDrag? get _drag {
    final ScreenDrag? drag = widget.drag;
    if (drag == null) return null;
    void tell(void Function(double x, double y)? to, PointerSpot spot) {
      if (_inGame(spot) case (final double x, final double y)) to?.call(x, y);
    }

    return BoxDrag(
      slack: drag.slack,
      onPress: (PointerSpot spot) => tell(drag.onPress, spot),
      onMove: (PointerSpot spot) {
        if (drag.slack == 0 || spot.drags) tell(drag.onMove, spot);
      },
      onRelease: (PointerSpot? _) => drag.onEnd?.call(),
    );
  }

  void _press(Object spot, {bool right = false}) {
    widget.onSpot?.call(spot);
    widget.onPress?.call(spot, (right: right, shift: _screen!.shift));
  }

  bool _right(double x, double y) {
    if (widget.onPress == null) return false;
    final (double, double) at = _screen!.place.inGame(x, y);
    final ScreenSpot? spot = _spots.where((ScreenSpot spot) => spot.holds(at.$1, at.$2)).firstOrNull;
    if (spot != null) _press(spot.id, right: true);
    return spot != null;
  }

  bool _key(ScreenSpot spot, KeyPress press) {
    if (press.key == BoxKey.enter || press.key == BoxKey.space) _screen!.shift = press.shift;
    if (widget.onKey?.call(spot.id, press) ?? false) return true;
    final ScreenSpot? next = switch (press.key) {
      BoxKey.arrowLeft => spotBeside(_spots, spot, -1, 0),
      BoxKey.arrowRight => spotBeside(_spots, spot, 1, 0),
      BoxKey.arrowUp => spotBeside(_spots, spot, 0, -1),
      BoxKey.arrowDown => spotBeside(_spots, spot, 0, 1),
      BoxKey.home => spotBeside(_spots, spot, -1, 0, last: true),
      BoxKey.end => spotBeside(_spots, spot, 1, 0, last: true),
      _ => null,
    };
    if (next == null) return false;
    _window!.focus(_idOf(next.id));
    return true;
  }

  void _focus(ScreenSpot spot, {required bool inside}) {
    if (inside) {
      // A press moves the focus as well, and the pointer says enough then.
      _focused = _window!.showsFocus;
      if (_at != spot.id) setState(() => _at = spot.id);
    } else if (_at == spot.id) {
      _focused = false;
    }
    _rest();
  }

  void _rest() {
    final Object? at = _focused ? _at : widget.rests;
    final ScreenSpot? spot = at == null ? null : _spots.where((ScreenSpot spot) => spot.id == at).firstOrNull;
    _screen!.rest(spot == null ? null : (spot.middle.$1.toDouble(), spot.middle.$2.toDouble()));
  }

  static const String _group = 'game-window';
  static const BoxStyle _roomStyle = BoxStyle(
    position: BoxPosition.relative,
    layer: 0,
    width: Length.full,
    minWidth: Length.zero,
    shrink: 0,
    overflowX: BoxOverflow.clip,
    overflowY: BoxOverflow.clip,
  );
  static const BoxStyle _under = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero);
  static const BoxStyle _held = BoxStyle(touchPanning: TouchPanning.none, textPicking: TextPicking.none);

  @override
  Widget build(BuildContext context) {
    final PageWindow window = _window!;
    final ScreenController screen = _screen!;
    final bool stage = widget.behind != null;
    final double high = window.height * widget.share, wide = _room ?? window.width;
    final WindowPlace place = WindowPlace.fit(
      width: widget.width,
      height: widget.height,
      roomWidth: wide,
      // What the player sees behind it is no higher than a screen of 4 to 3.
      roomHeight: stage && !widget.fills ? math.min(high, wide * .75) : high,
      density: screen.density,
      fills: widget.fills || stage,
    );
    final (int, int) behind = stage ? GameColors.shade : GameColors.shaded;
    screen
      ..draw = widget.draw
      ..onWheel = widget.onWheel
      ..onRight = _right
      ..onCover = widget.letterOf == null ? null : _again
      ..shade = behind.$1
      ..shadeBelow = behind.$2
      ..place = place;
    _spots = screen.sheet(pointed: false).spots;
    _rest();
    screen.repaint();
    final Object? entry =
        <Object?>[_at, widget.selected].where((Object? id) => id != null && _spots.any((ScreenSpot spot) => spot.id == id)).firstOrNull ??
        _spots.firstOrNull?.id;
    return StyledBox(
      id: widget.id,
      groups: const <String>[_group],
      styles: <BoxStyle>[
        _roomStyle,
        BoxStyle(height: Length.px(place.boxHeight)),
      ],
      children: <Widget>[
        if (widget.behind case final Widget behind) StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[behind]),
        PlatformSlot<ScreenView>(
          screenSlot,
          ScreenView(screen, EditorScope.of(context).models, HeadSkins.of(EditorScope.of(context))),
          fallback: const StyledBox(),
        ),
        if (screen.pack.failure case final ScreenFailure failure) _Failed(failure, screen.pack),
        StyledBox(
          id: '${widget.id}-slots',
          semantics: BoxSemantics(role: BoxRole.group, label: widget.label),
          drag: _drag,
          styles: <BoxStyle>[
            BoxStyle(
              position: BoxPosition.absolute,
              left: Length.px(place.left),
              top: Length.px(place.top),
              width: Length.px(widget.width * place.scale),
              height: Length.px(widget.height * place.scale),
            ),
            if (widget.drag != null) _held,
          ],
          children: <Widget>[
            for (final ScreenSpot spot in _spots)
              _Spot(
                spot,
                key: ValueKey<Object>(spot.id),
                id: _idOf(spot.id),
                scale: place.scale,
                selected: widget.selected == spot.id,
                entry: entry == spot.id,
                letter: screen.covered.contains(spot.id) ? null : widget.letterOf?.call(spot.id),
                letterStays: widget.lettersStay,
                onTap: widget.onSpot == null && widget.onPress == null ? null : () => _press(spot.id),
                onKey: (KeyPress press) => _key(spot, press),
                onFocus: (bool inside) => _focus(spot, inside: inside),
              ),
          ],
        ),
      ],
    );
  }
}

/// One place of a window, over what the canvas shows there.
class _Spot extends StatelessWidget {
  const _Spot(
    this.spot, {
    required this.id,
    required this.scale,
    required this.selected,
    required this.entry,
    required this.letter,
    required this.letterStays,
    required this.onTap,
    required this.onKey,
    required this.onFocus,
    super.key,
  });

  final ScreenSpot spot;
  final String id;
  final double scale;
  final bool selected, entry, letterStays;
  final String? letter;
  final VoidCallback? onTap;
  final KeyHandler onKey;
  final ValueChanged<bool> onFocus;

  static const BoxStyle _button = BoxStyle(
    position: BoxPosition.absolute,
    padding: Insets.zero,
    background: Colors.transparent,
    cursor: BoxCursor.pointer,
    textPicking: TextPicking.none,
  );
  static const BoxStyle _plain = BoxStyle(position: BoxPosition.absolute);
  static const BoxStyle _letter = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    left: Length.zero,
    background: GameColors.letter,
    color: GameColors.bright,
    leading: 1.3,
    weight: 600,
    catchesPointer: false,
  );

  /// Leaves the item of a small slot in sight.
  BoxStyle get _size {
    final double high = math.min(11, spot.height * scale * .4);
    return BoxStyle(
      fontSize: Length.px(high),
      padding: Insets.symmetric(horizontal: Length.px(high * .27)),
    );
  }

  /// A letter is there for whoever works on the window: under a pointer, with
  /// the keyboard, or with a finger.
  static const BoxStyle _comes = BoxStyle(
    opacity: 0,
    on: <BoxOn>[
      BoxOn(
        BoxWhen.any(<BoxWhen>[
          BoxWhen.around(_GameWindowState._group, BoxState.hovered),
          BoxWhen.around(_GameWindowState._group, BoxState.focusWithin),
          BoxWhen.coarsePointer,
        ]),
        BoxStyle(opacity: 1),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final bool presses = onTap != null;
    return StyledBox(
      id: id,
      tag: presses ? BoxTag.button : BoxTag.div,
      tabIndex: entry ? 0 : -1,
      semantics: BoxSemantics(role: presses ? null : BoxRole.img, label: spot.label, pressed: presses ? selected : null),
      onTap: onTap,
      onKey: onKey,
      onFocus: onFocus,
      styles: <BoxStyle>[
        if (presses) _button else _plain,
        BoxStyle(
          left: Length.px(spot.x * scale),
          top: Length.px(spot.y * scale),
          width: Length.px(spot.width * scale),
          height: Length.px(spot.height * scale),
          outline: selected ? BoxLine(2, c.accent) : BoxLine.none,
          outlineGap: selected ? -1 : null,
          layer: selected ? 1 : null,
          on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(3, c.ring), outlineGap: 0, layer: 2))],
        ),
      ],
      children: <Widget>[
        if (letter case final String letter)
          StyledBox.text(letter, tag: BoxTag.span, semantics: BoxSemantics.decoration, styles: <BoxStyle>[_letter, monoOf(c), _size, if (!letterStays) _comes]),
      ],
    );
  }
}

/// Says that the pictures of the windows are not there.
class _Failed extends StatelessWidget {
  const _Failed(this.failure, this.pack);

  final ScreenFailure failure;
  final ScreenPack pack;

  static const BoxStyle _middle = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    right: Length.zero,
    bottom: Length.zero,
    left: Length.zero,
    layer: 3,
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    justify: BoxAlign.center,
  );

  @override
  Widget build(BuildContext context) => StyledBox(
    styles: <BoxStyle>[
      _middle,
      BoxStyle(background: WorkColors.of(context).inset),
    ],
    children: <Widget>[
      WorkEmpty.failed(
        title: failure == ScreenFailure.missing ? 'The window pictures are missing from this site' : 'The window pictures did not download',
        actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: () => unawaited(pack.retry()))],
      ),
    ],
  );
}
