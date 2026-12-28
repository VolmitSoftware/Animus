import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/gui/gui_layout.dart';
import '../../mc/gui/screen/chest_screen.dart';
import '../../mc/gui/screen/screen_sheet.dart';
import 'game_window.dart';

/// Fills slots under a pressed pointer, and with Enter or Space.
final class SlotBrush {
  const SlotBrush({required this.onPaint, required this.onEnd});

  final ValueChanged<int> onPaint;

  /// The pointer was let go.
  final VoidCallback onEnd;
}

/// A chest, a hopper or a dispenser with the slots of [layout] over the
/// inventory of the player.
class ChestWindow extends StatefulWidget {
  const ChestWindow({
    required this.id,
    required this.layout,
    required this.label,
    this.carried = const <Never>[],
    this.selected,
    this.onSlot,
    this.onPress,
    this.brush,
    this.onDelete,
    this.showsMask = false,
    this.plays = false,
    this.rests,
    this.share = .6,
    this.fills = false,
    this.behind,
    super.key,
  });

  /// Of the window on the page. A slot has `<id>-<slot>`.
  final String id;
  final ChestLayout layout;
  final String label;

  /// What the player carries, the hotbar last.
  final Carried carried;
  final int? selected;

  /// Hears which slot was pressed. Null leaves a window to look at.
  final ValueChanged<int>? onSlot;

  /// Hears how it was pressed as well.
  final void Function(int slot, SpotPress how)? onPress;
  final SlotBrush? brush;

  /// Hears that the Delete key was pressed on a slot.
  final ValueChanged<int>? onDelete;

  /// Draws the letter of the mask over each slot.
  final bool showsMask;

  /// The window is used and not edited: it shows only what a player sees.
  final bool plays;

  /// The slot whose words show while no pointer is on the window.
  final int? rests;
  final double share;
  final bool fills;
  final Widget? behind;

  @override
  State<ChestWindow> createState() => _ChestWindowState();
}

class _ChestWindowState extends State<ChestWindow> {
  int? _painted;

  WindowShape get _shape => WindowShape.of(widget.layout.width, widget.layout.rows);

  void _paint(double x, double y) {
    final int? slot = _shape.slotAt(x, y);
    if (slot == null || slot == _painted) return;
    _painted = slot;
    widget.brush!.onPaint(slot);
  }

  bool _key(Object slot, KeyPress press) {
    final ValueChanged<int>? delete = widget.onDelete;
    if (widget.plays || delete == null || press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
    delete(slot as int);
    return true;
  }

  String? _letter(Object slot) {
    final ChestCell cell = widget.layout.cells[slot as int];
    return widget.showsMask ? cell.maskChar : (cell.source == ChestCellSource.list ? cell.label : null);
  }

  @override
  Widget build(BuildContext context) {
    final SlotBrush? brush = widget.plays ? null : widget.brush;
    final WindowShape shape = _shape;
    final ValueChanged<int>? pressed = widget.onSlot;
    return GameWindow(
      id: widget.id,
      label: '${widget.label}: ${plainWords(widget.layout.shownTitle)}',
      width: WindowShape.width,
      height: shape.height,
      draw: (ScreenSheet sheet) => chestScreen(sheet, widget.layout, carried: widget.carried, reveals: !widget.plays, tells: brush == null),
      selected: brush == null && !widget.plays ? widget.selected : null,
      letterOf: widget.plays ? null : _letter,
      lettersStay: brush != null,
      rests: widget.rests,
      share: widget.share,
      fills: widget.fills,
      behind: widget.behind,
      onKey: _key,
      // The pointer paints with the press; Enter and Space do here.
      onSpot: brush != null
          ? (Object slot) {
              brush.onPaint(slot as int);
              brush.onEnd();
            }
          : (pressed == null ? null : (Object slot) => pressed(slot as int)),
      onPress: switch (widget.onPress) {
        final void Function(int slot, SpotPress how) tell => (Object slot, SpotPress how) => tell(slot as int, how),
        null => null,
      },
      drag: brush == null
          ? null
          : ScreenDrag(
              onPress: (double x, double y) {
                _painted = null;
                _paint(x, y);
              },
              onMove: _paint,
              onEnd: () {
                // Escape has to reach the window after a press as well.
                if (_painted case final int slot) PageWindow.of(context).focus('${widget.id}-$slot', scrolls: false);
                _painted = null;
                brush.onEnd();
              },
            ),
    );
  }
}
