import 'package:animus_editor/logic/item_ids.dart';
import 'package:test/test.dart';

void main() {
  group('item names', () {
    test('should name an item by its key in sentence case', () {
      expect(itemName('minecraft:golden_apple'), 'Golden apple');
      expect(itemName('minecraft:emerald'), 'Emerald');
      expect(itemName('mymod:tools/ruby_pick'), 'Tools ruby pick');
    });
    test('should know the items that the game has pictures of', () {
      expect(vanillaItemKey('minecraft:golden_apple'), 'golden_apple');
      expect(vanillaItemKey(' Emerald '), 'emerald');
      expect(vanillaItemKey('mymod:ruby'), isNull);
      expect(vanillaItemKey('{shop.icon}'), isNull);
      expect(vanillaItemKey(''), isNull);
    });
  });
}
