import 'package:animus_editor/frame/file/editors.dart';
import 'package:animus_editor/frame/file/file_editor.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/page/setting_index.dart';
import 'package:animus_editor/logic/suggest/completion_sources.dart' show RegistryKind;
import 'package:animus_editor/logic/suggest/field_profile.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/form/attribute_rows.dart';
import 'package:animus_editor/parts/form/choice_field.dart';
import 'package:animus_editor/parts/form/module_rows.dart';
import 'package:animus_editor/parts/form/ordered_rows.dart';
import 'package:animus_editor/parts/form/schema_form.dart';
import 'package:animus_editor/parts/form/setting_group.dart';
import 'package:animus_editor/parts/form/setting_row.dart';
import 'package:animus_editor/parts/form/value_rows.dart';
import 'package:animus_editor/parts/form/vector_field.dart';
import 'package:animus_editor/parts/game_text.dart';
import 'package:animus_editor/parts/gui/gui_text_field.dart';
import 'package:animus_editor/parts/items/item_row.dart';
import 'package:animus_editor/parts/pick/file_picker.dart';
import 'package:animus_editor/parts/pick/name_picker.dart';
import 'package:animus_editor/parts/pick/pick_field.dart';
import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// The editors of the page, with an NPC whose form is made of every shared
/// part. The tests of the frame and pictures of the parts use it, so they do
/// not depend on what a screen puts into its form.
FileEditor demoEditors(DocumentKind kind) => kind == DocumentKind.npc ? const DemoEditor() : editors(kind);

/// How often each group of the form was built.
final Map<String, int> demoBuilds = <String, int>{};

List<Widget> _count(String group, List<Widget> rows) {
  demoBuilds[group] = (demoBuilds[group] ?? 0) + 1;
  return rows;
}

List<String> _strings(Object? value) => value is List<Object?> ? value.whereType<String>().toList() : const <String>[];

final class DemoEditor extends FileEditor {
  const DemoEditor();

