import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart' show uniqueName;
import '../../logic/inspect/schema_fields.dart';
import '../../logic/npc/pack_model.dart';
import '../../logic/plural.dart';
import '../../parts/form/json_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/ordered_rows.dart' show OrderedItem;
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/gui/named_rows.dart';
import '../../parts/row_fact.dart';
import '../npc/loose_rows.dart';

const String packTab = 'pack', packGroup = 'Pack', modulesGroup = 'Modules';

/// What the pack is called, and the Java modules that its behaviors use.
class PackTab extends StatelessWidget {
  const PackTab(this.file, {super.key});

  final FileContext file;

  static const String _modules = r'$.modules';

  @override
  Widget build(BuildContext context) => TabColumn(file, <Widget>[
        LooseRows(file, group: packGroup, paths: const <String>[r'$'], rows: () => SchemaForm.rows(file, r'$', view: file.schema, node: file.schema.root, skip: const <String>{'modules', 'schemaVersion', 'id'})),
        SettingGroup(
          file,
          label: modulesGroup,
          paths: const <String>[_modules],
          startsOpen: true,
          counts: false,
          tip: file.entry(_modules),
          summary: () => switch (asMap(file.at(_modules)).length) { 0 => null, final int count => countOf(count, 'module') },
          rows: () => <Widget>[
            NamedRows(
              file,
              _modules,
              label: modulesGroup,
              noun: 'module',
              nothing: 'No modules',
              max: 64,
              refuses: (String to) => packModuleNameProblem(to, const <String>[]),
              blank: (JsonMap now) => (uniqueName('module', now.keys), const <String, Object?>{}),
              removed: (String name, Object? value) => asMap(value).isEmpty ? null : 'Removed $name',
              item: _module,
            ),
          ],
        ),
      ]);

  OrderedItem _module(String name, Object? value) {
    final String path = childPath(_modules, name);
    if (value is! JsonMap) return OrderedItem(name, body: () => WorkProperties(depth: 1, children: <Widget>[_json(path, 'Settings', value)]));
    final bool required = value['required'] != false;
    return OrderedItem(
      name,
      marks: <Widget>[RowFact(required ? 'Required' : 'Optional')],
      body: () => StyledBox(children: <Widget>[
        WorkProperties(depth: 1, children: <Widget>[
          SettingRow(
            file,
            '$path.required',
            label: 'Required',
            control: (String id) => OnOff(id: id, value: required, label: 'Required', onChanged: (bool on) => file.edit('$path.required', on ? null : false, step: 'change required')),
          ),
        ]),
        _configuration(name, '$path.configuration', value['configuration']),
      ]),
    );
  }

  Widget _json(String path, String label, Object? value) =>
      SettingRow(file, path, label: label, wide: true, control: (String id) => JsonField(id: id, label: label, value: value, onChanged: (Object? next) => file.edit(path, next, step: changeStep(label))));

  /// The settings of a module: a form where the schema of the server knows
  /// them, or else keys and values.
  Widget _configuration(String name, String path, Object? value) {
    final FileContext tidy = file.tidy(path);
    final FieldSpec field = packModuleConfiguration(file.schema, asMap(file.at(r'$')), name);
    final bool known = field.schema.containsKey('properties');
    if (value != null && value is! JsonMap) return WorkProperties(depth: 1, children: <Widget>[_json(path, 'Configuration', value)]);
    return SettingGroup(
      tidy,
      id: 'configuration $name',
      label: 'Configuration',
      depth: 1,
      startsOpen: value != null || known,
      paths: <String>[path],
      summary: () => value == null ? 'Not set' : countOf(asMap(value).length, 'value'),
      rows: () => <Widget>[
        if (known)
          ...SchemaForm.rows(tidy, path, view: file.schema, node: field.schema, depth: 2)
        else
          SettingPart(places: <String>[path], inset: true, child: KeyValueRows(tidy, path, label: 'Configuration', addLabel: 'Add value', noun: 'value', keeps: false)),
      ],
    );
  }
}
