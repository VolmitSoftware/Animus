import 'dart:math' as math;

import '../../host/slots.dart' show DrawnView;
import '../../logic/npc/route_model.dart' show RouteBounds;

/// Where a map looks. It lives in the state of the screen, so that buttons
/// beside the map can move it, and it follows what is on the map until
/// somebody moves it.
final class MapCamera {
  /// Pixels a block takes when it is as near and as far as it gets.
  static const double nearest = 64, farthest = 0.125;

  /// Pixels around what is on the map, for the numbers and the buttons.
  static const double _room = 24;

  /// The box the map stands in. A map draws before its size is known.
  double width = 640, height = 360;

  /// The place in the middle and the pixels of one block.
  DrawnView view = const DrawnView(0, 0, 8);

  RouteBounds? _area;
  List<(double, double)> _places = const <(double, double)>[];
  bool _held = false, _placed = false;
  void Function()? _changed;

  /// Somebody moved the map, so it no longer follows its content.
  bool get held => _held;

  /// The map that draws this. One at a time.
  void attach(void Function() changed) => _changed = changed;
  void detach() => _changed = null;

  /// The first real size, or another one.
  void resize(double width, double height) {
    if (width <= 0 || height <= 0 || width == this.width && height == this.height) return;
    this.width = width;
    this.height = height;
    if (!_held && _area != null) view = _fitting(_area!);
  }

  /// What is on the map now: the room it takes, and the [places] in it. The
  /// view stays while all of it shows. For another place it stays while that
  /// one shows, or the map would jump away under the pointer that adds it.
  void follow(RouteBounds area, [List<(double, double)> places = const <(double, double)>[]]) {
    final RouteBounds? before = _area;
    final bool moved = places.length != _places.length || places.indexed.any(((int, (double, double)) each) => _places[each.$1] != each.$2);
    _places = places;
    if (before != null && before.minX == area.minX && before.minZ == area.minZ && before.maxX == area.maxX && before.maxZ == area.maxZ) return;
    _area = area;
    if (_held) return;
    final bool shows = moved && places.isNotEmpty ? places.every(((double, double) each) => _shows(RouteBounds(each.$1, each.$2, each.$1, each.$2))) : _shows(area);
    if (!_placed || !shows) view = _fitting(area);
    _placed = true;
  }

  /// Shows everything and follows again.
  void fit() {
    _held = false;
    if (_area case final RouteBounds area) view = _fitting(area);
    _changed?.call();
  }

  /// Comes nearer or goes back. The ground stays where it is at [around], a
  /// point of the box, or else in the middle.
  void zoom(double by, {(double, double)? around}) {
    _held = true;
    final (double left, double top) = around ?? (width / 2, height / 2);
    final (double x, double z) = at(left, top);
    final double scale = (view.scale * by).clamp(farthest, nearest);
    view = DrawnView(x - (left - width / 2) / scale, z - (top - height / 2) / scale, scale);
    _changed?.call();
  }

  /// Moves the ground by pixels.
  void pan(double dx, double dy) {
    _held = true;
    view = DrawnView(view.x - dx / view.scale, view.y - dy / view.scale, view.scale);
  }

  /// Brings a place into sight with some room around it.
  void show(double x, double z) {
    final (double left, double top) = view.toBox(x, z, width, height);
    const double room = 32;
    double off(double at, double size) => at < room ? at - room : (at > size - room ? at - size + room : 0);
    final double dx = off(left, width), dy = off(top, height);
    if (dx == 0 && dy == 0) return;
    view = DrawnView(view.x + dx / view.scale, view.y + dy / view.scale, view.scale);
  }

  /// The place in blocks at a point of the box.
  (double, double) at(double left, double top) => view.fromBox(left, top, width, height);

  bool _shows(RouteBounds area) {
    final (double left, double top) = at(0, 0);
    final (double right, double bottom) = at(width, height);
    return area.minX >= left && area.maxX <= right && area.minZ >= top && area.maxZ <= bottom;
  }

  DrawnView _fitting(RouteBounds area) => DrawnView(
        (area.minX + area.maxX) / 2,
        (area.minZ + area.maxZ) / 2,
        math.min(math.max(1, width - 2 * _room) / area.width, math.max(1, height - 2 * _room) / area.depth).clamp(farthest, nearest),
      );
}
