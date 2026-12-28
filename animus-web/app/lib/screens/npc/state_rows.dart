import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/diagnostic_text.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart';
import 'npc_values.dart';

/// What trait groups give at a place, and the one whose value counts there
/// while the NPC has none of its own.
(String?, Object?) _given(FileContext file, String path, NpcValues values, List<String> at) {
  final Object? shared = values.shared(at);
  return (shared != null && file.at(path) == null ? values.giver(at) : null, shared);
}

/// A setting that is on or off. An NPC shows what counts. A trait group can
/// have no word on it as well: its off turns off what a trait group before it
/// turns on, so that is another thing.
class StateRow extends StatelessWidget implements SettingPlace {
  const StateRow(this.file, this.path, this.values, {required this.at, this.standard = false, this.label, this.tip, this.warning, super.key});

  final FileContext file;
  final String path;
  final NpcValues values;

  /// The steps to the same place, as [NpcValues.at] has them.
  final List<String> at;

  /// What counts while nobody has a word on it.
  final bool standard;
  final String? label, tip, warning;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    if (!values.isGroup) {
      final (String? giver, Object? shared) = _given(file, path, values, at);
      return SwitchRow(file, path, label: label, tip: tip, standard: standard, keepsStandard: shared != null, warning: warning, from: giver, inherited: giver == null ? null : shared);
    }
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      warning: warning,
      control: (String id) => OnOffOrLeft(id: id, label: name, left: 'Not set', value: switch (file.at(path)) { final bool on => on, _ => null }, onChanged: (bool? next) => file.edit(path, next, step: changeStep(name))),
    );
  }
}

/// A setting with one of a few values. A trait group can have none of them,
/// and keeps the one that counts anyway: it may stand against a group before.
class PresetRow extends StatelessWidget implements SettingPlace {
  const PresetRow(this.file, this.path, this.values, {required this.at, required this.standard, required this.options, this.beside, this.label, this.tip, this.note, this.warning, this.onChanged, super.key});

  final FileContext file;
  final String path, standard;
  final NpcValues values;

  final List<String> at;
  final List<Pick<String>> options;
  final bool? beside;
  final String? label, tip, note, warning;

  /// Writes the choice in another way than as the value at [path].
  final ValueChanged<String>? onChanged;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    if (values.isGroup) {
      return ChoiceRow<String>(file, path, label: label, tip: tip, onChanged: onChanged, standard: '', beside: beside, note: note, warning: warning, options: <Pick<String>>[const Pick<String>.unset(''), ...options]);
    }
    final (String? giver, Object? shared) = _given(file, path, values, at);
    return ChoiceRow<String>(file, path, label: label, tip: tip, onChanged: onChanged, standard: standard, keepsStandard: shared != null, beside: beside, note: note, warning: warning, options: options, from: giver, inherited: giver == null ? null : shared);
  }
}
