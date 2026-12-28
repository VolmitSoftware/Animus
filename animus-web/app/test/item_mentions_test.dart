import 'package:animus_editor/logic/item_mentions.dart';
import 'package:test/test.dart';

void main() {
  test('should collect the items a file uses, by id, once each', () {
    final Map<String, Object?> shop = <String, Object?>{
      'id': 'shop:bakery',
      'pages': <Object?>[
        <String, Object?>{
          'name': 'Bread',
          'trade': <String, Object?>{
            '11': <String, Object?>{
              'id': 'bread-for-emerald',
              'item': <String, Object?>{'id': 'minecraft:bread', 'count': 4},
              'needs': <Object?>[<String, Object?>{'item': <String, Object?>{'id': 'minecraft:emerald'}, 'amount': 1}],
              'gives': <Object?>[<String, Object?>{'item': <String, Object?>{'id': 'bread'}, 'amount': 4}],
            },
          },
        },
      ],
    };
    expect(itemMentions(shop), <String>['minecraft:bread', 'minecraft:emerald']);
  });

  test('should read equipment slots, icons and plain item strings, and nothing else', () {
    final Map<String, Object?> npc = <String, Object?>{
      'id': 'baker',
      'type': 'minecraft:player',
      'equipment': <String, Object?>{'main_hand': <String, Object?>{'id': 'minecraft:golden_apple'}},
      'icon': <String, Object?>{'id': 'minecraft:cake'},
      'action': <String, Object?>{'item': 'minecraft:cookie', 'sound': 'minecraft:entity.villager.yes'},
    };
    expect(itemMentions(npc), <String>['minecraft:golden_apple', 'minecraft:cake', 'minecraft:cookie']);
    expect(itemMentions(null), isEmpty);
    expect(itemMentions('minecraft:bread'), isEmpty, reason: 'only values under an item key count');
  });

  test('should name items for the search index', () {
    expect(itemSearchTerms(<String>['minecraft:golden_apple', 'farmers:pie']), <String>['Golden apple', 'Pie']);
  });
}
