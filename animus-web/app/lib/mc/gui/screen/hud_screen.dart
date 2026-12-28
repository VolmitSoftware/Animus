import 'dart:math' as math;

import '../../npc/mc_text.dart';
import 'hud_state.dart';
import 'screen_sheet.dart';

/// Draws what stands on the screen of a player, as `Hud` and
/// `BossHealthOverlay` place it. The sheet is his whole screen.
void hudScreen(ScreenSheet sheet, HudState state) {
  final int width = sheet.right - sheet.left, height = sheet.bottom - sheet.top;
  final int middle = sheet.left + width ~/ 2, half = sheet.top + height ~/ 2;
  for (final (int index, HudBar bar) in state.bars.indexed) {
    final int y = sheet.top + 12 + index * 19;
    if (index > 0 && y - sheet.top >= height / 3) break;
    _bar(sheet, bar, middle, y);
  }
  if (state.board case final HudBoard board) _board(sheet, board, half);
  void line(HudWords? words, int y, {double scale = 1}) {
    if (words == null) return;
    sheet.words(words.runs, middle - (sheet.font.width(words.runs) * scale) ~/ 2, y, scale: scale, alpha: words.alpha);
  }

  line(state.actionBar, sheet.bottom - 72);
  line(state.title, half - 40, scale: 4);
  line(state.subtitle, half + 10, scale: 2);
}

const int _barWidth = 182;

void _bar(ScreenSheet sheet, HudBar bar, int middle, int y) {
  final int x = middle - _barWidth ~/ 2, filled = bar.progress <= 0 ? 0 : (bar.progress * (_barWidth - 1)).floor() + 1;
  void part(String kind, int width) {
    if (width <= 0) return;
    sheet.sprite('boss_bar/${bar.color}_$kind', x, y, width: width);
    if (bar.notches > 0) sheet.sprite('boss_bar/notched_${bar.notches}_$kind', x, y, width: width);
  }

  part('background', _barWidth);
  part('progress', filled);
  sheet.words(bar.name, middle - sheet.font.width(bar.name) ~/ 2, y - 9);
}

void _board(ScreenSheet sheet, HudBoard board, int half) {
  int score(int index) => board.lines.length - index;
  List<McTextRun> number(int index) => <McTextRun>[McTextRun('${score(index)}', color: 0xFF5555)];
  final int colon = sheet.font.width(const <McTextRun>[McTextRun(': ')]);
  int width = sheet.font.width(board.title);
  for (final (int index, List<McTextRun> line) in board.lines.indexed) {
    width = math.max(width, sheet.font.width(line) + colon + sheet.font.width(number(index)));
  }
  final int rows = board.lines.length, right = sheet.right - 1, left = sheet.right - width - 3;
  final int top = half + rows * 9 ~/ 3 - rows * 9;
  sheet
    ..fill(left - 2, top - 10, right - left + 2, 9, 0x66000000)
    ..fill(left - 2, top - 1, right - left + 2, rows * 9 + 1, 0x4D000000)
    ..words(board.title, left + width ~/ 2 - sheet.font.width(board.title) ~/ 2, top - 9, shadow: false);
  for (final (int index, List<McTextRun> line) in board.lines.indexed) {
    final int y = top + index * 9;
    sheet
      ..words(line, left, y, shadow: false)
      ..words(number(index), right - sheet.font.width(number(index)), y, shadow: false);
  }
}
