import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkNumber;

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/hologram_lines.dart' show shownCoordinate;
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../form/setting_row.dart';
import '../form/vector_field.dart';

/// A place that the file has as a list of three numbers.
class PlaceRow extends StatelessWidget implements SettingPlace {
  const PlaceRow(this.file, this.path, {required this.label, this.tip, this.standards, this.step = 0.1, this.min, this.max, this.world = false, this.warning, super.key});

  final FileContext file;
  final String path, label;
  final String? tip;

  /// What counts while the file has nothing. Without them all three are needed.
  final List<double>? standards;
  final double step;
  final double? min, max;

  /// A place in a world, which shows two digits after the point. The file
  /// keeps all of them until one is changed.
  final bool world;
  final String? warning;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final List<Object?> stored = asList(file.at(path));
    final List<double>? standards = this.standards;
    double? shown(int at) {
      final double? value = asDouble(stored.elementAtOrNull(at));
      return value == null || !world ? value : shownCoordinate(value)?.toDouble();
    }

    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      warning: warning,
      onReset: stored.isEmpty || standards == null ? null : () => file.latest.edit(path, null, step: 'reset ${inSentence(label)}'),
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: label,
        values: <double?>[for (int at = 0; at < xyz.length; at++) shown(at)],
        settles: world ? (double typed) => shownCoordinate(typed)!.toDouble() : null,
        step: step,
        min: min,
        max: max,
        required: standards == null,
        placeholders: standards == null ? null : <String>[for (final double each in standards) WorkNumber.write(each)],
        onChanged: (List<double?> next) {
          final List<Object?> now = asList(file.latest.at(path));
          final bool empty = standards != null && next.every((double? each) => each == null);
          file.latest.edit(
            path,
            empty
                ? null
                : <Object?>[
                    for (int at = 0; at < xyz.length; at++)
                      // A number that was not touched keeps its digits.
                      next[at] != null && next[at] == shown(at) ? now[at] : jsonNumber(next[at] ?? standards?[at] ?? 0),
                  ],
            step: changeStep(label),
            coalesce: path,
          );
        },
      ),
    );
  }
}

/// Three numbers of the file with keys of their own, as one setting.
class PartsRow extends StatelessWidget implements SettingPlace {
  const PartsRow(this.file, this.paths, {required this.label, this.tip, this.names = xyz, this.standards, this.step = 0.1, this.min, this.max, this.whole = false, this.tools = const <Widget>[], super.key});

  final FileContext file;
  final List<String> paths, names;
  final String label;
  final String? tip;
  final List<double>? standards;
  final double step;
  final double? min, max;
  final bool whole;
  final List<Widget> tools;

  @override
  Iterable<String> get places => paths;

  @override
  Widget build(BuildContext context) {
    final List<double?> values = <double?>[for (final String path in paths) asDouble(file.at(path))];
    final Diagnostic? other = paths.skip(1).expand(file.problemsAt).firstOrNull;
    final String said = changeStep(label);
    return SettingRow(
      file,
      paths.first,
      label: label,
      tip: tip,
      tools: tools,
      fault: other == null ? null : problemWords(file, other),
      onReset: standards == null || values.every((double? each) => each == null) ? null : () => _write(<String, Object?>{for (final String path in paths) path: null}, 'reset ${inSentence(label)}'),
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: label,
        names: names,
        values: values,
        step: step,
        min: min,
        max: max,
        whole: whole,
        required: false,
        placeholders: standards == null ? null : <String>[for (final double each in standards!) WorkNumber.write(each)],
        onChanged: (List<double?> next) => _write(<String, Object?>{
          for (final (int at, String path) in paths.indexed)
            if (next[at] != values[at]) path: next[at] == null ? null : jsonNumber(next[at]!),
        }, said, coalesce: paths.first),
      ),
    );
  }

  void _write(Map<String, Object?> changed, String step, {String? coalesce}) {
    if (changed.isEmpty) return;
    final FileContext file = this.file.latest;
    if (changed.length == 1) {
      file.edit(changed.keys.single, changed.values.single, step: step, coalesce: coalesce);
    } else {
      file.editAll(changed, step: step, coalesce: coalesce);
    }
  }
}
