import 'dart:typed_data';

import 'package:block_stage/block_stage.dart' show GameFont, Glyph;

import '../../../host/pixels.dart';
import '../../npc/mc_text.dart';

/// A part of a letter that is one colour, in pixels of the game from the upper
/// left corner of its line.
typedef Ink = ({double x, double y, double width, double height});

/// One letter as a window writes it.
final class ScreenLetter {
  const ScreenLetter(this.advance, {this.ink = const <Ink>[], this.boldBy = 1, this.written});

  /// From this letter to the next one.
  final double advance;
  final List<Ink> ink;

  /// How far the second stroke of bold text is set off.
  final double boldBy;

  /// Written with a font of the page, because the game's has no picture of it.
  final String? written;

  double advanceOf(bool bold) => advance + (bold ? boldBy : 0);
}

/// The letters of the client for a window: as wide as [GameFont] says, drawn
/// from the pixels of its sheet.
final class ScreenFont {
  ScreenFont(this._font, this._sheet);

  /// Without pictures, until the pack has come.
  ScreenFont.blank() : this(GameFont(), Pixels(0, 0, Uint8List(0)));

  final GameFont _font;
  final Pixels _sheet;
  final Map<int, ScreenLetter> _letters = <int, ScreenLetter>{};
  final Map<Glyph, ScreenLetter> _drawn = <Glyph, ScreenLetter>{};

  /// The height of a letter, and from one line of a tooltip to the next.
  static const int letterHeight = 8, lineHeight = 10;

  ScreenLetter of(int rune) => _letters[rune] ??= _font.knows(rune) ? _of(_font.of(rune)) : _strange(rune);

  ScreenLetter _of(Glyph glyph) => _drawn[glyph] ??= ScreenLetter(glyph.advance, ink: glyph.empty ? const <Ink>[] : _trace(glyph), boldBy: glyph.boldBy);

  /// Unifont, which the client falls back to, has 8 or 16 half pixels.
  static ScreenLetter _strange(int rune) {
    final bool wide = rune >= 0x1100 && rune < 0xFB00 || rune >= 0x1F000;
    return ScreenLetter(wide ? 9 : 5, boldBy: .5, written: String.fromCharCode(rune));
  }

  /// Another letter that is as wide, for obfuscated text.
  ScreenLetter scrambled(int rune, int roll) => _font.knows(rune) && rune != 0x20 ? _of(_font.scrambled(_font.of(rune), roll)) : of(rune);

  /// The pixels of a letter as few rectangles: runs in a row, joined with the
  /// same run in the rows above.
  List<Ink> _trace(Glyph glyph) {
    final int left = (glyph.uv[0] * _sheet.width).round(), top = (glyph.uv[1] * _sheet.height).round();
    final int across = (glyph.uv[2] * _sheet.width).round() - left, down = (glyph.uv[3] * _sheet.height).round() - top;
    final double scale = glyph.height / down;
    // The base line of a line is 7 under its top.
    final double over = 7 - glyph.ascent;
    bool inked(int x, int y) => x < across && y < down && _sheet.rgba[((top + y) * _sheet.width + left + x) * 4 + 3] != 0;
    final List<Ink> done = <Ink>[];
    Map<(int, int), int> open = <(int, int), int>{};
    for (int y = 0; y <= down; y++) {
      final Map<(int, int), int> next = <(int, int), int>{};
      int? start;
      for (int x = 0; x <= across; x++) {
        if (inked(x, y)) {
          start ??= x;
        } else if (start != null) {
          next[(start, x)] = open.remove((start, x)) ?? y;
          start = null;
        }
      }
      for (final MapEntry<(int, int), int>(key: (int from, int to), value: int row) in open.entries) {
        done.add((x: from * scale, y: row * scale + over, width: (to - from) * scale, height: (y - row) * scale));
      }
      open = next;
    }
    return done;
  }

  double widthOf(McTextRun run) {
    double width = 0;
    for (final int rune in run.text.runes) {
      width += of(rune).advanceOf(run.bold);
    }
    return width;
  }

  /// In whole pixels, as the client measures.
  int width(List<McTextRun> line) => line.fold(0.0, (double sum, McTextRun run) => sum + widthOf(run)).ceil();
}
