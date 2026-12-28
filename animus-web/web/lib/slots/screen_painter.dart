import 'dart:js_interop';
import 'dart:math' as math;

import 'package:animus_editor/mc/gui/screen/screen_art.dart';
import 'package:animus_editor/mc/gui/screen/screen_font.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/mc/npc/mc_text.dart';
import 'package:web/web.dart' as web;

/// Paints the marks of a window. One pixel of the game is [step] pixels of the
/// canvas, and every edge lies on one of those.
final class ScreenPainter {
  ScreenPainter(this._ink, {required this.art, required this.sheet, required this.step, required this.left, required this.top, required this.item});

  final web.CanvasRenderingContext2D _ink;
  final ScreenArt art;
  final web.HTMLCanvasElement sheet;
  final int step;

  /// The corner of the window on the canvas.
  final int left, top;

  /// The picture of an item, [side] pixels wide, or null until it is drawn.
  final web.HTMLCanvasElement? Function(ScreenItem item, int side) item;

  void paint(List<ScreenMark> marks) {
    _ink.imageSmoothingEnabled = false;
    for (final ScreenMark mark in marks) {
      switch (mark) {
        case FillMark():
          _plate(mark);
        case SpriteMark():
          _sprite(mark);
        case ItemMark():
          final web.HTMLCanvasElement? picture = item(mark.item, 16 * step);
          if (picture == null) continue;
          _ink
            ..globalAlpha = mark.alpha
            ..drawImage(picture, left + mark.x * step, top + mark.y * step)
            ..globalAlpha = 1;
        case WordsMark():
          _words(mark);
        case CropMark():
          _ink
            ..save()
            ..beginPath()
            ..rect(left + mark.x * step, top + mark.y * step, mark.width * step, mark.height * step)
            ..clip();
        case CropEnd():
          _ink.restore();
      }
    }
  }

  static String _color(int argb) => '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0')}${(argb >>> 24).toRadixString(16).padLeft(2, '0')}';

  void _plate(FillMark mark) {
    final int x = left + mark.x * step, y = top + mark.y * step;
    if (mark.below case final int below) {
      _ink.fillStyle = _ink.createLinearGradient(0, y, 0, y + mark.height * step)
        ..addColorStop(0, _color(mark.color))
        ..addColorStop(1, _color(below));
    } else {
      _ink.fillStyle = _color(mark.color).toJS;
    }
    _ink.fillRect(x, y, mark.width * step, mark.height * step);
  }

  void _sprite(SpriteMark mark) {
    final ScreenSprite? sprite = art.sprites[mark.sprite];
    if (sprite == null) return;
    final List<Patch> patches = sprite.border == null
        ? <Patch>[
            sprite.part(
              0,
              mark.top,
              math.min(mark.width ?? sprite.width, sprite.width),
              math.min(mark.height ?? sprite.height, sprite.height - mark.top),
              0,
              0,
            ),
          ]
        : sprite.grown(mark.width ?? sprite.width, mark.height ?? sprite.height);
    _ink.globalAlpha = mark.alpha;
    for (final Patch patch in patches) {
      _ink.drawImage(
        sheet,
        patch.fromX,
        patch.fromY,
        patch.fromWidth,
        patch.fromHeight,
        left + (mark.x + patch.x) * step,
        top + (mark.y + patch.y) * step,
        patch.width * step,
        patch.height * step,
      );
    }
    _ink.globalAlpha = 1;
  }

  void _words(WordsMark mark) {
    _ink.globalAlpha = mark.alpha;
    if (mark.shadow) _stroke(mark, shadow: true);
    _stroke(mark, shadow: false);
    _ink.globalAlpha = 1;
  }

  void _stroke(WordsMark mark, {required bool shadow}) {
    double x = 0;
    int roll = mark.tick * 31 + 7;
    void bar(double fromX, double fromY, double width, double height) {
      final double unit = mark.scale * step;
      final int x0 = (left + mark.x * step + fromX * unit).round(), y0 = (top + mark.y * step + fromY * unit).round();
      final int x1 = (left + mark.x * step + (fromX + width) * unit).round(), y1 = (top + mark.y * step + (fromY + height) * unit).round();
      _ink.fillRect(x0, y0, math.max(1, x1 - x0), math.max(1, y1 - y0));
    }

    for (final (int index, McTextRun run) in mark.runs.indexed) {
      final double start = x;
      _ink.fillStyle = _color(0xFF000000 | (shadow ? (run.color & 0xFCFCFC) >> 2 : run.color)).toJS;
      for (final int rune in run.text.runes) {
        ScreenLetter letter = art.font.of(rune);
        if (run.obfuscated) {
          roll = roll * 1103515245 + 12345 & 0x7FFFFFFF;
          letter = art.font.scrambled(rune, roll >> 8);
        }
        final double down = shadow ? letter.boldBy : 0;
        for (double at = x + down; at <= x + down + (run.bold ? letter.boldBy : 0); at += letter.boldBy) {
          if (letter.written case final String written) {
            _written(mark, written, at, down, italic: run.italic);
            continue;
          }
          for (final Ink ink in letter.ink) {
            if (!run.italic) {
              bar(at + ink.x, down + ink.y, ink.width, ink.height);
              continue;
            }
            // The client leans the cell: a pixel to the right at its top, one
            // to the left at its foot.
            for (double row = 0; row < ink.height; row++) {
              bar(at + ink.x + 1 - .25 * (ink.y + row), down + ink.y + row, ink.width, math.min(1, ink.height - row));
            }
          }
        }
        x += letter.advanceOf(run.bold);
      }
      final double down = shadow ? 1 : 0, from = index == 0 ? 1 : 0;
      if (run.strikethrough) bar(start - from + down, 3.5 + down, x - start + from, 1);
      if (run.underlined) bar(start - from + down, 8 + down, x - start + from, 1);
    }
  }

  /// A letter that the game has in Unifont only.
  void _written(WordsMark mark, String letter, double x, double y, {required bool italic}) {
    final double unit = mark.scale * step;
    _ink
      ..font = '${italic ? 'italic ' : ''}${8 * unit}px ui-monospace, monospace'
      ..textBaseline = 'alphabetic'
      ..fillText(letter, left + mark.x * step + x * unit, top + mark.y * step + (y + 7) * unit);
  }
}
