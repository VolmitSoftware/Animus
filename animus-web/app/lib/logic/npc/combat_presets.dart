/// The Combat tab's Simple part: whether the NPC fights, who it fights as a
/// preset, whether it can be hurt; and the settings Simple does not show,
/// which it counts ("n advanced settings"). Every edit here keeps the keys
/// it does not own.
library;

import '../gui/gui_json.dart';
import '../inspect/typed_values.dart' show removeEntry;

/// Who the NPC fights, as Simple offers it. [custom] is any other rule set.
enum CombatPreset {
  attackers('Attackers only'),
  monsters('Monsters'),
  players('Players'),
  monstersAndPlayers('Monsters and players'),
  custom('Custom');

  const CombatPreset(this.label);

  final String label;
}

/// The `targets.categories` each preset writes, in the schema's order.
const Map<CombatPreset, List<String>> _presetCategories = <CombatPreset, List<String>>{
  CombatPreset.monsters: <String>['monsters'],
  CombatPreset.players: <String>['players'],
  CombatPreset.monstersAndPlayers: <String>['players', 'monsters'],
};

/// The preset [targets] (the combat module's `targets`) is: no rules is
/// [CombatPreset.attackers] (it fights back and targets nothing), one
/// `categories` list of monsters and/or players a category preset, anything
/// else [CombatPreset.custom].
CombatPreset combatPresetOf(Object? targets) {
  if (targets == null) return CombatPreset.attackers;
  if (targets is! Map<String, Object?>) return CombatPreset.custom;
  if (targets.isEmpty) return CombatPreset.attackers;
  final Object? categories = targets['categories'];
  if (targets.length != 1 || categories is! List<Object?> || categories.any((Object? item) => item is! String)) return CombatPreset.custom;
  final Set<String> picked = <String>{for (final Object? item in categories) item! as String};
  if (picked.length != categories.length) return CombatPreset.custom;
  for (final MapEntry<CombatPreset, List<String>> preset in _presetCategories.entries) {
    if (preset.value.length == picked.length && preset.value.every(picked.contains)) return preset.key;
  }
  return CombatPreset.custom;
}

/// [module] with the target rules of [preset]; [CombatPreset.custom] changes nothing.
JsonMap withCombatPreset(JsonMap module, CombatPreset preset) {
  if (preset == CombatPreset.custom) return module;
  final List<String>? categories = _presetCategories[preset];
  if (categories == null) return removeEntry(module, 'targets');
  return <String, Object?>{
    ...module,
    'targets': <String, Object?>{'categories': <Object?>[...categories]},
  };
}

/// Whether the combat module [module] runs: only a literal `enabled: true` does.
bool combatFights(Object? module) => module is Map<String, Object?> && module['enabled'] == true;

/// Whether the health module [module] lets the NPC be hurt.
bool healthCanBeHurt(Object? module) => module is Map<String, Object?> && module['killable'] == true;

/// [module] with [flag] on or off. On starts the module when there is none.
/// Off drops a module that holds nothing else and writes false otherwise, so
/// its settings stay. A module that is not an object is left alone.
Object? _withFlag(Object? module, String flag, bool on) {
  if (module == null) return on ? <String, Object?>{flag: true} : null;
  if (module is! Map<String, Object?>) return module;
  if (!on && module.keys.every((String key) => key == flag)) return null;
  return <String, Object?>{...module, flag: on};
}

/// The combat module with fighting on or off (see [_withFlag]).
Object? withFights(Object? module, bool on) => _withFlag(module, 'enabled', on);

/// The health module with "can be hurt" on or off (see [_withFlag]).
Object? withCanBeHurt(Object? module, bool on) => _withFlag(module, 'killable', on);

/// Imported records the combat module keeps as written: bookkeeping, not
/// settings.
const List<String> combatImportRecords = <String>['preservedSettings', 'historicalStatistics', 'migrationReport'];
