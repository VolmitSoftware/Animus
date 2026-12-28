import '../../mc/gui/screen/screen_art.dart';
import '../../mc/gui/screen/screen_sheet.dart';
import '../../mc/gui/screen/window_place.dart';
import '../../services/screen_pack.dart';

/// One window of the game between the page, which lays it out, and the browser,
/// which paints it. A pointer that moves paints the canvas and builds nothing.
final class ScreenController {
  ScreenController(this.pack);

  final ScreenPack pack;

  /// Draws the window from its upper left corner.
  void Function(ScreenSheet sheet)? draw;

  /// A color behind everything, `0xAARRGGBB`, that turns into [shadeBelow]
  /// downwards.
  int? shade, shadeBelow;

  /// Places a picture that fills its room, whenever the room changes.
  WindowPlace Function(double width, double height, double density)? fit;

  /// The browser measured the room.
  void measured(double width, double height) {
    if (fit case final WindowPlace Function(double width, double height, double density) fit) _place = fit(width, height, _density);
  }

  WindowPlace _place = const WindowPlace(left: 0, top: 0, scale: 1, boxWidth: 0, boxHeight: 0);
  WindowPlace get place => _place;
  set place(WindowPlace place) {
    if (place == _place) return;
    _place = place;
    repaint();
  }

  /// How many pixels the screen has for one of the page. Most have two; the
  /// browser says so once it draws.
  double get density => _density;
  double _density = 2;
  set density(double density) {
    if (density == _density) return;
    _density = density;
    onDensity?.call();
  }

  void Function()? onDensity;

  /// Paints soon. Set by the browser.
  void Function()? onChange;
  void repaint() => onChange?.call();

  (double, double)? _pointer, _spot;

  /// The pointer in pixels of the page from the corner of the room.
  void point((double, double)? at) {
    if (at == _pointer) return;
    _pointer = at;
    repaint();
  }

  /// Where the keyboard is, in pixels of the game.
  void rest((double, double)? at) {
    if (at == _spot) return;
    _spot = at;
    repaint();
  }

  /// Whether Shift was held with the last press.
  bool shift = false;

  /// Hears a press with the right button, or a long one with a finger, where
  /// the pointer is in pixels of the page. Answers whether it used the press.
  bool Function(double x, double y)? onRight;

  /// Answers whether the window scrolled by [rows] of a wheel.
  bool Function(double rows)? onWheel;

  ScreenSheet sheet({int tick = 0, bool pointed = true}) {
    final ({int left, int top, int right, int bottom}) edges = _place.edges;
    final (double, double)? pointer = _pointer == null ? _spot : _place.inGame(_pointer!.$1, _pointer!.$2);
    final ScreenSheet sheet = ScreenSheet(
      pack.font,
      left: edges.left,
      top: edges.top,
      right: edges.right,
      bottom: edges.bottom,
      tick: tick,
      pointer: pointed ? pointer : null,
    );
    if (shade case final int shade) {
      sheet.fill(edges.left - 1, edges.top - 1, edges.right - edges.left + 2, edges.bottom - edges.top + 2, shade, below: shadeBelow);
    }
    draw?.call(sheet);
    if (pointed && onCover != null) _cover(sheet);
    return sheet;
  }

  /// The spots whose upper left corner the words beside the pointer cover.
  Set<Object> get covered => _covered;
  Set<Object> _covered = const <Object>{};

  /// Hears that [covered] changed. Without it nobody finds out what is covered.
  void Function()? onCover;

  void _cover(ScreenSheet sheet) {
    final Set<Object> now = switch (sheet.tip) {
      (:final int left, :final int top, :final int right, :final int bottom) => <Object>{
        for (final ScreenSpot spot in sheet.spots)
          if (spot.x + 6 > left && spot.x < right && spot.y + 7 > top && spot.y < bottom) spot.id,
      },
      null => const <Object>{},
    };
    if (now.length == _covered.length && now.containsAll(_covered)) return;
    _covered = now;
    onCover!();
  }

  ScreenArt? get art => pack.art;
}
