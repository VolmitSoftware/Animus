import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/vector_field.dart';

/// X, Y and Z of a list such as `[0, 1.5, 0]`. The dock is too narrow for
/// three numbers beside a name.
class NumberListRow extends StatelessWidget implements SettingPlace {
  const NumberListRow(this.file, this.path, {this.standard = 0, this.step = 1, this.limit, this.dropsStandard = false, this.label, super.key});

  final FileContext file;
  final String path;

  /// What counts for a number that is not there.
  final double standard, step;

  /// How far from zero a number may be.
  final double? limit;

  /// Takes the list out of the file once all of it is [standard].
  final bool dropsStandard;
  final String? label;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final String name = label ?? file.entry(path)?.label ?? path;
    final List<Object?> list = asList(file.at(path));
    return SettingRow(
      file,
      path,
      label: name,
      wide: true,
      control: (String id) => VectorField(
        id: id,
        label: name,
        step: step,
        min: limit == null ? null : -limit!,
        max: limit,
        values: <double?>[for (int at = 0; at < 3; at++) at < list.length ? asDouble(list[at]) ?? standard : standard],
        onChanged: (List<double?> next) => file.edit(
          path,
          dropsStandard && next.every((double? each) => each == standard) ? null : <Object?>[for (final double? each in next) jsonNumber(each ?? standard)],
          step: changeStep(name),
          coalesce: path,
        ),
      ),
    );
  }
}
