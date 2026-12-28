import 'package:arcane_ui/arcane_ui.dart';

import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/schema_fields.dart';
import '../../../logic/npc/combat_forms.dart';
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/npc/combat_settings.dart';
import '../../../logic/plural.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../state/editor_store.dart';
import 'combat_form.dart';
import 'list_rows.dart';

/// Who it fights, leaves alone and runs from: one set of rules each.
List<Widget> ruleGroups(ModuleForm form) => <Widget>[
      for (final String section in combatRuleSections)
        form.group(
          combatWords(section).label,
          sections: <String>[section],
          also: form.file.store.libraryRevision,
          summary: () => _summary(asMap(form.read(section))),
          rows: () => form.section(section, () => _rules(form, section)),
        ),
    ];

String _summary(JsonMap rules) {
  if (rules.isEmpty) return 'Nobody';
  int count(String key) => asList(rules[key]).length;
  const Set<String> named = <String>{'categories', 'entityTypes', 'players', 'npcs', 'names', 'squads', 'owner'};
  final int more = rules.keys.where((String key) => !named.contains(key)).length;
  return <String>[
    for (final String kind in textsOf(rules['categories']) ?? const <String>[]) combatCategoryLabels[kind] ?? kind,
    for (final (String key, String noun) in const <(String, String)>[('entityTypes', 'mob type'), ('players', 'player'), ('npcs', 'NPC'), ('names', 'name'), ('squads', 'squad')])
      if (count(key) > 0) countOf(count(key), noun),
    if (rules['owner'] == true) 'its owner',
    if (more > 0) countOf(more, 'more rule'),
  ].join(', ');
}

List<Widget> _rules(ModuleForm form, String section) {
  String at(String key) => '$section.$key';
  final JsonMap rules = asMap(form.read(section));
  final List<FieldSpec> rare = combatAdvancedRuleFields(form.file.schema, section);
  return <Widget>[
    ChecksRow(form, at('categories'), named: 'rule.categories', options: combatCategoryLabels),
    NamesRow(form, at('entityTypes'), NameKind.mob, named: 'rule.entityTypes'),
    NamesRow(form, at('players'), NameKind.player, named: 'rule.players'),
    NamesRow(form, at('npcs'), NameKind.npc, named: 'rule.npcs'),
    TextsRow(form, at('names'), named: 'rule.names'),
    NamesRow(form, at('squads'), NameKind.squad, named: 'rule.squads'),
    form.toggle(at('owner'), named: 'rule.owner'),
    for (final String key in const <String>['healthAbove', 'healthBelow']) form.number(at(key), named: 'rule.$key', standard: 0, min: 0, max: 100, unit: '%', placeholder: 'Any'),
    if (rare.isNotEmpty)
      SettingGroup(
        form.file,
        id: 'more $section',
        label: 'More rules',
        depth: 1,
        paths: <String>[for (final FieldSpec field in rare) form.at(at(field.key))],
        summary: () => switch (rare.where((FieldSpec field) => rules.containsKey(field.key)).length) { 0 => 'Not set', final int set => 'Set $set' },
        rows: () => <Widget>[for (final FieldSpec field in rare) ..._rare(form, section, field)],
      ),
  ];
}

/// Rules that hold lists of patterns under names of their own.
const Map<String, List<String>> _patterns = <String, List<String>>{'patterns': combatPatternKeys, 'items': combatItemKeys};

List<Widget> _rare(ModuleForm form, String section, FieldSpec field) {
  final String place = '$section.${field.key}';
  final Object? value = form.read(place);
  final bool map = value == null || value is JsonMap;
  if (_patterns[field.key] case final List<String> keys when map) {
    return <Widget>[for (final String key in keys) TextsRow(form, '$place.$key', named: '${field.key}.$key', code: true), ...form.unknown(place)];
  }
  if (field.key == 'events' && map) return _events(form, place, field, asMap(value));
  return switch (field.key) {
    'teams' => <Widget>[NamesRow(form, place, NameKind.team, named: 'rule.teams')],
    'effects' => <Widget>[NamesRow(form, place, NameKind.effect, named: 'rule.effects')],
    'permissions' || 'groups' || 'chat' => <Widget>[TextsRow(form, place, named: 'rule.${field.key}')],
    _ => <Widget>[form.kept(place, named: 'rule.${field.key}')],
  };
}

List<Widget> _events(ModuleForm form, String place, FieldSpec field, JsonMap events) {
  final Map<String, FieldSpec> parts = <String, FieldSpec>{for (final FieldSpec part in form.file.schema.fields(field.schema, events)) part.key: part};
  return <Widget>[
    ChecksRow(form, '$place.kinds', named: 'events.kinds', options: combatFightKindLabels),
    for (final String key in const <String>['playerAttacks', 'anyAttacks'])
      if (parts[key] case final FieldSpec part)
        SchemaForm.row(form.file.tidy(form.at('$place.$key')), form.at('$place.$key'), field: part, view: form.file.schema, label: combatWords('events.$key').label, depth: 2),
    ...form.unknown(place),
  ];
}
