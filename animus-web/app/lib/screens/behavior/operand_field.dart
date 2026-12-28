import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_language.dart' show ExpressionScope;
import '../../logic/inspect/behavior_operands.dart';
import '../../logic/inspect/behavior_types.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/words.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/schema_form.dart' show OrderedValues;
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/text/expression_field.dart';
import '../../parts/text/guide_field.dart';
import 'step_scope.dart';

/// Where a value comes from. It is a mark beside a value that is written as
/// it is, and says the source by its name otherwise.
class SourceMenu extends StatelessWidget {
  const SourceMenu({required this.label, required this.sources, required this.picked, required this.onPicked, super.key});

  final String label;

  /// Names such as `A value` and `From a variable`. The first is the value.
  final List<String> sources;
  final int picked;
  final ValueChanged<int> onPicked;

  static String _short(String source) {
    final String word = source.replaceFirst(RegExp(r'^From an? '), '');
    return capital(word);
  }

  @override
  Widget build(BuildContext context) => ArcaneDropdownMenu(
        alignment: DropdownAlignment.right,
        menuLabel: 'Fill $label from',
        trigger: picked == 0
            ? IconButton(icon: ArcaneIcon.variable(size: IconSize.sm), tooltip: 'Fill $label from', size: ButtonSize.iconSm)
            : Button.ghost(label: _short(sources[picked]), semanticLabel: 'Fill $label from, ${_short(sources[picked])}', size: ButtonSize.sm),
        items: <ArcaneMenuItem>[
          for (final (int at, String source) in sources.indexed)
            MenuItemRadio(label: source, group: 'source', value: '$at', selected: at == picked, onChanged: (String next) {
              if (int.parse(next) != picked) onPicked(int.parse(next));
            }),
        ],
      );
}

/// The name of a declared variable at [path], with a way to declare one.
class VariableField extends StatelessWidget {
  const VariableField(this.scope, this.path, {required this.label, required this.names, this.type = 'any', this.fresh, this.id, this.placeholder = 'Pick a variable', this.optional = false, super.key});

  final StepScope scope;
  final String path;
  final String label;

  /// The variables that fit.
  final List<String> names;

  /// What a new one holds, and the name it takes.
  final String type;
  final String? fresh;
  final String? id;
  final String placeholder;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final String? value = asString(scope.file.at(path));
    return PickField<String>(
      id: id,
      label: label,
      value: value,
      shown: value == null || value.isEmpty ? null : value,
      placeholder: placeholder,
      nothing: 'No variables that fit',
      picks: () => <Pick<String>>[
        for (final String name in names) Pick<String>(name, name, detail: variableTypeWords[asString(asMap(scope.variables[name])['type'])] ?? 'Anything'),
      ],
      acts: (String _) => <PickAct>[PickAct('New variable', ArcaneIcon.plus, () => scope.declare(path, type, name: fresh))],
      onPicked: (String next) => scope.file.edit(path, next, step: changeStep(label)),
      onCleared: optional ? () => scope.file.edit(path, null, step: changeStep(label)) : null,
    );
  }
}

/// What an expression gives, when it is known and right.
String? givesNote(String source, ExpressionScope scope) {
  if (source.trim().isEmpty) return null;
  final ValueType type = expressionType(source, scope);
  return type == ValueType.any ? null : 'Gives ${type.words}';
}

/// A setting that is one expression, such as what a While asks.
class ExpressionRow extends StatelessWidget implements SettingPlace {
  const ExpressionRow(this.scope, this.path, {required this.label, this.tip, this.placeholder = 'count < 3', this.tools = const <Widget>[], super.key});

  final StepScope scope;
  final String path, label, placeholder;
  final String? tip;
  final List<Widget> tools;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final FileContext file = scope.file;
    final String text = asString(file.at(path)) ?? '';
    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      tools: tools,
      wide: file.phone,
      note: file.problemsAt(path).isEmpty ? givesNote(text, scope.namesAt(path).scope) : null,
      control: (String id) => ExpressionField(id: id, label: label, value: text, placeholder: placeholder, onChanged: (String next) => file.edit(path, next, step: changeStep(label), coalesce: path)),
    );
  }
}

/// A setting that is a value of [type], or takes it from a variable, an
/// expression or a template.
class OperandRow extends StatelessWidget implements SettingPlace {
  const OperandRow(this.scope, this.path, {required this.label, this.type, this.tip, this.literal, this.tools = const <Widget>[], this.optional = false, super.key});

  final StepScope scope;
  final String path, label;

