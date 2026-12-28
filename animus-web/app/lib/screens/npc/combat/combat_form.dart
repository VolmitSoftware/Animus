import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/schema_fields.dart';
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/npc/combat_settings.dart';
import '../../../logic/npc/health_settings.dart';
import '../../../parts/form/module_rows.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../npc_values.dart';
import '../state_rows.dart';

final String combatModulePath = modulePath(combatModule), healthModulePath = modulePath(healthModule);

/// The rows for the settings of one module by their place in it, such as
/// `melee.reach`. A value of the wrong kind stays in the file until somebody
/// changes it, and gets a row for that.
final class ModuleForm {
  ModuleForm._(FileContext file, this.values, this.module, this._words, List<String> sections)
      : path = modulePath(module),
        file = sections.fold(file, (FileContext tidied, String section) => tidied.tidy('${modulePath(module)}.$section'));

  ModuleForm.combat(FileContext file, NpcValues values) : this._(file, values, combatModule, combatWords, <String>[...combatRuleSections, ...combatSectionKeys.keys, 'ranged.effect', for (final String rules in combatRuleSections) ...<String>['$rules.patterns', '$rules.items', '$rules.events']]);
  ModuleForm.health(FileContext file, NpcValues values) : this._(file, values, healthModule, healthWords, const <String>['death', 'respawn']);

  /// The file, which loses a section with its last setting.
  final FileContext file;

  /// With what trait groups give.
  final NpcValues values;
  final String module, path;
  final KeyWords Function(String place) _words;

  String at(String place) => '$path.$place';
  Object? read(String place) => file.at(at(place));

  /// The value that counts: its own, else that of a trait group.
  Object? counting(String place) => read(place) ?? values.shared(_steps(place));

  /// The trait group whose value counts at [place], and that value.
  String? from(String place) => counting(place) == null || read(place) != null ? null : values.giver(_steps(place));
  Object? inherited(String place) => from(place) == null ? null : values.shared(_steps(place));

  /// Whether the standard value has to stand in the file: it may be up against
  /// what a trait group says.
  bool winsOver(String place) => values.isGroup || values.shared(_steps(place)) != null;

  List<String> _steps(String place) => <String>['modules', module, ...place.split('.')];

  Object? readLatest(String place) => file.latest.at(at(place));

  /// The words of [place], where [named] has the words when the place itself
  /// is inside of a rule set.
  KeyWords words(String place, {String? named}) => _words(named ?? place);
  String tip(String place, {String? named}) => file.advanced ? '${words(place, named: named).tip} Key: $place' : words(place, named: named).tip;

  void write(String place, Object? value, String step, {String? coalesce}) => file.latest.edit(at(place), value, step: step, coalesce: coalesce);

  FieldSpec _spec(String place) {
    JsonMap? node = moduleSpec(file, module)?.schema;
    Object? value = file.at(path);
    FieldSpec? spec;
    for (final String key in place.split('.')) {
      spec = file.schema.fields(node ?? const <String, Object?>{}, value).where((FieldSpec each) => each.key == key).firstOrNull;
      node = spec?.schema;
      value = asMap(value)[key];
    }
    return spec ?? FieldSpec(key: place.split('.').last, kind: FieldKind.any);
  }

  /// The row that the schema gives, for a value that no other row can show.
  Widget kept(String place, {String? named}) => SchemaForm.row(file, at(place), field: _spec(place), view: file.schema, label: words(place, named: named).label, depth: 1);

  bool _isNumber(String place) => read(place) == null || read(place) is num;

  Widget number(String place, {required num standard, required num min, required num max, bool whole = false, String? named, String? unit, String? placeholder, String? note}) {
    if (!_isNumber(place)) return kept(place, named: named);
    final bool ticks = place.endsWith('Ticks');
    return NumberRow(
      file,
      at(place),
      label: words(place, named: named).label,
      tip: tip(place, named: named),
      min: min.toDouble(),
      max: max.toDouble(),
      whole: whole,
      step: whole ? 1 : (max - min <= 1 ? .05 : (max - min <= 10 ? .1 : 1)),
      unit: ticks ? 'ticks, ${ticksAsTime(asDouble(counting(place)) ?? standard)}' : unit,
      standard: placeholder == null ? standard.toDouble() : null,
      placeholder: placeholder,
      note: note,
      from: from(place),
      inherited: inherited(place),
    );
  }

  /// A number of the combat module with the limits of the server.
  Widget ranged(String section, String key, {String? place, String? unit}) {
    final CombatRange range = combatRange(section, key)!;
    return number(place ?? '$section.$key', named: '$section.$key', standard: range.fallback, min: range.minimum, max: range.maximum, whole: range.integer, unit: unit);
  }

  Widget toggle(String place, {bool standard = false, String? named}) {
    final Object? value = read(place);
    if (value != null && value is! bool) return kept(place, named: named);
    return StateRow(file, at(place), values, at: _steps(place), label: words(place, named: named).label, tip: tip(place, named: named), standard: standard);
  }

  /// The switches of a section of the combat module.
  List<Widget> toggles(String section, {Set<String> without = const <String>{}, Set<String>? only}) => <Widget>[
        for (final MapEntry<String, bool> each in (combatBooleans[section] ?? const <String, bool>{}).entries)
          if (!without.contains(each.key) && (only?.contains(each.key) ?? true)) toggle('$section.${each.key}', standard: each.value),
      ];

  Widget choice(String place, {required List<String> options, required Map<String, String> labels, required String standard, ValueChanged<String>? onChanged, bool? beside}) {
    final Object? value = read(place);
    if (value != null && !options.contains(value)) return kept(place);
    return PresetRow(
      file,
      at(place),
      values,
      at: _steps(place),
      label: words(place).label,
      tip: tip(place),
      standard: standard,
      beside: beside,
      options: <Pick<String>>[for (final String each in options) Pick<String>(each, labels[each] ?? each)],
      onChanged: onChanged,
    );
  }

  Widget text(String place, {String? placeholder}) {
    final Object? value = read(place);
    if (value != null && value is! String) return kept(place);
    return TextRow(file, at(place), label: words(place).label, tip: tip(place), placeholder: placeholder, from: from(place), inherited: inherited(place));
  }

  /// The settings under [section], or the value that stands in its place.
  /// What the schema does not know follows them.
  List<Widget> section(String section, List<Widget> Function() rows) {
    final Object? value = read(section);
    if (value != null && value is! JsonMap) return <Widget>[kept(section)];
    return <Widget>[...rows(), ...unknown(section)];
  }

  List<Widget> unknown(String section) {
    final FieldSpec spec = _spec(section);
    final JsonMap value = asMap(read(section));
    final Set<String> known = <String>{for (final FieldSpec each in file.schema.fields(spec.schema, value)) each.key, ...?combatSectionKeys[section]};
    if (value.keys.every(known.contains)) return const <Widget>[];
    return SchemaForm.rows(file, at(section), view: file.schema, node: spec.schema, skip: known, depth: 1);
  }

  /// One group of the tab, over [sections] and [more] keys of the module.
  SettingGroup group(String label, {required List<String> sections, required List<Widget> Function() rows, required String? Function() summary, Object? also}) => SettingGroup(
        file,
        label: label,
        paths: <String>[for (final String each in sections) at(each)],
        also: (also, values),
        summary: summary,
        rows: rows,
      );
}
