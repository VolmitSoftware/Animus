import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/schema_fields.dart';
import '../../../logic/npc/npc_attributes.dart';
import '../../../logic/npc/route_fields.dart' show movementStyleLabels;
import '../../../logic/npc/route_model.dart' show navigationModule;
import '../../../logic/page/setting_index.dart';
import '../../../logic/plural.dart';
import '../../../parts/form/attribute_rows.dart';
import '../../../parts/form/module_rows.dart' show modulePath;
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../npc_values.dart';
import '../state_rows.dart';

const String _group = 'Walking', _path = r'$.movement', _attributes = r'$.attributes';
final String _moving = '${modulePath(navigationModule)}.enabled';

List<SettingEntry> walkSettings(String navigation, String tab) => <SettingEntry>[
      SettingEntry('$navigation.enabled', 'Moving', tab: tab, group: _group, module: navigationModule, advanced: true, words: const <String>['stop', 'enabled'], counts: (Object? value) => value == false, tip: 'Off keeps the route or recording, but the NPC stands still.'),
      for (final (String key, String label, List<String> words) in const <(String, String, List<String>)>[
        ('speed', 'Speed', <String>['fast', 'slow', 'walk speed']),
        ('style', 'Style', <String>['sneak', 'sprint', 'swim', 'crawl', 'fly', 'glide']),
        ('avoidWater', 'Avoid water', <String>['river', 'swim']),
        ('openDoors', 'Open doors', <String>['gate', 'trapdoor']),
        ('stepHeight', 'Step height', <String>['climb', 'stairs']),
        ('maximumFall', 'Maximum fall', <String>['drop', 'cliff']),
        ('pathRange', 'Path range', <String>['path length']),
        ('arrivalMargin', 'Arrival margin', <String>['reached', 'close enough']),
        ('stuck', 'Stuck', <String>['blocked', 'teleport']),
        ('onLand', 'On land', <String>['swim on land']),
        ('auto', 'Auto', <String>['swim pose', 'crawl pose']),
      ])
        SettingEntry('$_path.$key', label, tab: tab, group: _group, advanced: true, words: words, docs: key == 'speed' ? Docs.movement : null),
      ...attributeSettings(AttributePlace.movement, tab: tab, group: _group),
    ];

/// How it walks wherever it walks.
class WalkGroup extends StatelessWidget implements SettingPlace {
  const WalkGroup(this.file, this.values, {required this.own, super.key});

  final FileContext file;
  final NpcValues values;

  /// It walks points of its own, which have the one Speed field.
  final bool own;

  @override
  Iterable<String> get places => <String>[_path, _moving, _attributes];

  static bool _here(String id) => attributePlace(id) == AttributePlace.movement;

  String _summary() {
    final JsonMap movement = asMap(file.at(_path));
    final int numbers = asMap(file.at(_attributes)).keys.where((String id) => _here(id)).length;
    final List<String> set = <String>[
      if (file.at(_moving) == false) 'Not moving',
      if (movement['style'] case final String style) movementStyleLabels[style] ?? style,
      if (asDouble(movement['speed']) case final double speed) speedLine(speed),
      if (movement.keys.where((String key) => key != 'style' && key != 'speed').length + numbers case final int more when more > 0) 'set $more',
    ];
    return set.isEmpty ? 'Default' : set.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final FieldSpec? movement = file.schema.fields(file.schema.root, const <String, Object?>{}).where((FieldSpec each) => each.key == 'movement').firstOrNull;
    final FileContext tidy = file.tidy(_path);
    final List<FieldSpec> fields = movement == null ? const <FieldSpec>[] : file.schema.fields(movement.schema, asMap(file.at(_path)));
    // The rows after a group would read as a part of it.
    final Set<String> groups = <String>{for (final FieldSpec each in fields) if (each.kind == FieldKind.object) each.key};
    return SettingGroup(
      file,
      label: _group,
      paths: <String>[_path, _attributes, _moving],
      also: (own, values),
      summary: _summary,
      rows: () => <Widget>[
        if (file.at(modulePath(navigationModule)) != null) StateRow(file, _moving, values, at: const <String>['modules', navigationModule, 'enabled'], standard: true),
        if (movement != null) ...<Widget>[
          ...SchemaForm.rows(tidy, _path, view: file.schema, node: movement.schema, skip: <String>{...groups, if (own && file.at('$_path.speed') == null) 'speed'}, depth: 1),
          for (final FieldSpec each in fields)
            if (groups.contains(each.key)) SchemaForm.row(tidy, '$_path.${each.key}', field: each, view: file.schema, depth: 1),
        ],
        ...AttributeRows.rows(file, where: _here, bodyType: values.isGroup ? null : values.body),
      ],
    );
  }
}
