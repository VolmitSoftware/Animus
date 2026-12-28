import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/npc/module_rows.dart';
import '../../logic/npc/npc_integrations.dart';
import '../../logic/npc/schedule_model.dart';
import '../../logic/plural.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../pick/pick_field.dart';
import 'json_field.dart';
import 'on_off.dart';
import 'schema_form.dart';
import 'setting_group.dart';
import 'setting_row.dart';
import 'value_rows.dart';

final RegExp _moduleKey = RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$');

/// The place of the module [key].
String modulePath(String key) => childPath(r'$.modules', key);

/// The schema of the module [key] in a file, or null for one of a plugin that
/// the schema does not know.
FieldSpec? moduleSpec(FileContext file, String key) {
  final SchemaView view = file.schema;
  final Object? modules = view.child(view.root, file.at(r'$'), 'modules');
  if (modules == null) return null;
  for (final FieldSpec field in view.fields(modules, file.at(r'$.modules'))) {
    if (field.key == key && field.schema.isNotEmpty) return field;
  }
  return null;
}

/// What the module [key] starts with.
JsonMap moduleStarter(FileContext file, String key) {
  if (key != scheduleModule) return <String, Object?>{'enabled': true};
  final JsonMap place = asMap(file.latest.at(r'$.position'));
  final double? x = asDouble(place['x']), y = asDouble(place['y']), z = asDouble(place['z']);
  return scheduleStarter(x == null || y == null || z == null ? null : (x, y, z));
}

/// One module of an NPC or a trait group: Add while the file does not have
/// it, else its switch and its settings under it.
class ModuleRows extends StatelessWidget implements SettingPlace {
  const ModuleRows(this.file, this.module, {this.label, this.tip, this.docs, this.rows, this.starter, this.from, this.inherited, this.onAdded, this.skip = const <String>{}, this.depth = 0, super.key});

  final FileContext file;

  /// Its key, such as `animus:look-close`.
  final String module;
  final String? label, tip;
  final DocLink? docs;

  /// The settings of the module, for a form that draws them itself. Without
  /// them every field of the schema is a row.
  final List<Widget> Function()? rows;

  /// What the module starts with when it is added.
  final JsonMap Function()? starter;

  /// The trait group whose module counts while the file has none, and it.
  final String? from;
  final Object? inherited;
  final VoidCallback? onAdded;

  /// Fields that another part of the form shows.
  final Set<String> skip;
  final int depth;

  @override
  Iterable<String> get places => <String>[modulePath(module)];

  static const BoxStyle _start = BoxStyle(display: BoxDisplay.flex);

  String get _path => modulePath(module);
  String get _json => 'json-${file.full(_path)}';

  @override
  Widget build(BuildContext context) => Watch<bool>(
        read: (Editor editor) => file.state.open[_json] ?? false,
        also: (file.key, file.part(_path), file.problemsAt(_path).map((Diagnostic each) => '${each.path} ${each.message}').join('\n'), file.advanced, file.found, from, JsonPart(inherited), file.editor.names.schemas),
        builder: (BuildContext context, Editor editor, bool asJson) => _module(asJson: asJson),
      );

  Widget _module({required bool asJson}) {
    final Object? value = file.at(_path);
    final String name = label ?? file.entry(_path)?.label ?? moduleName(module);
    final FieldSpec? spec = moduleSpec(file, module);
    final String about = tip ?? moduleDescription(module) ?? spec?.description ?? '';
    final String? said = file.advanced ? <String>[if (about.isNotEmpty) about, 'Key: $module'].join(' ') : (about.isEmpty ? null : about);
    final Object? counts = value ?? (from == null ? null : inherited);
    if (counts == null) {
      return SettingRow(
        file,
        _path,
        label: name,
        tip: said,
        docs: docs,
        named: false,
        control: (String id) => StyledBox(styles: const <BoxStyle>[
          _start
        ], children: <Widget>[
          Button(id: id, label: 'Add', semanticLabel: 'Add $name', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _add(name)),
        ]),
      );
    }
    final SchemaView view = file.schema;
    final List<FieldSpec> fields = spec == null ? const <FieldSpec>[] : view.fields(spec.schema, counts);
    final bool switches = fields.any((FieldSpec field) => field.key == 'enabled');
    final bool on = asMap(counts)['enabled'] != false;
    if (value == null) {
      return SettingRow(
        file,
        _path,
        label: name,
        tip: said,
        docs: docs,
        from: from,
        named: switches,
        onSetHere: () => _add(name),
        control: (String id) => switches ? OnOff(id: id, value: on, label: name, onChanged: null) : MutedLine(countOf(moduleSettingCount(counts), 'setting')),
      );
    }
    final bool raw = asJson || spec == null || value is! JsonMap;
    return StyledBox(children: <Widget>[
      WorkProperties(depth: depth, children: <Widget>[
        SettingRow(
          file,
          _path,
          label: name,
          tip: said,
          docs: docs,
          own: true,
          named: switches,
          control: (String id) => switches
              ? OnOff(id: id, value: on, label: name, onChanged: value is! JsonMap ? null : (bool next) => file.edit(childPath(_path, 'enabled'), next, step: 'turn ${inSentence(name)} ${next ? 'on' : 'off'}'))
              : MutedLine(countOf(moduleSettingCount(value), 'setting')),
          tools: <Widget>[_menu(name, asJson: asJson, canType: spec != null && value is JsonMap)],
        ),
      ]),
      if (raw || on || file.finding || file.problemsAt(_path).isNotEmpty)
        WorkProperties(depth: depth + 1, children: <Widget>[
          if (raw)
            SettingPart(
              places: <String>[_path],
              inset: true,
              child: value is JsonMap && !asJson
                  ? KeyValueRows(file, _path, label: name)
                  : JsonField(value: value, label: '$name as JSON', onChanged: (Object? next) => writeValue(file, _path, next, step: changeStep(name), coalesce: _path)),
            )
          else
            ...shownRows(file, rows?.call() ?? SchemaForm.rows(file, _path, view: view, node: spec.schema, skip: <String>{'enabled', ...skip}, depth: depth + 2)),
        ]),
    ]);
  }

