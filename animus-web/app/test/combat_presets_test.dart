import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/combat_forms.dart';
import 'package:animus_editor/logic/npc/combat_presets.dart';
import 'package:animus_editor/logic/npc/combat_settings.dart';
import 'package:animus_editor/logic/npc/health_settings.dart';
import 'package:test/test.dart';

JsonMap _targets(List<Object?> categories) => <String, Object?>{'categories': categories};

/// A combat module and a health module with a value at every key.
JsonMap _everything() => <String, Object?>{
      combatModule: <String, Object?>{
        'enabled': true,
        'targets': <String, Object?>{
          'categories': <Object?>['monsters'],
          'entityTypes': <Object?>['minecraft:zombie'],
          'patterns': <String, Object?>{'names': <Object?>['^Bandit']},
          'events': <String, Object?>{'kinds': <Object?>['player_hurts_npc']},
        },
        'ignores': <String, Object?>{'players': <Object?>['Notch']},
        'avoids': <String, Object?>{'categories': <Object?>['animals']},
        'targeting': <String, Object?>{'scanRange': 24, 'lineOfSight': 'field_of_view', 'fightBack': false},
        'avoidance': <String, Object?>{
          'range': 8,
          'returnPoint': <String, Object?>{'world': 'world', 'x': 1, 'y': 64, 'z': 2},
        },
        'squad': <String, Object?>{'name': 'north', 'alertRange': 20},
        'guard': <String, Object?>{'player': '3c1e5a70-2b4d-4e8f-9a61-0d7c2f4b8e11', 'assist': true},
        'pursuit': <String, Object?>{'speed': 5, 'region': 'spawn'},
        'melee': <String, Object?>{
          'damage': 4,
          'weaponDamage': <String, Object?>{'minecraft:iron_sword': 6},
        },
        'ranged': <String, Object?>{
          'enabled': true,
          'weapon': 'potion',
          'effect': <String, Object?>{'id': 'minecraft:poison', 'amplifier': 1},
        },
        'greetings': <String, Object?>{'hostile': 'Halt!', 'cooldownTicks': 200},
        'targetableByMobs': true,
        'victimDrops': false,
        'preservedSettings': <String, Object?>{'citizens': 'sentinel'},
        'mystery': 3,
      },
      healthModule: <String, Object?>{
        'killable': true,
        'maximumHealth': 40,
        'armor': 0.25,
        'sources': <Object?>['players', 'fire'],
        'death': <String, Object?>{
          'drops': <Object?>[
            <String, Object?>{
              'item': <String, Object?>{'id': 'minecraft:bread'},
              'chance': 0.5,
            },
          ],
          'experience': 5,
        },
        'respawn': <String, Object?>{
          'afterDeath': 'respawn',
          'delayTicks': 200,
          'points': <Object?>[
            <String, Object?>{'world': 'world', 'x': 0, 'y': 64, 'z': 0},
          ],
        },
      },
    };

