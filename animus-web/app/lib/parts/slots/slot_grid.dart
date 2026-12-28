import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/npc/item_slots.dart';
import '../../mc/npc/npc_look.dart' show NpcItem;
import '../form/number_field.dart';
import '../items/give_components.dart';
import '../items/item_icon.dart';
import '../items/item_picker.dart';

/// One slot of a [SlotGrid].
final class SlotCell {
  const SlotCell(this.id, this.name, {required this.column, required this.row, this.item, this.placeholder, this.first = const <String>[], this.problem, this.warning, this.from});

  /// What the callbacks get back, such as `head` or `slots.12`.
  final String id;

  /// What a person calls it, such as `Head`.
  final String name;

  /// Where it stands in the grid, from zero.
  final int column, row;

  /// With `id`, `count` and `components`, or null for an empty slot.
  final JsonMap? item;

  /// Drawn faintly while it is empty, such as the outline of a helmet.
  final String? placeholder;

  /// Items that fit here best.
  final List<String> first;
  final String? problem, warning;

  /// Who gives the item when it is not the file itself, such as a trait
  /// group. It can be replaced then and not taken out.
  final String? from;

  bool get _canEmpty => item != null && from == null;
}

/// Slots as the game draws them, for what an NPC wears, holds and stores, and
/// what hiring one costs.
///
/// A press on a slot opens its row under the grid. Items change places by a
/// drag or with Alt and the arrow keys, and go with Delete or a right press.
class SlotGrid extends StatefulWidget {
  const SlotGrid({required this.label, required this.cells, required this.onPut, required this.onMove, this.selected, this.onSelected, this.rowIdOf, super.key});

  final String label;
  final List<SlotCell> cells;

  /// Puts an item into a slot; null takes it out.
  final void Function(String id, JsonMap? item) onPut;

  /// The items of two slots change places.
  final void Function(String from, String to) onMove;

  /// The slot whose row is open. The grid picks one itself without
  /// [onSelected], and then a new value here opens another one.
  final String? selected;
  final ValueChanged<String?>? onSelected;

  /// The id of the open row on the page, where a problem leads to.
  final String Function(String id)? rowIdOf;

  @override
  State<SlotGrid> createState() => _SlotGridState();
}

class _SlotGridState extends State<SlotGrid> {
  static int _made = 0;
  late final String _box = 'slots-${_made++}';
  late String? _picked = widget.selected;

  /// The slot that the arrow keys are at.
  String? _at;
  String? _from, _over;

  @override
  void didUpdateWidget(SlotGrid oldWidget) {
    if (widget.onSelected == null && widget.selected != null && widget.selected != oldWidget.selected) _picked = widget.selected;
  }

  String? get _selected => widget.onSelected == null ? _picked : widget.selected;

  void _select(String? id) {
    if (widget.onSelected case final ValueChanged<String?> tell) {
      tell(id);
    } else {
      setState(() => _picked = id);
    }
  }

  String _slotId(String id) => '$_box-$id';

  SlotCell? _cell(String? id) => id == null ? null : widget.cells.where((SlotCell each) => each.id == id).firstOrNull;

  int? _step(String id, KeyPress press) {
    final (int, int)? way = switch (press.key) {
      BoxKey.arrowLeft => (-1, 0),
      BoxKey.arrowRight => (1, 0),
      BoxKey.arrowUp => (0, -1),
      BoxKey.arrowDown => (0, 1),
      _ => null,
    };
    if (way == null) return null;
    return gridNeighbor(<(int, int)>[for (final SlotCell each in widget.cells) (each.column, each.row)], widget.cells.indexWhere((SlotCell each) => each.id == id), way.$1, way.$2);
  }

  bool _key(SlotCell cell, KeyPress press) {
    // The menu key would count as the right press that empties a slot.
    if (press.key == BoxKey.contextMenu) return true;
    if (press.key == BoxKey.delete || press.key == BoxKey.backspace) {
      if (cell._canEmpty) {
        widget.onPut(cell.id, null);
      } else if (cell.item != null) {
        // Its row says who gives the item.
        _select(cell.id);
      }
      return true;
    }
    final int? next = _step(cell.id, press);
    if (next == null) return press.key == BoxKey.arrowUp || press.key == BoxKey.arrowDown;
    final String to = widget.cells[next].id;
    if (press.alt && cell._canEmpty) {
      widget.onMove(cell.id, to);
      if (_selected == cell.id) _select(to);
    }
    PageWindow.of(context).focus(_slotId(to));
    return true;
  }

