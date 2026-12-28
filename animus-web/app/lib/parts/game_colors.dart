import 'package:arcane_ui/arcane_ui.dart' show Color, Shade;

import '../logic/suggest/minimessage_tags.dart' show miniMessageColors, miniMessageSwatch;

/// The colors of the game, for text as players see it.
/// Everything else on the page takes its colors from the theme.
abstract final class GameColors {
  /// The ground of a chest window.
  static const Color window = Color(0xffc6c6c6);

  /// The dark ground that names and chat stand on in the game.
  static const Color backdrop = Color(0xff1b1b1f);

  /// The color of a run of text, which has no transparency of its own.
  static Color ofRun(int rgb) => Color(0xff000000 | rgb);
  static int rgbOf(Color color) => color.value & 0xffffff;

  static const Color bright = Color(0xffffffff), black = Color(0xff000000);

  /// The ground of a letter over a slot.
  static const Color letter = Color(0xb3000000);

  /// The world behind what the player sees, from the sky to the grass: as it
  /// is, and under the [shade] that the client lays over it behind a window.
  static const (int, int) world = (0xff6f86a8, 0xff3a4a2c), shaded = (0xff383f4b, 0xff1e2319), shade = (0xc0101010, 0xd0101010);

  /// The box that takes a press, and the same while the button is down.
  static const int box = 0x99ffffff, pressed = 0xffffffff;

  /// Draws text [width] pixels out on every side, so that it reads on a ground
  /// close to its own color.
  static List<Shade> outline(Color color, double width) => <Shade>[Shade(color, x: width), Shade(color, x: -width), Shade(color, y: width), Shade(color, y: -width)];

  /// The sixteen named colors, in the order of the game.
  static final Map<String, Color> text = <String, Color>{for (final MapEntry<String, String> each in miniMessageColors.entries) each.key: parse(each.value)!};

  /// A named color or `#RRGGBB`, as tags of a text have it.
  static Color? of(String name) => switch (miniMessageSwatch(name)) {
        final String hex => parse(hex),
        null => null,
      };

  static Color? parse(String hex) {
    final int? value = hex.length == 7 && hex.startsWith('#') ? int.tryParse(hex.substring(1), radix: 16) : null;
    return value == null ? null : Color(0xff000000 | value);
  }
}
