import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/named_ids.dart' show idName;
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/npc/health_settings.dart';
import '../../../logic/plural.dart';
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/items/item_icon.dart';
import '../../../parts/items/item_row.dart';
import 'combat_form.dart';
import 'list_rows.dart';
import 'place_rows.dart';

const String deathGroup = 'Death and drops';

/// The keys of the health module that say how a hit lands.
const List<String> damageKeys = <String>[
  'armor',
  'armorFromEquipment',
  'invulnerableTicks',
  'knockback',
  'regenerate',
  'regenerateTicks',
  'protectFromRange',
  'sources',
  'protectedFromIgnored',
  'showHealth',
  'attackerPermission',
];

const int _maxDrops = 32, _maxPoints = 16;

/// What hurts it, what it drops and where it comes back.
List<Widget> healthGroups(ModuleForm form) => <Widget>[
      form.group(
        'Damage',
        sections: damageKeys,
        summary: () => switch (asDouble(form.counting('armor'))) { final double armor when armor > 0 => 'Armor ${jsonNumber(armor)}', _ => null },
        rows: () => <Widget>[
          form.number('armor', standard: 0, min: 0, max: 1),
          form.toggle('armorFromEquipment'),
          form.number('invulnerableTicks', standard: 10, min: 0, max: 100, whole: true),
          form.toggle('knockback', standard: true),
          form.toggle('regenerate'),
          if (form.counting('regenerate') == true || form.read('regenerateTicks') != null) form.number('regenerateTicks', standard: 100, min: 1, max: 72000, whole: true),
          form.number('protectFromRange', standard: 0, min: 0, max: 256, unit: 'blocks'),
          _sources(form),
          form.toggle('protectedFromIgnored'),
          form.toggle('showHealth'),
          form.text('attackerPermission'),
        ],
      ),
      form.group(
        deathGroup,
        sections: const <String>['death'],
        summary: () {
          final int drops = asList(form.counting('death.drops')).length;
          return <String>[drops == 0 ? 'No drops' : countOf(drops, 'drop'), if (asInt(form.counting('death.experience')) case final int points when points > 0) '$points experience'].join(', ');
        },
        rows: () => form.section(
          'death',
          () => <Widget>[
            _drops(form),
            form.number('death.experience', standard: 0, min: 0, max: 10000, whole: true),
            form.toggle('death.dropEquipment'),
          ],
        ),
      ),
      form.group(
        healthWords('respawn').label,
        sections: const <String>['respawn'],
        summary: () => _respawns(form),
        rows: () => form.section('respawn', () => _respawn(form)),
      ),
    ];

/// Attacks count while nothing is set, the world around it only when picked.
Widget _sources(ModuleForm form) => ChecksRow(
      form,
      'sources',
      options: <String, String>{for (final String each in healthSources) each: healthSourceLabels[each] ?? each},
      unset: healthAttackSources.toSet(),
      onChanged: (Set<String> next) => form.file.latest.edit(form.path, withHealthSources(asMap(form.file.latest.at(form.path)), next), step: 'change what hurts it'),
    );

Widget _drops(ModuleForm form) {
  const String place = 'death.drops';
  final Object? raw = form.read(place);
  if (raw != null && raw is! List<Object?>) return form.kept(place);
  final String path = form.at(place);
  return OrderedRows(
    form.file,
    path,
    label: healthWords(place).label,
    noun: 'drop',
    max: _maxDrops,
    also: form.file.advanced,
    nothing: 'No drops',
    blank: newHealthDrop,
    item: (int index, Object? value) {
      final JsonMap drop = asMap(value), item = asMap(drop['item']);
      final String id = asString(item['id']) ?? '';
      return OrderedItem(
        _dropWords(drop),
        leading: id.isEmpty ? null : ItemIcon(id),
        body: value is! JsonMap
            ? null
            : () => WorkProperties(depth: 1, children: <Widget>[
                  ItemRow(form.file, '$path[$index].item', label: 'Item', required: true, given: true, first: const <String>['minecraft:iron_ingot', 'minecraft:gold_ingot', 'minecraft:emerald', 'minecraft:diamond', 'minecraft:bread', 'minecraft:bone', 'minecraft:rotten_flesh', 'minecraft:arrow']),
                  NumberRow(form.file, '$path[$index].maxCount', label: healthWords('drop.maxCount').label, tip: healthWords('drop.maxCount').tip, min: 1, max: 99, whole: true, placeholder: 'Same'),
                  NumberRow(form.file, '$path[$index].chance', label: healthWords('drop.chance').label, tip: healthWords('drop.chance').tip, min: 0, max: 1, step: .05, standard: 1),
                ]),
      );
    },
  );
}

/// "Iron ingot, 1 to 3, 50 %".
String _dropWords(JsonMap drop) {
  final JsonMap item = asMap(drop['item']);
  final String id = asString(item['id']) ?? '';
  final int count = asInt(item['count']) ?? 1;
  final int? most = asInt(drop['maxCount']);
  final double chance = asDouble(drop['chance']) ?? 1;
  return <String>[
    id.isEmpty ? 'No item' : idName(id),
    if (most != null && most != count) '$count to $most' else if (count != 1) '$count',
    if (chance != 1) '${jsonNumber((chance * 1000).roundToDouble() / 10)} %',
  ].join(', ');
}

bool _comesBack(ModuleForm form) => !const <String>{'permadeath', 'delete'}.contains(form.counting('respawn.afterDeath'));

String _respawns(ModuleForm form) {
  final Object after = form.counting('respawn.afterDeath') ?? 'respawn';
  if (!_comesBack(form)) return healthAfterDeathLabels[after] ?? '$after';
  final int points = asList(form.counting('respawn.points')).length;
  return <String>['After ${ticksAsTime(asDouble(form.counting('respawn.delayTicks')) ?? 100)}', if (points > 0) countOf(points, 'point')].join(', ');
}

List<Widget> _respawn(ModuleForm form) => <Widget>[
      form.choice('respawn.afterDeath', options: healthAfterDeath, labels: healthAfterDeathLabels, standard: 'respawn'),
      if (_comesBack(form)) ...<Widget>[
        form.number('respawn.delayTicks', standard: 100, min: 0, max: 72000, whole: true),
        if (asList(form.read('respawn.points')).length > 1 || form.read('respawn.order') != null) form.choice('respawn.order', options: healthOrders, labels: healthOrderLabels, standard: 'in_order'),
        SpotList(form, 'respawn.points', max: _maxPoints),
      ],
    ];