  /// The type of a variable, or null for any value.
  final String? type;
  final String? tip;

  /// The row for a value written as it is, when the setting has one of its
  /// own. It takes the menu that picks another source.
  final Widget Function(List<Widget> tools)? literal;
  final List<Widget> tools;

  /// Goes out of the file with its last letter.
  final bool optional;

  @override
  Iterable<String> get places => <String>[path];

  FileContext get _file => scope.file;

  void _write(Object? next, {bool typing = false}) => _file.edit(path, next, step: changeStep(label), coalesce: typing ? path : null);

  @override
  Widget build(BuildContext context) {
    final Object? value = _file.at(path);
    final OperandMode mode = operandMode(value, type: type);
    final List<OperandMode> modes = operandModes(type);
    final List<Widget> all = <Widget>[
      SourceMenu(
        label: label,
        sources: <String>[for (final OperandMode each in modes) each.label],
        picked: modes.contains(mode) ? modes.indexOf(mode) : 0,
        onPicked: (int next) {
          final StepScope now = scope.latest;
          _file.whole.expect(path);
          _write(switchOperand(now.file.at(path), modes[next], type: type, variables: compatibleVariables(now.variables, type)));
        },
      ),
      ...tools,
    ];
    switch (mode) {
      case OperandMode.variable:
        final List<String> fit = compatibleVariables(scope.variables, type);
        return SettingRow(_file, path, label: label, tip: tip, tools: all, control: (String id) => VariableField(scope, '$path.variable', id: id, label: label, names: fit, type: type ?? 'any'));
      case OperandMode.expression || OperandMode.template:
        final bool template = mode == OperandMode.template;
        final String text = operandText(value);
        void put(String next) => _write(<String, Object?>{template ? 'template' : 'expression': next}, typing: true);
        return SettingRow(
          _file,
          path,
          label: label,
          tip: tip,
          tools: all,
          wide: _file.phone,
          note: template || _file.problemsAt(path).isNotEmpty ? null : givesNote(text, scope.namesAt(path).scope),
          control: (String id) => template
              ? GuideField(id: id, label: label, value: text, profile: FieldProfile.behaviorTemplate, placeholder: 'Hello {{ player.name }}', onChanged: put)
              : ExpressionField(id: id, label: label, value: text, placeholder: type == 'boolean' ? 'count < 3' : 'count + 1', onChanged: put),
        );
      case OperandMode.literal:
        return literal?.call(all) ?? ValueRow(_file, path, type: type, label: label, tip: tip, tools: all, optional: optional);
    }
  }
}

/// A setting that is a value of the [type] a variable has.
class ValueRow extends StatelessWidget implements SettingPlace {
  const ValueRow(this.file, this.path, {required this.type, required this.label, this.tip, this.tools = const <Widget>[], this.optional = false, super.key});

  final FileContext file;
  final String path, label;
  final String? type, tip;
  final List<Widget> tools;
  final bool optional;

  @override
  Iterable<String> get places => <String>[path];

  static FieldProfile _plain(String key) => FieldProfile.none;

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final bool typed = !const <String>{'boolean', 'integer', 'decimal', 'string', 'list', 'map'}.contains(type);
    final bool nested = type == 'list' || type == 'map' || typed && (value is List<Object?> || value is Map<String, Object?>);
    void put(Object? next, {bool typing = false}) => file.edit(path, next, step: changeStep(label), coalesce: typing ? path : null);
    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      tools: <Widget>[if (typed) KindMenu(file, path, label: label), ...tools],
      own: nested,
      wide: nested,
      named: !nested,
      control: (String id) => switch (type) {
        'boolean' => OnOff(id: id, value: value == true, label: label, onChanged: put),
        'integer' || 'decimal' => NumberField(
            id: id,
            label: label,
            value: value is num ? value.toDouble() : null,
            whole: type == 'integer',
            step: type == 'integer' ? 1 : 0.1,
            required: true,
            onChanged: (double? next) => put(jsonNumber(next ?? 0), typing: true),
          ),
        'string' => GuideField(id: id, label: label, value: value is String ? value : '', onChanged: (String next) => put(next.isEmpty && optional ? null : next, typing: true)),
        'list' => OrderedValues(file, path, label: label, depth: 1, profileOf: _plain),
        'map' => KeyValueRows(file, path, label: label, depth: 1, profileOf: _plain),
        _ => typedBlock(file, path, label, profileOf: _plain) ?? TypedControl(file, path, id: id, label: label, profileOf: _plain),
      },
    );
  }
}
