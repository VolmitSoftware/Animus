import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import 'number_field.dart';
import 'setting_row.dart';

/// The names of the three numbers of a place.
const List<String> xyz = <String>['X', 'Y', 'Z'];

final RegExp _between = RegExp(r'[\s,;/]+');

/// The numbers in [text] when it holds exactly [count] of them, such as
/// `12 64 -8`, `12, 64, -8` or what `/tp` takes.
List<double>? numbersIn(String text, int count) {
  final List<double> found = <double>[
    for (final String part in text.trim().split(_between))
      if (WorkNumber.read(part) case final double value) value,
  ];
  return found.length == count ? found : null;
}

/// A few numbers that belong together in one row, such as X, Y and Z. Pasting
/// all of them into one field fills each.
class VectorField extends StatelessWidget {
  const VectorField({
    required this.values,
    required this.onChanged,
    required this.label,
    this.names = xyz,
    this.id,
    this.step = 1,
    this.min,
    this.max,
    this.whole = false,
    this.required = true,
    this.disabled = false,
    this.placeholders,
    this.settles,
    super.key,
  });

  /// One for each name; null is not set.
  final List<double?> values;
  final ValueChanged<List<double?>> onChanged;
  final String label;
  final List<String> names;
  final String? id;
  final double step;
  final double? min, max;
  final bool whole, required, disabled;
  final List<String>? placeholders;

  /// See [NumberField.settles].
  final double Function(double typed)? settles;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(6), rowGap: Length.px(4), minWidth: Length.zero);

  /// Wide enough for a place far out, such as -12345.68.
  static const BoxStyle _each = BoxStyle(grow: 1, shrink: 1, basis: Length.px(92), minWidth: Length.px(92), maxWidth: Length.px(150));

  @override
  Widget build(BuildContext context) => StyledBox(
        styles: const <BoxStyle>[_row],
        children: <Widget>[for (int at = 0; at < names.length; at++) _number(at)],
      );

  Widget _number(int at) => StyledBox(key: ValueKey<String>(names[at]), styles: const <BoxStyle>[
        _each
      ], children: <Widget>[
        NumberField(
          id: at == 0 ? id : null,
          label: '$label ${names[at]}',
          letter: names[at],
          value: values[at],
          min: min,
          max: max,
          step: step,
          whole: whole,
          required: required,
          placeholder: placeholders?[at],
          disabled: disabled,
          settles: settles,
          onPaste: names.length < 2 ? null : _paste,
          onChanged: (double? next) => _send(at, next),
        ),
      ]);

  void _send(int at, double? next) => onChanged(<double?>[for (final (int index, double? value) in values.indexed) index == at ? next : value]);

  bool _paste(String text) {
    final List<double>? all = numbersIn(text, names.length);
    if (all == null) return false;
    onChanged(all);
    return true;
  }
}

/// A [SettingRow] for an object with a few numbers, such as `{x, y, z}`.
class VectorRow extends StatelessWidget implements SettingPlace {
  const VectorRow(
    this.file,
    this.path, {
    this.keys = const <String>['x', 'y', 'z'],
    this.names = xyz,
    this.label,
    this.tip,
    this.step = 1,
    this.min,
    this.max,
    this.whole = false,
    this.required = true,
    this.standards,
    this.tools = const <Widget>[],
    this.note,
    super.key,
  });

  final FileContext file;
  final String path;
  final List<String> keys, names;
  final String? label, tip;
  final double step;
  final double? min, max;
  final bool whole, required;

  /// What counts for a number that is not set.
  final List<double>? standards;
  final List<Widget> tools;
  final String? note;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final String name = label ?? file.entry(path)?.label ?? path;
    final JsonMap value = asMap(file.at(path));
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      tools: tools,
      note: note,
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: name,
        names: names,
        values: <double?>[for (final String key in keys) asDouble(value[key])],
        step: step,
        min: min,
        max: max,
        whole: whole,
        required: required,
        placeholders: standards == null ? null : <String>[for (final double each in standards!) WorkNumber.write(each)],
        onChanged: (List<double?> next) => file.edit(
          path,
          <String, Object?>{
            ...asMap(file.latest.at(path)),
            for (final (int at, String key) in keys.indexed)
              if (next[at] case final double number) key: jsonNumber(number),
          }..removeWhere((String key, Object? _) => keys.contains(key) && next[keys.indexOf(key)] == null),
          step: changeStep(name),
          coalesce: path,
        ),
      ),
    );
  }
}