  @override
  List<SettingEntry> get settings => const <SettingEntry>[
        SettingEntry(r'$.name', 'Name', tab: 'basics', group: 'Basics', words: <String>['title', 'called']),
        SettingEntry(r'$.type', 'Body', tab: 'basics', group: 'Basics', words: <String>['mob', 'shape']),
        SettingEntry(r'$.spawned', 'Spawned', tab: 'basics', group: 'Basics', tip: 'Whether it stands in the world.'),
        SettingEntry(r'$.position', 'Position', tab: 'basics', group: 'Place', words: <String>['location', 'coordinates']),
        SettingEntry(r'$.position.world', 'World', tab: 'basics', group: 'Place'),
        SettingEntry(r'$.behaviors', 'Behaviors', tab: 'basics', group: 'Behaviors'),
        SettingEntry(r'$.tags', 'Tags', tab: 'basics', group: 'Identity', advanced: true),
        SettingEntry(r'$.equipment', 'Equipment', tab: 'look', group: 'Equipment', words: <String>['armor', 'hand']),
        SettingEntry(r'$.modules["animus:look-close"]', 'Look close', tab: 'look', group: 'Modules'),
        SettingEntry(r'$.attributes', 'Attributes', tab: 'look', group: 'Attributes', advanced: true),
        SettingEntry(r'$.modules["animus:combat"].pursuit.leashRange', 'Leash range', tab: 'combat', group: 'Pursuit', words: <String>['chase'], module: 'animus:combat'),
      ];

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('basics', 'Basics'),
        FileTab('look', 'Look'),
        FileTab('combat', 'Combat'),
        FileTab('map', 'Map', fills: true),
        FileTab('modules', 'More', advanced: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[DockTab('preview', 'Preview', leads: true, keeps: true), DockTab('test', 'Test', leads: true, disabledBecause: 'Nothing to test yet')];

  @override
  Widget dockBody(FileContext file, String dockTab) => WorkEmpty(title: 'Dock $dockTab');

  @override
  Widget body(FileContext file, String tab) => switch (tab) {
        'basics' => _basics(file),
        'look' => _look(file),
        'combat' => StyledBox(children: <Widget>[
            SettingGroup(file, label: 'Pursuit', startsOpen: true, paths: const <String>[r'$.modules["animus:combat"].pursuit'], rows: () => <Widget>[
              NumberRow(file, r'$.modules["animus:combat"].pursuit.leashRange', min: 0, max: 128, unit: 'blocks'),
            ]),
          ]),
        _ => WorkEmpty(title: 'Tab $tab'),
      };

  Widget _basics(FileContext file) => StyledBox(children: <Widget>[
        SettingGroup(
          file,
          label: 'Basics',
          startsOpen: true,
          paths: const <String>[r'$.name', r'$.type', r'$.spawned'],
          rows: () => _count('Basics', <Widget>[
            SettingRow(file, r'$.name', control: (String id) => GuiTextField(id: id, label: 'Name', value: asString(file.at(r'$.name')) ?? '', onChanged: (String name) => file.edit(r'$.name', name, step: 'rename', coalesce: r'$.name'))),
            SettingRow(file, r'$.type', control: (String id) => NamePicker(registry: RegistryKind.entity, id: id, label: 'Body', value: asString(file.at(r'$.type')), required: true, onChanged: (String? type) => file.edit(r'$.type', type, step: 'change body'))),
            SwitchRow(file, r'$.spawned', standard: true, note: 'Not applied yet'),
            SettingRow(file, r'$.shownName', label: 'As players see it', named: false, control: (String _) => const GameText('&aGreeter &0and &4&lhis &rfriend')),
          ]),
        ),
        SettingGroup(
          file,
          label: 'Place',
          startsOpen: true,
          paths: const <String>[r'$.position'],
          rows: () => _count('Place', <Widget>[
            VectorRow(file, r'$.position', step: .5),
            SettingRow(file, r'$.position.world', control: (String id) => WorldPicker(id: id, label: 'World', value: asString(file.at(r'$.position.world')), onChanged: (String? world) => file.edit(r'$.position.world', world, step: 'change world'))),
            ChoiceRow<int>(file, r'$.position.yaw', label: 'Looks', standard: 0, options: const <Pick<int>>[Pick<int>(180, 'North'), Pick<int>(270, 'East'), Pick<int>(0, 'South'), Pick<int>(90, 'West')]),
          ]),
        ),
        SettingGroup(
          file,
          label: 'Behaviors',
          startsOpen: true,
          paths: const <String>[r'$.behaviors'],
          rows: () => _count('Behaviors', <Widget>[
            OrderedRows(
              file,
              r'$.behaviors',
              label: 'Behaviors',
              noun: 'behavior',
              nothing: 'None yet',
              item: (int index, Object? value) => OrderedItem(value is String ? file.editor.actions.nameOf(DocumentKind.behavior, value) : 'None', content: FilePicker(kind: DocumentKind.behavior, value: asString(value), label: 'Behavior ${index + 1}', required: true, onChanged: (String? id) => file.edit(indexPath(r'$.behaviors', index), id, step: 'change behavior'))),
              adds: (void Function(Object? value) add, {String? disabledBecause}) => FilePicker(kind: DocumentKind.behavior, value: null, label: 'Add behavior', adds: true, onChanged: (String? id) => add(id)),
            ),
          ]),
        ),
        if (file.advanced)
          SettingGroup(file, label: 'Identity', paths: const <String>[r'$.tags'], rows: () => <Widget>[
            SettingRow(file, r'$.tags', wide: true, control: (String id) => LinesField(id: id, label: 'Tags', lines: _strings(file.at(r'$.tags')), onChanged: (List<String> tags) => file.edit(r'$.tags', tags.isEmpty ? null : tags, step: 'change tags', coalesce: r'$.tags'))),
          ]),
      ]);

  Widget _look(FileContext file) => StyledBox(children: <Widget>[
        SettingGroup(file, label: 'Equipment', startsOpen: true, paths: const <String>[r'$.equipment'], rows: () => <Widget>[
          ItemRow(file, r'$.equipment.main_hand', label: 'Main hand'),
          ItemRow(file, r'$.equipment.head', label: 'Head', counted: false),
        ]),
        SettingGroup(file, label: 'Modules', startsOpen: true, paths: const <String>[r'$.modules["animus:look-close"]'], rows: () => <Widget>[ModuleRows(file, 'animus:look-close', label: 'Look close')]),
        if (file.advanced) SettingGroup(file, label: 'Attributes', startsOpen: true, paths: const <String>[r'$.attributes'], rows: () => <Widget>[AttributeRows(file)]),
        if (file.advanced) SettingGroup(file, label: 'Placeholders', startsOpen: true, paths: const <String>[r'$.values'], rows: () => <Widget>[SettingPart(places: const <String>[r'$.values'], inset: true, child: KeyValueRows(file, r'$.values', label: 'Values', profileOf: (String _) => FieldProfile.guiText))]),
      ]);
}
