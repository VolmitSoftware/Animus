/// The NPC health module `modules["animus:health"]`: health, armor, death,
/// drops and respawn, with or without combat AI. Its field lists and the
/// edits behind its editor. A combat NPC without it cannot be hurt.
library;

import '../gui/gui_json.dart';
import 'combat_forms.dart' show withModuleField;

const String healthModule = 'animus:health';

/// Keys the module object accepts.
const List<String> healthKeys = <String>[
  'killable',
  'maximumHealth',
  'armor',
  'armorFromEquipment',
  'invulnerableTicks',
  'knockback',
  'regenerate',
  'regenerateTicks',
  'sources',
  'attackerPermission',
  'showHealth',
  'protectFromRange',
  'protectedFromIgnored',
  'death',
  'respawn',
  'dead',
];

/// What may hurt the NPC: attacks and explosions, then the environment, which counts only when listed.
const List<String> healthSources = <String>['players', 'mobs', 'npcs', 'projectiles', 'explosions', 'fire', 'lava', 'fall'];

/// The sources a module without `sources` takes: every attack and explosions, nothing from the environment.
const List<String> healthAttackSources = <String>['players', 'mobs', 'npcs', 'projectiles', 'explosions'];

const List<String> healthAfterDeath = <String>['respawn', 'permadeath', 'delete'];
const List<String> healthOrders = <String>['in_order', 'random', 'nearest'];

/// [module] with exactly [chosen] hurting it. Every attack and nothing else
/// is the default, so it removes `sources`; nothing at all is an empty list.
JsonMap withHealthSources(JsonMap module, Set<String> chosen) {
  final bool plain = chosen.length == healthAttackSources.length && healthAttackSources.every(chosen.contains);
  if (plain) return withModuleField(module, const <JsonStep>['sources'], null);
  return <String, Object?>{
    ...module,
    'sources': <String>[
      for (final String name in healthSources)
        if (chosen.contains(name)) name,
    ],
  };
}

JsonMap newHealthDrop([String item = 'minecraft:iron_ingot']) => <String, Object?>{
  'item': <String, Object?>{'id': item},
};

/// [module] alive again: `dead` removed.
JsonMap revivedHealth(JsonMap module) => <String, Object?>{
  for (final MapEntry<String, Object?> entry in module.entries)
    if (entry.key != 'dead') entry.key: entry.value,
};