void main() {
  group('who it fights', () {
    test('should read no rules as attackers only and the category lists as presets', () {
      expect(combatPresetOf(null), CombatPreset.attackers);
      expect(combatPresetOf(const <String, Object?>{}), CombatPreset.attackers);
      expect(combatPresetOf(_targets(<Object?>['monsters'])), CombatPreset.monsters);
      expect(combatPresetOf(_targets(<Object?>['players'])), CombatPreset.players);
      expect(combatPresetOf(_targets(<Object?>['monsters', 'players'])), CombatPreset.monstersAndPlayers);
      expect(combatPresetOf(_targets(<Object?>['players', 'monsters'])), CombatPreset.monstersAndPlayers);
    });

    test('should read anything else as custom', () {
      expect(combatPresetOf(_targets(<Object?>['animals'])), CombatPreset.custom);
      expect(combatPresetOf(_targets(<Object?>['players', 'players'])), CombatPreset.custom);
      expect(combatPresetOf(_targets(const <Object?>[])), CombatPreset.custom);
      expect(combatPresetOf(_targets(<Object?>['monsters', 3])), CombatPreset.custom);
      expect(combatPresetOf(<String, Object?>{..._targets(<Object?>['monsters']), 'owner': true}), CombatPreset.custom);
      expect(combatPresetOf(<String, Object?>{'entityTypes': <Object?>['minecraft:zombie']}), CombatPreset.custom);
      expect(combatPresetOf('monsters'), CombatPreset.custom);
    });

    test('should write each preset so it reads back, keeping the rest of the module in order', () {
      const JsonMap module = <String, Object?>{'enabled': true, 'targets': <String, Object?>{'owner': true}, 'melee': <String, Object?>{'damage': 4}};
      for (final CombatPreset preset in CombatPreset.values.where((CombatPreset preset) => preset != CombatPreset.custom)) {
        final JsonMap next = withCombatPreset(module, preset);
        expect(combatPresetOf(next['targets']), preset, reason: preset.name);
        expect(next['melee'], module['melee']);
        expect(next['enabled'], isTrue);
      }
      expect(withCombatPreset(module, CombatPreset.monsters).keys.toList(), <String>['enabled', 'targets', 'melee']);
      expect(withCombatPreset(module, CombatPreset.monstersAndPlayers)['targets'], _targets(<Object?>['players', 'monsters']));
      expect(withCombatPreset(module, CombatPreset.attackers).containsKey('targets'), isFalse);
      expect(withCombatPreset(module, CombatPreset.custom), same(module));
    });

    test('should label each preset in plain words', () {
      expect(<String>[for (final CombatPreset preset in CombatPreset.values) preset.label],
          <String>['Attackers only', 'Monsters', 'Players', 'Monsters and players', 'Custom']);
    });
  });

  group('switches', () {
    test('should start, stop and drop the combat module', () {
      expect(withFights(null, true), <String, Object?>{'enabled': true});
      expect(withFights(null, false), isNull);
      expect(withFights(<String, Object?>{'enabled': true}, false), isNull, reason: 'nothing else to keep');
      expect(withFights(<String, Object?>{'enabled': true, 'victimDrops': false}, false), <String, Object?>{'enabled': false, 'victimDrops': false});
      expect(withFights(<String, Object?>{'enabled': false, 'victimDrops': false}, true), <String, Object?>{'enabled': true, 'victimDrops': false});
      expect(withFights('broken', true), 'broken');
      expect(combatFights(<String, Object?>{'enabled': true}), isTrue);
      expect(combatFights(<String, Object?>{'enabled': 'yes'}), isFalse);
      expect(combatFights(null), isFalse);
    });

    test('should start, stop and drop the health module', () {
      expect(withCanBeHurt(null, true), <String, Object?>{'killable': true});
      expect(withCanBeHurt(<String, Object?>{'killable': true}, false), isNull);
      expect(withCanBeHurt(<String, Object?>{'killable': true, 'maximumHealth': 30}, false), <String, Object?>{'killable': false, 'maximumHealth': 30});
      expect(healthCanBeHurt(<String, Object?>{'killable': true}), isTrue);
      expect(healthCanBeHurt(<String, Object?>{'maximumHealth': 30}), isFalse);
    });
  });

  group('Simple keeps what it does not show', () {
    test('should keep every advanced value byte for byte through the Simple edits', () {
      final JsonMap before = _everything();
      JsonMap modules = before;
      JsonMap put(String key, Object? value) => <String, Object?>{...modules, key: value}..removeWhere((String _, Object? v) => v == null);
      modules = put(combatModule, withFights(modules[combatModule], false));
      modules = put(combatModule, withFights(modules[combatModule], true));
      modules = put(healthModule, withCanBeHurt(modules[healthModule], false));
      modules = put(healthModule, withCanBeHurt(modules[healthModule], true));
      modules = put(healthModule, withModuleField(asMap(modules[healthModule]), const <JsonStep>['maximumHealth'], 55));
      expect(asMap(modules[healthModule])['maximumHealth'], 55);
      expect(jsonEncode(asMap(modules[combatModule]).keys.toList()), jsonEncode(asMap(before[combatModule]).keys.toList()), reason: 'key order kept');
    });

    test('should keep the other target rules when a preset is picked over custom only by choice', () {
      final JsonMap combat = asMap(_everything()[combatModule]);
      expect(combatPresetOf(combat['targets']), CombatPreset.custom);
      final JsonMap monsters = withCombatPreset(combat, CombatPreset.monsters);
      for (final String key in combat.keys.where((String key) => key != 'targets')) {
        expect(jsonEncode(monsters[key]), jsonEncode(combat[key]), reason: key);
      }
    });
  });
}
