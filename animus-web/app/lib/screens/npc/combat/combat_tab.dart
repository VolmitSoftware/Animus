import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/combat_forms.dart' show combatAdvancedRules;
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/npc/combat_presets.dart' show combatImportRecords;
import '../../../logic/npc/combat_settings.dart';
import '../../../logic/npc/health_settings.dart';
import '../../../logic/npc/npc_attributes.dart';
import '../../../logic/page/setting_index.dart';
import '../../../logic/plural.dart';
import '../../../parts/form/attribute_rows.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart' show GroupActs;
import '../loose_rows.dart';
import '../npc_values.dart';
import 'attack_groups.dart';
import 'basic_rows.dart';
import 'combat_form.dart';
import 'health_groups.dart';
import 'rule_groups.dart';
import 'stance_groups.dart';

const String _tab = 'combat', _first = 'Fighting', _attributes = 'Attributes', _other = 'Other fields';
const DocLink _healthDocs = DocLink('08-combat', 'health-and-death');

/// Who an NPC fights, how it takes damage and how it dies. `$` of [file] is
/// the NPC, or the values of a trait group.
class CombatTab extends StatelessWidget {
  const CombatTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?,)>(
        // Trait groups change what counts here.
        read: (Editor editor) => (editor.store.workspace?.documents,),
        also: file,
        // The last module that goes takes the map around it along.
        builder: (BuildContext context, Editor editor, (Object?,) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file)),
      );

  static Widget _tabOf(FileContext file, NpcValues values) {
    final ModuleForm combat = ModuleForm.combat(file, values), health = ModuleForm.health(file, values);
    final bool fights = file.at(combat.path) is JsonMap, lives = file.at(health.path) is JsonMap;
    return TabColumn(<Widget>[
      LooseRows(file, group: _first, paths: <String>[combat.path, health.path, maxHealthPath], also: values, rows: () => basicRows(combat, health, values)),
      if (file.advanced) ...<Widget>[
        if (fights) ...<Widget>[...ruleGroups(combat), ...attackGroups(combat), ...stanceGroups(combat)],
        if (lives) ...healthGroups(health),
        SettingGroup(
          file,
          label: _attributes,
          paths: const <String>[r'$.attributes'],
          also: values.body,
          counts: false,
          summary: () => switch (asMap(file.at(r'$.attributes')).keys.where(_here).length) { 0 => 'Not set', final int set => countOf(set, 'attribute') },
          rows: () => AttributeRows.rows(file, where: _here, bodyType: values.isGroup ? null : values.body),
        ),
        if (_loose(combat, <String>{...combatRootKeys}..removeAll(combatImportRecords)).isNotEmpty || _loose(health, healthKeys.toSet()).isNotEmpty) _others(combat, health),
        if (!file.finding && (file.at(combat.path) != null || file.at(health.path) != null)) _ends(combat, health),
      ],
    ]);
  }

  static bool _here(String id) => attributePlace(id) == AttributePlace.combat;

  /// The keys of a module that no other row shows.
  static List<String> _loose(ModuleForm form, Set<String> known) => <String>[for (final String key in asMap(form.file.at(form.path)).keys) if (!known.contains(key)) key];

  static Widget _others(ModuleForm combat, ModuleForm health) {
    final List<(ModuleForm, String)> keys = <(ModuleForm, String)>[
      for (final String key in _loose(combat, <String>{...combatRootKeys}..removeAll(combatImportRecords))) (combat, key),
      for (final String key in _loose(health, healthKeys.toSet())) (health, key),
    ];
    return SettingGroup(
      combat.file,
      label: _other,
      paths: <String>[for (final (ModuleForm form, String key) in keys) childPath(form.path, key)],
      summary: () => countOf(keys.length, 'value'),
      rows: () => <Widget>[for (final (ModuleForm form, String key) in keys) form.kept(key)],
    );
  }

  static Widget _ends(ModuleForm combat, ModuleForm health) => GroupActs(<Widget>[
        for (final (ModuleForm form, String name) in <(ModuleForm, String)>[(combat, 'combat'), (health, 'health')])
          if (form.file.at(form.path) != null) Button(label: 'Remove $name', variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => form.file.remove(form.path, step: 'remove $name', toast: 'Removed $name')),
      ]);
}

/// The rows of the tab for Find a setting, from the `$` of an NPC.
final List<SettingEntry> combatSettings = _entries();

