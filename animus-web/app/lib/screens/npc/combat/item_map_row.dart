import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../logic/gui/gui_json.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show TypedControl;
import '../../../parts/items/item_picker.dart';
import 'combat_form.dart';

/// Weapons that people give an NPC most.
const List<String> commonWeapons = <String>[
  'minecraft:wooden_sword',
  'minecraft:stone_sword',
  'minecraft:iron_sword',
  'minecraft:golden_sword',
  'minecraft:diamond_sword',
  'minecraft:netherite_sword',
  'minecraft:iron_axe',
  'minecraft:diamond_axe',
  'minecraft:netherite_axe',
  'minecraft:trident',
  'minecraft:mace',
  'minecraft:bow',
  'minecraft:crossbow',
  'minecraft:stick',
];

/// A map from held items to something, as lines with the item first.
class ItemMapRow extends StatelessWidget implements SettingPlace {
  const ItemMapRow(this.form, this.place, {required this.addLabel, required this.blank, required this.second, required this.max, this.between, super.key});

  final ModuleForm form;
  final String place, addLabel;

  /// What a new line starts with.
  final Object blank;

  /// The control for the value of the line of [item], or null for one that
  /// it cannot show.
  final Widget? Function(int index, String item, Object? value, ValueChanged<Object?> onChanged) second;
  final int max;

  /// Words between the item and its value.
  final String? between;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(6), rowGap: Length.px(4), grow: 1, minWidth: Length.zero);
  static const BoxStyle _outer = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _pick = BoxStyle(grow: 1, shrink: 1, basis: Length.px(150), minWidth: Length.zero);
  static const BoxStyle _start = BoxStyle(display: BoxDisplay.flex);

  JsonMap get _latest => asMap(form.readLatest(place));

  void _write(JsonMap next, String step, {String? coalesce}) => form.write(place, next.isEmpty ? null : next, step, coalesce: coalesce);

  @override
  Widget build(BuildContext context) {
    final Object? raw = form.read(place);
    if (raw != null && raw is! JsonMap) return form.kept(place);
    final JsonMap map = asMap(raw);
    final String label = form.words(place).label;
    final String? fresh = commonWeapons.where((String each) => !map.containsKey(each)).firstOrNull;
    return SettingRow(
      form.file,
      form.at(place),
      label: label,
      tip: form.tip(place),
      wide: true,
      named: false,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        for (final (int index, String item) in map.keys.indexed) _row(context, index, item, map[item]),
        if (map.length < max)
          StyledBox(styles: const <BoxStyle>[
            _start
          ], children: <Widget>[
            if (fresh != null)
              Button(id: id, label: addLabel, icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _add(fresh))
            else
              ItemPicker(id: id, value: null, label: addLabel, adds: true, onChanged: _add),
          ]),
      ]),
    );
  }

  Widget _row(BuildContext context, int index, String item, Object? value) {
    void change(Object? next) => _write(<String, Object?>{..._latest, item: next}, changeStep(form.words(place).label), coalesce: '${form.at(place)}.$index');
    return StyledBox(key: ValueKey<int>(index), semantics: BoxSemantics(role: BoxRole.group, label: '${form.words(place).label} ${index + 1}'), styles: const <BoxStyle>[
      _outer
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[_pick], children: <Widget>[ItemPicker(value: item, label: 'Item ${index + 1}', first: commonWeapons, required: true, onChanged: (String next) => _rename(item, next))]),
        if (between != null) StyledBox.text(between!, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]),
        second(index, item, value, change) ?? StyledBox(styles: const <BoxStyle>[_pick], children: <Widget>[TypedControl(form.file, childPath(form.at(place), item), label: '$item, value')]),
      ]),
      IconButton(
        icon: ArcaneIcon.x(size: IconSize.sm),
        tooltip: 'Remove item ${index + 1}',
        size: ButtonSize.iconSm,
        onPressed: () => _write(<String, Object?>{for (final MapEntry<String, Object?> each in _latest.entries) if (each.key != item) each.key: each.value}, 'remove ${form.words(place).label.toLowerCase()}'),
      ),
    ]);
  }

  /// Whether [item] is in the list, which has each item once.
  bool _taken(String item) {
    if (!_latest.containsKey(item)) return false;
    form.file.editor.toasts.say('That item is in the list already');
    return true;
  }

  void _add(String item) {
    if (!_taken(item)) _write(<String, Object?>{..._latest, item: blank}, addLabel.toLowerCase());
  }

  /// The line stays where it is.
  void _rename(String from, String to) {
    final JsonMap map = _latest;
    if (to.isEmpty || to == from || _taken(to)) return;
    _write(<String, Object?>{for (final MapEntry<String, Object?> each in map.entries) each.key == from ? to : each.key: each.value}, changeStep(form.words(place).label));
  }
}
