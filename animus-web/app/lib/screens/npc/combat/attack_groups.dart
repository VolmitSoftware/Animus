import 'package:arcane_ui/arcane_ui.dart';

import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../../logic/npc/combat_forms.dart';
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/npc/combat_settings.dart';
import '../../../logic/plural.dart';
import '../../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../../parts/form/number_field.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/items/item_picker.dart';
import '../../../parts/pick/pick_field.dart';
import 'combat_form.dart';
import 'item_map_row.dart';

/// The number that counts at [place], as it is read in a summary.
String _number(ModuleForm form, String section, String key) => jsonNumber(asDouble(form.counting('$section.$key')) ?? combatRange(section, key)!.fallback.toDouble()).toString();

/// How it finds a target and how it hits it.
List<Widget> attackGroups(ModuleForm form) => <Widget>[
      form.group(
        'Finding targets',
        sections: const <String>['targeting', 'targetableByMobs'],
        summary: () => 'Range ${_number(form, 'targeting', 'scanRange')}',
        rows: () => <Widget>[
          ...form.section(
            'targeting',
            () => <Widget>[
              form.ranged('targeting', 'scanRange', unit: 'blocks'),
              for (final String key in const <String>['scanIntervalTicks', 'reactionTicks', 'memoryTicks']) form.ranged('targeting', key),
              form.choice('targeting.lineOfSight', options: combatLineOfSight, labels: combatLineOfSightLabels, standard: 'required'),
              ...form.toggles('targeting'),
            ],
          ),
          form.toggle('targetableByMobs'),
        ],
      ),
      form.group(
        combatWords('melee').label,
        sections: const <String>['melee', 'victimDrops'],
        summary: () => form.counting('melee.enabled') == false ? 'Off' : (form.counting('melee.fromEquipment') == true ? 'Held weapon' : 'Damage ${_number(form, 'melee', 'damage')}'),
        rows: () => <Widget>[
          ...form.section(
            'melee',
            () => <Widget>[
              ...form.toggles('melee', only: const <String>{'enabled'}),
              form.ranged('melee', 'damage'),
              form.ranged('melee', 'reach', unit: 'blocks'),
              form.ranged('melee', 'cooldownTicks'),
              form.ranged('melee', 'knockback'),
              ...form.toggles('melee', without: const <String>{'enabled'}),
              _weaponDamage(form),
            ],
          ),
          form.toggle('victimDrops', standard: true),
        ],
      ),
      form.group(
        combatWords('ranged').label,
        sections: const <String>['ranged'],
        summary: () => form.counting('ranged.enabled') != true ? 'Off' : '${_weapon(form)}, damage ${_number(form, 'ranged', 'damage')}',
        rows: () => form.section('ranged', () => _ranged(form)),
      ),
      form.group(
        combatWords('weapons').label,
        sections: const <String>['weapons'],
        summary: () {
          final int items = asMap(form.counting('weapons.redirects')).length;
          return form.counting('weapons') == null ? null : <String>[if (form.counting('weapons.autoswitch') == true) 'Switches', if (items > 0) countOf(items, 'stand-in')].join(', ');
        },
        rows: () => form.section(
          'weapons',
          () => <Widget>[
            ...form.toggles('weapons'),
            ItemMapRow(
              form,
              'weapons.redirects',
              addLabel: 'Add stand-in',
              blank: 'minecraft:bow',
              max: combatMaxRedirects,
              between: 'fights as',
              second: (int index, String item, Object? value, ValueChanged<Object?> onChanged) => value is! String
                  ? null
                  : StyledBox(styles: const <BoxStyle>[_pick], children: <Widget>[ItemPicker(value: value, label: 'Item ${index + 1} fights as', first: commonWeapons, required: true, onChanged: onChanged)]),
            ),
          ],
        ),
      ),
    ];

const BoxStyle _pick = BoxStyle(grow: 1, shrink: 1, basis: Length.px(150), minWidth: Length.zero);

String _weapon(ModuleForm form) {
  final String weapon = asString(form.counting('ranged.weapon')) ?? 'arrow';
  return combatWeaponLabels[weapon] ?? weapon;
}

Widget _weaponDamage(ModuleForm form) {
  final CombatRange range = combatRange('weaponDamage', '*')!;
  return ItemMapRow(
    form,
    'melee.weaponDamage',
    addLabel: 'Add weapon',
    blank: range.fallback,
    max: 64,
    second: (int index, String item, Object? value, ValueChanged<Object?> onChanged) => value is! num
        ? null
        : NumberField(
            label: 'Item ${index + 1}, damage',
            value: value.toDouble(),
            min: range.minimum.toDouble(),
            max: range.maximum.toDouble(),
            required: true,
            width: 110,
            unit: 'damage',
            onChanged: (double? next) {
              if (next != null) onChanged(jsonNumber(next));
            },
          ),
  );
}

List<Widget> _ranged(ModuleForm form) {
  final Object? weapon = form.counting('ranged.weapon'), effect = form.read('ranged.effect');
  return <Widget>[
    ...form.toggles('ranged', only: const <String>{'enabled'}),
    form.choice(
      'ranged.weapon',
      options: combatWeapons,
      labels: combatWeaponLabels,
      standard: 'arrow',
      // A potion needs an effect, and nothing else has one.
      onChanged: (String next) => form.write('ranged', withRangedWeapon(asMap(form.readLatest('ranged')), next.isEmpty || next == 'arrow' && !form.winsOver('ranged.weapon') ? null : next), 'change weapon'),
    ),
    if (weapon == 'potion' && (effect == null || effect is JsonMap)) ...<Widget>[
      _effect(form),
      form.ranged('effect', 'amplifier', place: 'ranged.effect.amplifier'),
      form.ranged('effect', 'durationTicks', place: 'ranged.effect.durationTicks'),
    ] else if (effect != null)
      form.kept('ranged.effect'),
    if (weapon == 'potion' || form.read('ranged.lingering') != null) form.toggle('ranged.lingering'),
    form.ranged('ranged', 'damage'),
    form.ranged('ranged', 'range', unit: 'blocks'),
    form.ranged('ranged', 'minimumRange', unit: 'blocks'),
    for (final String key in const <String>['cooldownTicks', 'velocity', 'inaccuracy', 'knockback']) form.ranged('ranged', key),
    ...form.toggles('ranged', without: const <String>{'enabled'}),
  ];
}

/// The effect of a thrown potion.
Widget _effect(ModuleForm form) {
  const String place = 'ranged.effect.id';
  final String effect = asString(form.read(place)) ?? '';
  final String label = combatWords('ranged.effect').label;
  return SettingRow(
    form.file,
    form.at(place),
    label: label,
    tip: '${combatWords('ranged.effect').tip} Key: $place',
    control: (String id) => PickField<String>(
      id: id,
      label: label,
      value: effect,
      shown: effect.isEmpty ? null : idName(effect),
      picks: () => <Pick<String>>[
        for (final String each in form.file.editor.names.sources.registry(RegistryKind.effect)) Pick<String>(each, idName(each), group: combatHelpfulEffects.contains(each) ? 'Helpful, never an attack' : 'Attack', detail: each, words: <String>[each]),
      ],
      typed: (String text) => RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$').hasMatch(text) ? text : null,
      onPicked: (String next) => form.write(place, next, changeStep(label)),
    ),
  );
}
