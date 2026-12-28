import 'dart:math' as math;

import '../../../logic/gui/gui_text.dart';
import '../../../logic/gui/window_item.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../npc/mc_text.dart';
import 'screen_font.dart';
import 'screen_sheet.dart';

/// Lore without a color of its own.
const int loreInk = 0xAA00AA;

/// What the game writes beside the pointer over [item].
List<List<McTextRun>> itemLines(WindowItem item) => <List<McTextRun>>[
  if (item.name case final String name) guiSectionRuns(name, item: true) else <McTextRun>[McTextRun(idName(item.id))],
  for (final String line in item.lore) guiSectionRuns(line, defaultColor: loreInk, item: true),
];

void itemTooltip(ScreenSheet sheet, WindowItem item) => tooltip(sheet, itemLines(item));

/// Lays [lines] beside the pointer, as `DefaultTooltipPositioner` does: to its
/// left where the right has no room, and never under the lower edge.
void tooltip(ScreenSheet sheet, List<List<McTextRun>> lines) {
  if (sheet.pointer case (final double atX, final double atY) when lines.any((List<McTextRun> line) => line.isNotEmpty)) {
    final int width = lines.map(sheet.font.width).reduce(math.max);
    final int height = lines.length == 1 ? ScreenFont.letterHeight : lines.length * ScreenFont.lineHeight;
    int x = atX.floor() + 12, y = atY.floor() - 12;
    if (x + width > sheet.right) x = math.max(x - 24 - width, sheet.left + 4);
    y = math.max(math.min(y, sheet.bottom - height - 3), sheet.top + 4);
    sheet.tip = (left: x - 3, top: y - 3, right: x + width + 3, bottom: y + height + 3);
    for (final String part in const <String>['tooltip/background', 'tooltip/frame']) {
      sheet.sprite(part, x - 12, y - 12, width: width + 24, height: height + 24);
    }
    for (final (int index, List<McTextRun> line) in lines.indexed) {
      sheet.words(line, x, y);
      y += ScreenFont.lineHeight + (index == 0 ? 2 : 0);
    }
  }
}
