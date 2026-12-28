import 'package:animus_editor/logic/inspect/behavior_summary.dart';
import 'package:animus_editor/logic/inspect/behavior_words.dart';
import 'package:animus_editor/logic/inspect/goods_words.dart';
import 'package:test/test.dart';

void main() {
  test('should read a behavior id as a name with its acronyms upper case', () {
    expect(behaviorTitle('denizen:npc_dialogue_intercept'), 'NPC dialogue intercept');
    expect(behaviorTitle('town:open-gui'), 'Open GUI');
    expect(behaviorTitle('town:guard-talk'), 'Guard talk');
  });

  test('should name a capability in plain words', () {
    expect(capabilityWords('animus:actionbar'), 'Action bar');
    expect(capabilityWords('animus:play-sound'), 'Play sound');
  });

  group('timer words', () {
    test('should say how often a timer runs in the largest whole unit', () {
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 20}), 'Every second');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 40}), 'Every 2 seconds');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 30}), 'Every 1.5 seconds');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 1200}), 'Every minute');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 6000}), 'Every 5 minutes');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 72000}), 'Every hour');
      expect(triggerWords(<String, Object?>{'event': 'timer', 'intervalTicks': 7}), 'Every 7 ticks');
    });

    test('should fall back to the event words without an interval', () {
      expect(triggerWords(<String, Object?>{'event': 'timer'}), 'On a timer');
    });
  });

  test('should tell the two sides of a trigger apart', () {
    String words(String event, Map<String, Object?> more) => triggerWords(<String, Object?>{'event': event, ...more});
    expect(words('proximity', const <String, Object?>{'phase': 'enter'}), 'Player nearby');
    expect(words('proximity', const <String, Object?>{'phase': 'leave'}), 'Player walks away');
    expect(words('damage', const <String, Object?>{'players': false}), 'When hurt by no player');
    expect(words('waypoint', const <String, Object?>{'waypoint': 2}), 'At route point 2');
    expect(words('waypoint', const <String, Object?>{'waypoint': -1}), 'At a route point');
  });

  group('goods', () {
    String item(String id) => id.split(':').last;

    test('should tell a price with what counts of its items', () {
      const Map<String, Object?> cost = <String, Object?>{
        'money': 5,
        'levels': 1,
        'items': <Object?>[
          <String, Object?>{
            'item': <String, Object?>{'id': 'minecraft:emerald', 'count': 1},
            'amount': 3,
          },
        ],
      };
      expect(priceWords(cost, item: item), '5 money, 1 level, 3 emerald');
      expect(priceWords(<String, Object?>{...cost, 'match': 'material'}, item: item), '5 money, 1 level, 3 emerald, of any name and data');
    });

    test('should tell a gift by its own fields and as a stack alike', () {
      const Map<String, Object?> loaf = <String, Object?>{
        'item': 'minecraft:bread',
        'amount': 2,
        'name': 'Loaf',
        'lore': <Object?>['Warm'],
        'enchantments': <String, Object?>{'minecraft:sharpness': 2},
      };
      expect(giftWords(loaf, item: item), '2 bread named Loaf, sharpness 2, lore Warm');
      expect(giftWords(const <String, Object?>{'stack': loaf}, item: item), giftWords(loaf, item: item));
      expect(giftWords(const <String, Object?>{'item': ''}, item: item), '');
      expect(
        giftWords(const <String, Object?>{
          'item': 'bread',
          'name': '&6Warm <b>loaf</b>',
          'lore': <Object?>['&7Fresh'],
        }, item: item),
        '1 bread named Warm loaf, lore Fresh',
      );
    });
  });

  group('sound names', () {
    test('should name a sound in plain words without its namespace or registry folder', () {
      expect(soundName('minecraft:block.note_block.chime'), 'Note block chime');
      expect(soundName('entity.villager.ambient'), 'Villager ambient');
      expect(soundName('minecraft:item.armor.equip_iron'), 'Armor equip iron');
      expect(soundName('ui.button.click'), 'Button click');
      expect(soundName('ambient.cave'), 'Cave');
      expect(soundName('town:bell'), 'Bell');
    });

    test('should group sounds by what makes them', () {
      expect(soundGroup('block.note_block.chime'), 'Blocks');
      expect(soundGroup('minecraft:entity.villager.ambient'), 'Creatures');
      expect(soundGroup('item.armor.equip_iron'), 'Items');
      expect(soundGroup('ambient.cave'), 'Other');
    });
  });
}