  BoxDrag _drag(SlotCell cell) => BoxDrag(
        onMove: (PointerSpot spot) {
          // A finger scrolls the page.
          if (!spot.drags || spot.touch) return;
          final String? over = _under(spot);
          if (_from == cell.id && over == _over) return;
          setState(() {
            _from = cell.id;
            _over = over;
          });
        },
        onRelease: (PointerSpot? spot) {
          final String? from = _from, over = _over;
          if (from == null) return;
          setState(() => _from = _over = null);
          if (spot == null || over == null || over == from) return;
          widget.onMove(from, over);
          if (_selected == from) _select(over);
        },
      );

  String? _under(PointerSpot spot) {
    final PageWindow window = PageWindow.of(context);
    for (final SlotCell each in widget.cells) {
      final BoxArea? area = window.areaOf(_slotId(each.id));
      if (area != null && spot.x >= area.left && spot.x < area.right && spot.y >= area.top && spot.y < area.bottom) return each.id;
    }
    return null;
  }

  static const double _size = 40;
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
  static const BoxStyle _pad = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)));
  static const BoxStyle _slot = BoxStyle(
    position: BoxPosition.relative,
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    aspectRatio: 1,
    minWidth: Length.zero,
    corners: BoxCorners.all(Length.px(4)),
    cursor: BoxCursor.pointer,
  );
  static const BoxStyle _faint = BoxStyle(opacity: .28, display: BoxDisplay.flex);
  static const BoxStyle _held = BoxStyle(opacity: .4);
  static const BoxStyle _amount = BoxStyle(position: BoxPosition.absolute, right: Length.px(3), bottom: Length.px(1), fontSize: Length.px(11), weight: 600, leading: 1.2, catchesPointer: false);
  static const BoxStyle _wrong = BoxStyle(position: BoxPosition.absolute, top: Length.px(3), right: Length.px(3), catchesPointer: false);

  static final Map<int, BoxStyle> _grids = <int, BoxStyle>{};

  /// As wide as the slots need, and narrower ones where the page is.
  static BoxStyle _gridOf(int columns) => _grids[columns] ??= BoxStyle(
        display: BoxDisplay.grid,
        columns: List<Track>.filled(columns, const Track.between(Length.zero, Length.px(44))),
        columnGap: const Length.px(4),
        rowGap: const Length.px(4),
        maxWidth: Length.px(columns * (_size + 4)),
        on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(maxWidth: Length.px(columns * 48)))],
      );

  @override
  Widget build(BuildContext context) {
    final List<SlotCell> cells = widget.cells;
    if (cells.isEmpty) return const StyledBox();
    final WorkColors c = WorkColors.of(context);
    final int columns = cells.fold(0, (int most, SlotCell each) => each.column >= most ? each.column + 1 : most);
    final SlotCell? open = _cell(_selected);
    final String entry = (_cell(_at) ?? open ?? cells.first).id;
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _pad
      ], children: <Widget>[
        StyledBox(
          semantics: BoxSemantics(role: BoxRole.group, label: widget.label),
          styles: <BoxStyle>[_gridOf(columns)],
          children: <Widget>[for (final SlotCell each in cells) _draw(c, each, entry: entry == each.id)],
        ),
      ]),
      if (open != null) _SlotRow(open, id: widget.rowIdOf?.call(open.id), onPut: (JsonMap? item) => widget.onPut(open.id, item)),
    ]);
  }

  Widget _draw(WorkColors c, SlotCell cell, {required bool entry}) {
    final JsonMap? item = cell.item;
    final String? kind = asString(item?['id']);
    final int count = item == null ? 0 : itemCount(item);
    final bool on = _selected == cell.id, target = _over == cell.id && _from != cell.id;
    return StyledBox(
      key: ValueKey<String>(cell.id),
      id: _slotId(cell.id),
      tag: BoxTag.button,
      title: <String>[cell.name, if (kind != null) idName(kind)].join(', '),
      tabIndex: entry ? 0 : -1,
      semantics: BoxSemantics(label: <String>[cell.name, kind == null ? 'empty' : idName(kind), if (count > 1) '$count', ?cell.problem, ?cell.warning].join(', '), pressed: on),
      onTap: () => _select(on ? null : cell.id),
      onFocus: (bool inside) {
        if (inside && _at != cell.id) setState(() => _at = cell.id);
      },
      onKey: (KeyPress press) => _key(cell, press),
      onMenu: (PointerSpot spot) {
        if (cell._canEmpty && !spot.touch) widget.onPut(cell.id, null);
      },
      drag: cell._canEmpty ? _drag(cell) : null,
      styles: <BoxStyle>[
        _slot,
        if (_from == cell.id) _held,
        BoxStyle(
          column: GridSpan.at(cell.column + 1),
          row: GridSpan.at(cell.row + 1),
          background: target ? c.selected : c.inset,
          border: BoxLines.all(BoxLine(1, on || target ? c.accent : c.border)),
          color: c.ink,
          on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: 1)), BoxOn(BoxWhen.hovered, BoxStyle(border: BoxLines.all(BoxLine(1, on || target ? c.accent : c.muted))))],
        ),
      ],
      children: <Widget>[
        if (kind != null)
          _icon(kind, item!)
        else if (cell.placeholder case final String shape)
          StyledBox(styles: const <BoxStyle>[_faint], children: <Widget>[ItemIcon(shape, size: 24)]),
        if (count > 1) StyledBox.text('$count', tag: BoxTag.span, styles: const <BoxStyle>[_amount]),
        if (cell.problem ?? cell.warning case final String wrong) StyledBox(styles: const <BoxStyle>[_wrong], children: <Widget>[WorkMark(wrong, tone: cell.problem == null ? WorkTone.warning : WorkTone.problem)]),
      ],
    );
  }
}

