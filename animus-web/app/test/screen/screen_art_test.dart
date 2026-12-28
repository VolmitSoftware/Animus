import 'package:animus_editor/mc/gui/screen/screen_art.dart';
import 'package:animus_editor/mc/gui/screen/screen_font.dart';
import 'package:animus_editor/mc/npc/mc_text.dart';
import 'package:test/test.dart';

import '../support/screen_font.dart';

void main() {
  group('a picture that grows', () {
    int area(List<Patch> patches) => patches.fold(0, (int sum, Patch patch) => sum + patch.width * patch.height);

    test('should keep its corners and repeat what is between them', () {
      const ScreenSprite button = ScreenSprite(100, 50, 200, 20, border: (left: 3, top: 3, right: 3, bottom: 3));
      final List<Patch> patches = button.grown(88, 20);
      expect(patches.first, (fromX: 100, fromY: 50, fromWidth: 3, fromHeight: 3, x: 0, y: 0, width: 3, height: 3));
      expect(patches.last, (fromX: 297, fromY: 67, fromWidth: 3, fromHeight: 3, x: 85, y: 17, width: 3, height: 3));
      expect(area(patches), 88 * 20);
      expect(area(button.grown(500, 47)), 500 * 47);
      expect(patches.every((Patch patch) => patch.width == patch.fromWidth && patch.height == patch.fromHeight), isTrue);
    });

    test('should stretch its middle when it is made for that', () {
      const ScreenSprite frame = ScreenSprite(0, 0, 100, 100, border: (left: 10, top: 10, right: 10, bottom: 10), stretches: true);
      final List<Patch> patches = frame.grown(60, 40);
      expect(patches, hasLength(9));
      expect(patches[4], (fromX: 10, fromY: 10, fromWidth: 80, fromHeight: 80, x: 10, y: 10, width: 40, height: 20));
    });

    test('should read what the extract tool writes', () {
      final Map<String, ScreenSprite> sprites = ScreenArt.spritesOf(<String, Object?>{
        'a': <Object?>[1, 2, 3, 4],
        'b': <Object?>[1, 2, 30, 40, 5, 6, 7, 8, 1],
      });
      expect(sprites['a']!.border, isNull);
      expect((sprites['b']!.border, sprites['b']!.stretches), ((left: 5, top: 6, right: 7, bottom: 8), true));
    });
  });

  group('the letters', () {
    final ScreenFont font = testFont();

    test('should be as wide as in the game', () {
      expect(font.width(const <McTextRun>[McTextRun('Inventory')]), 50);
      expect(font.width(const <McTextRun>[McTextRun('Inventory', bold: true)]), 59);
      expect(font.width(const <McTextRun>[McTextRun('a '), McTextRun('b')]), 16);
    });

    test('should be drawn from few rectangles', () {
      expect(font.of('n'.runes.first).ink, <Ink>[(x: 0, y: 0, width: 5, height: 3), (x: 0, y: 4, width: 5, height: 3)]);
      expect(font.of(0x20).ink, isEmpty);
    });

    test('should leave a letter that the pack lacks to the page', () {
      expect((font.of(0x4E2D).written, font.of(0x4E2D).advance), ('中', 9));
      expect(font.of(0x2603).written, '☃');
    });

    test('should change into others of the same width while they are scrambled', () {
      final ScreenLetter other = font.scrambled('n'.runes.first, 7);
      expect(other.advance, 6);
      expect(font.scrambled(0x20, 7).ink, isEmpty);
    });
  });
}
