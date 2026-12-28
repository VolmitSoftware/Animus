import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/npc/route_model.dart' show RouteBounds;
import 'package:animus_editor/parts/map/map_camera.dart';
import 'package:animus_editor/parts/map/map_grid.dart';
import 'package:test/test.dart';

MapCamera cameraOver(List<(double, double)> places) => MapCamera()
  ..resize(400, 300)
  ..follow(areaAround(places));

void main() {
  test('a map shows all of its places', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)]);
    for (final (double x, double z) in <(double, double)>[(0, 0), (100, 40)]) {
      final (double left, double top) = camera.view.toBox(x, z, 400, 300);
      expect(left, inInclusiveRange(0, 400));
      expect(top, inInclusiveRange(0, 300));
    }
  });

  test('a place that shows already does not move the map', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)]);
    final DrawnView before = camera.view;
    camera.follow(areaAround(<(double, double)>[(0, 0), (50, 20), (100, 40)]));
    expect(camera.view, same(before));
    camera.follow(areaAround(<(double, double)>[(0, 0), (900, 40)]));
    expect(camera.view.scale, lessThan(before.scale));
  });

  test('a place put down at the edge does not move the map', () {
    final List<(double, double)> places = <(double, double)>[(0, 0)];
    final MapCamera camera = MapCamera()
      ..resize(400, 300)
      ..follow(areaAround(places), places);
    final DrawnView before = camera.view;
    final (double x, double z) = camera.at(396, 150);
    camera.follow(areaAround(<(double, double)>[...places, (x, z)]), <(double, double)>[...places, (x, z)]);
    expect(camera.view, same(before));
    camera.follow(areaAround(<(double, double)>[...places, (900, 0)]), <(double, double)>[...places, (900, 0)]);
    expect(camera.view.scale, lessThan(before.scale));
  });

  test('a map that somebody moved stays there until it is fitted', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)])..pan(50, 0);
    final DrawnView moved = camera.view;
    camera.follow(areaAround(<(double, double)>[(5000, 5000)]));
    expect(camera.view, same(moved));
    expect(camera.held, isTrue);
    camera.fit();
    expect(camera.held, isFalse);
    expect(camera.view.x, closeTo(5000, 1));
  });

  test('zoom keeps its limits and the middle', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)]);
    final double x = camera.view.x;
    for (int step = 0; step < 40; step++) {
      camera.zoom(2);
    }
    expect(camera.view.scale, MapCamera.nearest);
    expect(camera.view.x, x);
    for (int step = 0; step < 40; step++) {
      camera.zoom(.5);
    }
    expect(camera.view.scale, MapCamera.farthest);
  });

  test('zoom keeps the place under the pointer where it is', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)]);
    final (double left, double top) = camera.view.toBox(100, 40, 400, 300);
    camera.zoom(1.7, around: (left, top));
    final (double x, double y) = camera.view.toBox(100, 40, 400, 300);
    expect(x, closeTo(left, .001));
    expect(y, closeTo(top, .001));
  });

  test('a place outside comes into sight with room around it', () {
    final MapCamera camera = cameraOver(<(double, double)>[(0, 0), (100, 40)])..show(1000, 20);
    final (double left, double _) = camera.view.toBox(1000, 20, 400, 300);
    expect(left, closeTo(400 - 32, .01));
  });

  test('grid lines keep their distance at any zoom, and zero is an axis', () {
    for (final double scale in <double>[.125, .5, 1, 3, 8, 30, 64]) {
      expect(gridStep(scale) * scale, greaterThanOrEqualTo(14));
      expect(gridStep(scale) == 1 || gridStep(scale) / 2 * scale < 14, isTrue);
    }
    final List<DrawnShape> shapes = gridShapes(cameraOver(<(double, double)>[(-20, -20), (20, 20)]), line: 1, axis: 2, ink: 3, ground: 4);
    final Iterable<DrawnLine> axes = shapes.whereType<DrawnLine>().where((DrawnLine each) => each.color == 2);
    expect(axes, hasLength(2));
  });

  test('no edge of the map cuts a number of the grid', () {
    for (int step = 0; step < 60; step++) {
      final MapCamera camera = cameraOver(<(double, double)>[(-20, -20), (20, 20)])..pan(step * 3, step * 5);
      for (final DrawnText number in gridShapes(camera, line: 1, axis: 2, ink: 3, ground: 4).whereType<DrawnText>()) {
        final (double left, double top) = camera.view.toBox(number.x, number.y, 400, 300);
        expect(left + number.dx + number.text.length * number.size * .65, lessThanOrEqualTo(400));
        expect(top + number.dy - number.size / 2, greaterThanOrEqualTo(0));
      }
    }
  });

  test('an area of nothing still has a size', () {
    final RouteBounds area = areaAround(const <(double, double)>[]);
    expect(area.width, greaterThan(0));
    expect(area.depth, greaterThan(0));
  });
}
