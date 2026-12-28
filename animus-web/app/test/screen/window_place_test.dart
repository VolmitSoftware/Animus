// A window of the game stands in the middle of its room, with a whole number
// of pixels of the screen for one of the game.
import 'package:animus_editor/mc/gui/screen/window_place.dart';
import 'package:test/test.dart';

void main() {
  test('should take the largest whole step that fits both ways', () {
    final WindowPlace place = WindowPlace.fit(width: 176, height: 168, roomWidth: 700, roomHeight: 640, density: 1);
    expect(place.scale, 3);
    expect((place.left, place.top), ((700 - 528) / 2, (640 - 504) / 2));
    expect(place.boxHeight, 640);
  });

  test('should use every pixel of a fine screen', () {
    expect(WindowPlace.fit(width: 176, height: 168, roomWidth: 700, roomHeight: 640, density: 2).scale, 3.5);
    expect(WindowPlace.fit(width: 276, height: 166, roomWidth: 390, roomHeight: 700, density: 3).scale, closeTo(4 / 3, 1e-9));
  });

  test('should never draw larger than four pixels, or smaller than one of the screen', () {
    expect(WindowPlace.fit(width: 176, height: 168, roomWidth: 3000, roomHeight: 3000, density: 2).scale, 4);
    expect(WindowPlace.fit(width: 276, height: 166, roomWidth: 100, roomHeight: 100, density: 2).scale, .5);
  });

  test('should keep slots large enough to press and let the room scroll', () {
    final WindowPlace place = WindowPlace.fit(width: 176, height: 222, roomWidth: 390, roomHeight: 300, density: 2);
    expect(place.scale * 18, greaterThanOrEqualTo(32));
    expect(place.top, WindowPlace.edge);
    expect(place.boxHeight, 222 * place.scale + 2 * WindowPlace.edge);
  });

  test('should have slots for a finger on the smallest phone', () {
    for (final double room in <double>[360, 375, 390, 430]) {
      expect(WindowPlace.fit(width: 176, height: 222, roomWidth: room, roomHeight: 480, density: 3).scale, greaterThanOrEqualTo(2), reason: '$room');
    }
  });

  test('should stand on whole pixels of the screen', () {
    for (final double density in <double>[1, 1.25, 1.5, 2, 3]) {
      for (double room = 200; room < 900; room += 37) {
        final WindowPlace place = WindowPlace.fit(width: 176, height: 168, roomWidth: room, roomHeight: 500, density: density);
        for (final double each in <double>[place.scale, place.left, place.top]) {
          expect(each * density, closeTo((each * density).round(), 1e-6), reason: '$room at $density');
        }
      }
    }
  });

  test('should turn a place of the page into one of the game', () {
    const WindowPlace place = WindowPlace(left: 20, top: 10, scale: 2, boxWidth: 400, boxHeight: 300);
    expect(place.inGame(30, 20), (5, 5));
    expect((place.edges.left, place.edges.top, place.edges.right, place.edges.bottom), (-10, -5, 190, 145));
  });
}