  Widget _menu(String name, {required bool asJson, required bool canType}) => ArcaneDropdownMenu(
        alignment: DropdownAlignment.right,
        menuLabel: name,
        trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), semanticLabel: 'More for $name', tooltip: 'More', size: ButtonSize.iconSm),
        items: <ArcaneMenuItem>[
          if (canType && file.advanced) MenuItemAction(label: asJson ? 'As fields' : 'As JSON', onSelect: () => file.editor.view.change(() => file.state.open[_json] = !asJson)),
          MenuItemAction(label: 'Remove', destructive: true, onSelect: () => file.remove(_path, step: 'remove ${inSentence(name)}', toast: moduleSettingCount(file.latest.at(_path)) > 1 ? 'Removed $name' : null)),
        ],
      );

  void _add(String name) {
    file.edit(_path, inherited == null ? starter?.call() ?? moduleStarter(file, module) : deepCopy(inherited), step: inherited == null ? 'add ${inSentence(name)}' : 'set ${inSentence(name)} here');
    onAdded?.call();
  }
}

/// A module that no form knows, such as what an importer carried over: one
/// closed group with its values.
class UnknownModule extends StatelessWidget implements SettingPlace {
  const UnknownModule(this.file, this.module, {this.depth = 0, super.key});

  final FileContext file;
  final String module;
  final int depth;

  @override
  Iterable<String> get places => <String>[modulePath(module)];

  @override
  Widget build(BuildContext context) {
    final String path = modulePath(module);
    final String title = unknownModuleTitle(module);
    // The id is what an added module or a problem leads to.
    return StyledBox(id: fieldIdOf(file, path), children: <Widget>[
      SettingGroup(
        file,
        id: 'module $module',
        label: title,
        depth: depth,
        paths: <String>[path],
        summary: () => countOf(moduleSettingCount(file.at(path)), 'value'),
        tools: () => <Widget>[
          IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $title', size: ButtonSize.iconSm, onPressed: () => file.remove(path, step: 'remove module', toast: 'Removed $title')),
        ],
        rows: () => <Widget>[
          SettingPart(
            places: <String>[path],
            inset: true,
            child: file.at(path) is JsonMap ? KeyValueRows(file, path, label: title) : JsonField(value: file.at(path), label: title, onChanged: (Object? next) => writeValue(file, path, next, step: 'change module', coalesce: path)),
          ),
        ],
      ),
    ]);
  }
}

/// Adds a module that the schema knows, or one of a plugin by its key.
class AddModule extends StatelessWidget {
  const AddModule(this.file, {this.where, super.key});

  final FileContext file;

  /// Which of the known modules it offers. Null offers all.
  final bool Function(String module)? where;

  @override
  Widget build(BuildContext context) => GroupActs(<Widget>[
        PickField<String>(
          label: 'Add module',
          adds: true,
          picks: _picks,
          nothing: 'Type a key such as plugin:name',
          typed: (String text) => _moduleKey.hasMatch(text) && !asMap(file.latest.at(r'$.modules')).containsKey(text) ? text : null,
          onPicked: (String key) {
            file.expect(modulePath(key));
            file.edit(modulePath(key), moduleSpec(file, key) == null ? <String, Object?>{} : moduleStarter(file, key), step: 'add ${inSentence(moduleName(key))}');
          },
        ),
      ]);

  List<Pick<String>> _picks() {
    final SchemaView view = file.schema;
    final JsonMap modules = asMap(file.latest.at(r'$.modules'));
    final Set<String> plugins = file.plugins;
    return <Pick<String>>[
      for (final FieldSpec field in view.fields(view.child(view.root, file.at(r'$'), 'modules'), modules))
        if (!modules.containsKey(field.key) && offersModule(field.key, plugins) && (where?.call(field.key) ?? true)) Pick<String>(field.key, moduleName(field.key), words: <String>[field.key, ?moduleDescription(field.key)]),
    ];
  }
}
