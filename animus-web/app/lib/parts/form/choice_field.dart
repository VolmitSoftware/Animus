import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/file/file_editor.dart';
import '../../logic/diagnostic_text.dart';
import '../pick/pick_field.dart';
import 'setting_row.dart';

/// Up to this many values stand side by side.
const int _beside = 3;

/// Up to this many are a plain select, and more of them get a search.
const int _plain = 12;

/// One of a few values. By their number it is a row of buttons, a select or a
/// list with a search.
class ChoiceField<T extends Object> extends StatelessWidget {
  const ChoiceField({
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    this.id,
    this.placeholder = 'Choose',
    this.disabled = false,
    this.beside,
    super.key,
  });

  final List<Pick<T>> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final String label;
  final String? id;
  final String placeholder;
  final bool disabled;

  /// Whether the values stand side by side. By itself up to three do.
  final bool? beside;

  @override
  Widget build(BuildContext context) {
    if (beside ?? options.length <= _beside) {
      return WorkChoice<T>(
        id: id,
        label: label,
        value: value,
        disabled: disabled,
        options: <WorkOption<T>>[for (final Pick<T> each in options) WorkOption<T>(each.value, each.name, disabled: each.disabled)],
        onChanged: onChanged,
      );
    }
    final int at = options.indexWhere((Pick<T> each) => each.value == value);
    final String? unset = at >= 0 && options[at].unset ? options[at].name : null;
    if (options.length <= _plain && options.every((Pick<T> each) => each.note == null && each.group == null && each.leading == null)) {
      return ArcaneSelect(
        id: id,
        ariaLabel: label,
        fullWidth: true,
        disabled: disabled,
        placeholder: unset ?? (value == null ? placeholder : (at < 0 ? '$value' : null)),
        value: at < 0 || unset != null ? null : '$at',
        options: <ArcaneSelectOption>[for (final (int index, Pick<T> each) in options.indexed) ArcaneSelectOption(label: each.name, value: '$index', disabled: each.disabled)],
        onChanged: (String next) => onChanged(options[int.parse(next)].value),
      );
    }
    return PickField<T>(
      id: id,
      label: label,
      picks: () => options,
      value: value,
      shown: unset != null ? null : (at < 0 ? (value == null ? null : '$value') : options[at].name),
      placeholder: unset ?? placeholder,
      disabled: disabled,
      onPicked: onChanged,
    );
  }
}

/// A [SettingRow] with one of a few values.
class ChoiceRow<T extends Object> extends StatelessWidget implements SettingPlace {
  const ChoiceRow(
    this.file,
    this.path, {
    required this.options,
    this.label,
    this.tip,
    this.docs,
    this.standard,
    this.keepsStandard = false,
    this.placeholder = 'Choose',
    this.beside,
    this.disabled = false,
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.from,
    this.inherited,
    this.changed = false,
    this.step,
    this.onChanged,
    super.key,
  });

  final FileContext file;
  final String path;
  final List<Pick<T>> options;
  final String? label, tip;
  final DocLink? docs;

  /// What counts while the file has nothing.
  final T? standard;

  /// Writes the standard as well. Otherwise it is removed from the file.
  final bool keepsStandard;
  final String placeholder;
  final bool? beside;
  final bool disabled;
  final List<Widget> tools;
  final String? note, warning;
  final String? from;
  final Object? inherited;
  final bool changed;
  final String? step;

  /// Writes the choice in another way than as the value at [path].
  final ValueChanged<T>? onChanged;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final Object? stored = file.at(path);
    final Object? value = stored ?? inherited ?? standard;
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      tools: tools,
      note: note,
      warning: warning,
      changed: changed,
      from: stored == null ? from : null,
      onSetHere: () => file.edit(path, value, step: step ?? changeStep(name)),
      control: (String id) => ChoiceField<T>(
        id: id,
        label: name,
        options: options,
        value: value is T ? value : null,
        placeholder: value == null || value is T ? placeholder : '$value',
        beside: beside,
        disabled: disabled || (stored == null && from != null),
        onChanged: onChanged ?? (T next) => file.edit(path, next == standard && !keepsStandard && from == null ? null : next, step: step ?? changeStep(name)),
      ),
    );
  }
}
