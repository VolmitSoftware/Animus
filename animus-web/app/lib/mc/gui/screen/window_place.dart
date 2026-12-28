import 'dart:math' as math;

/// Where a window of the game stands in its room on the page. One pixel of the
/// game is [scale] of the page, a whole number of pixels of the screen.
final class WindowPlace {
  const WindowPlace({required this.left, required this.top, required this.scale, required this.boxWidth, required this.boxHeight});

  /// The largest step for a window of [width] by [height] pixels of the game.
  /// [density] is how many pixels the screen has for one of the page. The room
  /// is as high as the window, or [roomHeight] when the window [fills] it.
  factory WindowPlace.fit({
    required int width,
    required int height,
    required double roomWidth,
    required double roomHeight,
    required double density,
    bool fills = true,
  }) {
    int steps(double room, int pixels) => ((room - 2 * edge) * density / pixels + 1e-6).floor();
    final int least = (_slot * density / 18 - 1e-6).ceil();
    final int wide = steps(roomWidth, width);
    final double scale = math.min(wide, math.max(steps(roomHeight, height), least)).clamp(1, math.max(1, (_most * density).floor())) / density;
    final double boxHeight = math.max(fills ? roomHeight : 0, height * scale + 2 * edge);
    double middle(double room, int pixels) => ((room - pixels * scale) / 2 * density).round() / density;
    return WindowPlace(left: middle(roomWidth, width), top: middle(boxHeight, height), scale: scale, boxWidth: roomWidth, boxHeight: boxHeight);
  }

  /// The whole screen of a player in a room of the page, as large as `auto`
  /// makes it: at least 320 by 240 pixels of the game where the room has them.
  factory WindowPlace.screen(double width, double height, double density) {
    final int steps = math.min(width * density / 320, height * density / 240).floor().clamp(1, math.max(1, (_most * density).floor()));
    return WindowPlace(left: 0, top: 0, scale: steps / density, boxWidth: width, boxHeight: height);
  }

  /// Kept free around the window.
  static const double edge = 4;

  /// The largest pixel of the game, and the smallest slot that is easy to
  /// press.
  static const double _most = 4, _slot = 32;

  final double left, top, scale, boxWidth, boxHeight;

  (double, double) inGame(double x, double y) => ((x - left) / scale, (y - top) / scale);

  /// The edges of the room in pixels of the game from the corner of the window.
  ({int left, int top, int right, int bottom}) get edges =>
      (left: (-left / scale).ceil(), top: (-top / scale).ceil(), right: ((boxWidth - left) / scale).floor(), bottom: ((boxHeight - top) / scale).floor());

  @override
  bool operator ==(Object other) =>
      other is WindowPlace && other.left == left && other.top == top && other.scale == scale && other.boxWidth == boxWidth && other.boxHeight == boxHeight;

  @override
  int get hashCode => Object.hash(left, top, scale, boxWidth, boxHeight);
}
