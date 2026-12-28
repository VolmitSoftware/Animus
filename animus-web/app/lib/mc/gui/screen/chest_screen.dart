import '../../../logic/gui/gui_layout.dart';
import '../../../logic/gui/gui_text.dart';
import '../../../logic/gui/window_item.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../npc/mc_text.dart';
import 'screen_sheet.dart';
import 'tooltip.dart';

/// The color of the words on a window of the game.
const int windowInk = 0x404040;

/// The places of a window with [columns] by [rows] slots over the inventory
/// of the player, as `ContainerScreen`, `HopperScreen` and `DispenserScreen`
/// have them.
final class WindowShape {
  const WindowShape._(this.columns, this.rows, this.height, this._left, this._top);

  factory WindowShape.of(int columns, int rows) => switch (columns) {
    5 => const WindowShape._(5, 1, 133, 44, 20),
    3 => const WindowShape._(3, 3, 166, 62, 17),
    _ => WindowShape._(9, rows, 114 + rows * 18, 8, 18),
  };

  final int columns, rows, height, _left, _top;

  static const int width = 176;

  /// Slots of the player: three rows, then the nine of the hotbar.
  static const int carried = 36;

  int get slots => columns * rows;

  /// Where the item of slot [index] lies.
  (int, int) slot(int index) => (_left + index % columns * 18, _top + index ~/ columns * 18);

  /// The slot under a place of the window.
  int? slotAt(double x, double y) {
    final int column = ((x - _left + 1) / 18).floor(), row = ((y - _top + 1) / 18).floor();
    return column < 0 || row < 0 || column >= columns || row >= rows ? null : row * columns + column;
  }

  /// Where the item [index] of the player lies, the hotbar last.
  (int, int) own(int index) => (8 + index % 9 * 18, index < 27 ? height - 83 + index ~/ 9 * 18 : height - 25);

  int get wordsY => height - 94;
}

/// What a window can show of the player beside its own slots.
typedef Carried = List<WindowItem?>;

/// Draws [layout] with a spot for each slot. What the player does not see is
/// drawn faintly with [reveals], and not at all without. The words of an item
/// would lie over the slots beside it, so painting goes without: [tells].
void chestScreen(ScreenSheet sheet, ChestLayout layout, {Carried carried = const <WindowItem?>[], bool reveals = true, bool tells = true}) {
  final WindowShape shape = WindowShape.of(layout.width, layout.rows);
  switch (shape.columns) {
    case 5:
      sheet.sprite('container/hopper', 0, 0);
    case 3:
      sheet.sprite('container/dispenser', 0, 0);
    default:
      final int upper = shape.rows * 18 + 17;
      sheet
        ..sprite('container/generic_54', 0, 0, height: upper)
        ..sprite('container/generic_54', 0, upper, top: 126);
  }
  final List<McTextRun> title = guiSectionRuns(layout.shownTitle, defaultColor: windowInk);
  sheet
    ..words(title, shape.columns == 3 ? (WindowShape.width - sheet.font.width(title)) ~/ 2 : 8, 6, shadow: false)
    ..words(const <McTextRun>[McTextRun('Inventory', color: windowInk)], 8, shape.wordsY, shadow: false);
  WindowItem? pointed;
  for (final ChestCell cell in layout.cells) {
    final (int x, int y) = shape.slot(cell.slot);
    final bool shown = reveals || !cell.hidden;
    final WindowItem? item = shown ? cell.item : null;
    final bool over = slotScreen(sheet, item, x, y, alpha: cell.hidden ? .45 : 1);
    if (over) pointed = item;
    sheet.spots.add(ScreenSpot(cell.slot, x - 1, y - 1, 18, 18, slotWords(cell)));
  }
  pointed = carriedScreen(sheet, carried, shape.own) ?? pointed;
  if (tells && pointed != null) itemTooltip(sheet, pointed);
}

/// The slots of the player. Answers the item under the pointer.
WindowItem? carriedScreen(ScreenSheet sheet, Carried carried, (int, int) Function(int index) place) {
  WindowItem? pointed;
  for (int index = 0; index < WindowShape.carried; index++) {
    final (int x, int y) = place(index);
    final WindowItem? item = index < carried.length ? carried[index] : null;
    if (slotScreen(sheet, item, x, y)) pointed = item;
  }
  return pointed;
}

/// One slot with the light of the pointer. Answers whether the pointer is on
/// it.
bool slotScreen(ScreenSheet sheet, WindowItem? item, int x, int y, {double alpha = 1}) {
  final bool over = sheet.hovers(x - 1, y - 1, 18, 18);
  void light(String part) {
    if (over) sheet.sprite('container/slot_highlight_$part', x - 4, y - 4, width: 24, height: 24);
  }

  light('back');
  if (item != null) {
    sheet.item(
      ScreenItem.of(item.id, components: item.components, head: item.head),
      x,
      y,
      count: item.count,
      alpha: alpha,
    );
  }
  light('front');
  return over;
}

/// What a slot says to a screen reader: its number, what lies in it and what
/// it says.
String slotWords(ChestCell cell) {
  final WindowItem? item = cell.item;
  return '${slotLabel(cell.slot)}, ${item == null ? 'empty' : itemWords(item)}';
}

String itemWords(WindowItem item) {
  final String name = plainWords(item.name ?? ''), lore = item.lore.map(plainWords).where((String line) => line.isNotEmpty).join('. ');
  return '${name.isEmpty ? idName(item.id) : name}${item.count > 1 ? ', ${item.count}' : ''}${lore.isEmpty ? '' : '. $lore'}';
}

/// A coloured text without its codes.
String plainWords(String coloured) => guiSectionRuns(coloured).map((McTextRun run) => run.text).join().trim();