const Map<String, String> _groups = <String, String>{'targeting': 'Finding targets', 'targetableByMobs': 'Finding targets', 'victimDrops': 'Melee', 'death': deathGroup};

const Map<String, List<String>> _words = <String, List<String>>{
  'enabled': <String>['fight', 'attack', 'guard', 'aggressive'],
  'targets': <String>['enemies', 'attack', 'hostile'],
  'targeting.scanRange': <String>['sight', 'distance', 'notice'],
  'melee.reach': <String>['hit distance'],
  'melee.damage': <String>['strength', 'hit'],
  'pursuit.speed': <String>['chase', 'run', 'fast'],
  'pursuit.leashRange': <String>['territory', 'follow distance'],
  'guard.player': <String>['bodyguard', 'protect'],
  'guard.npc': <String>['bodyguard', 'protect'],
  'killable': <String>['invulnerable', 'immortal', 'god mode', 'damage'],
  'maximumHealth': <String>['hearts', 'hp', 'life'],
  'death.drops': <String>['loot', 'items'],
  'death.experience': <String>['xp', 'orbs'],
  'respawn.afterDeath': <String>['permadeath', 'die', 'come back'],
  'respawn.delayTicks': <String>['respawn time'],
  'invulnerableTicks': <String>['invulnerable', 'hit delay'],
  'regenerate': <String>['heal'],
};

List<SettingEntry> _entries() {
  SettingEntry entry(String module, String path, String place, KeyWords words, String group, {bool advanced = true, String? label, DocLink docs = Docs.combat}) =>
      SettingEntry('$path.$place', label ?? words.label, tab: _tab, group: group, module: module, advanced: advanced, words: _words[place] ?? const <String>[], tip: words.tip.isEmpty ? null : words.tip, docs: docs);
  return <SettingEntry>[
    SettingEntry(combatModulePath, 'Fights', tab: _tab, group: _first, words: _words['enabled']!, tip: combatWords('enabled').tip, docs: Docs.combat),
    entry(combatModule, combatModulePath, 'targets', const KeyWords('Who it fights', 'Attackers only: it fights back and targets no one.'), _first, advanced: false, docs: Docs.combatTargets),
    SettingEntry(healthModulePath, 'Can be hurt', tab: _tab, group: _first, words: _words['killable']!, tip: healthWords('killable').tip, docs: _healthDocs),
    entry(healthModule, healthModulePath, 'maximumHealth', healthWords('maximumHealth'), _first, advanced: false, docs: _healthDocs),
    for (final String section in combatRuleSections)
      for (final String rule in <String>[...combatPlainRules, ...combatAdvancedRules])
        if (section != 'ignores' || !combatScanRules.contains(rule))
          SettingEntry('$combatModulePath.$section.$rule', combatWords('rule.$rule').label, tab: _tab, group: combatWords(section).label, module: combatModule, advanced: true, tip: combatWords('rule.$rule').tip, docs: rule == 'teams' ? Docs.combatTeams : Docs.combatTargets),
    for (final MapEntry<String, List<String>> section in combatSectionKeys.entries)
      if (!combatRuleSections.contains(section.key))
        for (final String key in section.value)
          entry(combatModule, combatModulePath, '${section.key}.$key', combatWords('${section.key}.$key'), _groups[section.key] ?? combatWords(section.key).label, docs: section.key == 'weapons' ? Docs.combatWeaponSwitching : (key == 'lingering' || key == 'effect' ? Docs.combatPotions : Docs.combat)),
    for (final String key in const <String>['targetableByMobs', 'victimDrops']) entry(combatModule, combatModulePath, key, combatWords(key), _groups[key]!),
    for (final String key in damageKeys) entry(healthModule, healthModulePath, key, healthWords(key), 'Damage', docs: _healthDocs),
    for (final String key in const <String>['drops', 'experience', 'dropEquipment']) entry(healthModule, healthModulePath, 'death.$key', healthWords('death.$key'), deathGroup, docs: _healthDocs),
    for (final String key in const <String>['afterDeath', 'delayTicks', 'order', 'points']) entry(healthModule, healthModulePath, 'respawn.$key', healthWords('respawn.$key'), healthWords('respawn').label, docs: _healthDocs),
    ...attributeSettings(AttributePlace.combat, tab: _tab, group: _attributes),
  ];
}