/// An item as its components make it look. The model of a resource pack is not
/// known here, so the item itself shows in its place.
ItemIcon _icon(String id, JsonMap item) {
  final NpcItem? look = NpcItem.parse(item);
  if (look == null) return ItemIcon(id, size: 28);
  final String model = look.modelKey.contains(':') ? look.modelKey : 'minecraft:${look.modelKey}';
  return ItemIcon(model, or: <String>[if (model != look.id) look.id], glint: look.glint, dye: look.dyedColor, size: 28);
}

/// What lies in the slot that is open.
class _SlotRow extends StatelessWidget {
  const _SlotRow(this.cell, {required this.onPut, this.id});

  final SlotCell cell;
  final String? id;
  final ValueChanged<JsonMap?> onPut;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _pick = BoxStyle(grow: 1, shrink: 1, basis: Length.px(160), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<(bool,)>(
        read: (Editor editor) => (editor.advanced,),
        // The callbacks are new on every build, so nothing here may be kept.
        also: this,
        builder: (BuildContext context, Editor editor, (bool,) now) {
          final JsonMap? item = cell.item;
          final String? control = id == null ? null : '$id-field';
          return WorkProperties(children: <Widget>[
            WorkProperty(
              id: id,
              controlId: control,
              label: cell.name,
              problem: cell.problem,
              warning: cell.problem == null ? cell.warning : null,
              note: cell.from == null ? null : 'Taken from ${cell.from}',
              tools: <Widget>[
                if (cell._canEmpty) IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Empty ${cell.name.toLowerCase()}', size: ButtonSize.iconSm, onPressed: () => onPut(null)),
              ],
              control: FaultsBelow(
                child: StyledBox(styles: const <BoxStyle>[
                  _line
                ], children: <Widget>[
                  StyledBox(styles: const <BoxStyle>[
                    _pick
                  ], children: <Widget>[
                    ItemPicker(id: control, value: asString(item?['id']), label: 'Change ${cell.name}', first: cell.first, required: true, onChanged: (String next) => onPut(next.isEmpty ? null : <String, Object?>{...?item, 'id': next})),
                  ]),
                  if (item != null)
                    NumberField(
                      label: '${cell.name}, amount',
                      value: itemCount(item).toDouble(),
                      min: 1,
                      max: maxStack.toDouble(),
                      whole: true,
                      required: true,
                      width: 92,
                      onChanged: (double? count) {
                        if (count != null) onPut(withCount(item, count.toInt()));
                      },
                    ),
                ]),
              ),
            ),
            if (item != null && now.$1)
              WorkProperty(
                label: 'Components',
                tip: GiveComponents.tip,
                control: GiveComponents(
                  label: '${cell.name}, components',
                  value: item['components'],
                  onChanged: (String? next) => onPut(<String, Object?>{
                    for (final MapEntry<String, Object?> each in item.entries)
                      if (each.key != 'components') each.key: each.value,
                    'components': ?next,
                  }),
                ),
              ),
          ]);
        },
      );
}
