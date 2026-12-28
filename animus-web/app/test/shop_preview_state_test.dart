// What the shop preview draws for a state the form cannot show: offers that
// are sold out or need a permission, dimmed with the line the server adds.
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/shop_layout.dart';
import 'package:test/test.dart';

JsonMap _trade(String id, {JsonMap? stock, JsonMap? limit, String? permission}) => <String, Object?>{
      'id': id,
      'type': 'trade',
      'item': <String, Object?>{'id': 'minecraft:bread'},
      'needs': <Object?>[<String, Object?>{'item': <String, Object?>{'id': 'minecraft:emerald'}, 'amount': 2}],
      'gives': <Object?>[<String, Object?>{'item': <String, Object?>{'id': 'minecraft:bread'}, 'amount': 1}],
      'stock': ?stock,
      'limit': ?limit,
      'permission': ?permission,
    };

List<String> _lore(ChestCell cell) => <String>[for (final Object? line in asList(cell.icon['lore'])) if (line is String) line];

void main() {
  test('should number slots from 1 for people', () {
    expect(slotLabel(0), 'Slot 1');
    expect(slotLabel(26), 'Slot 27');
  });

  group('offers a player cannot take', () {
    final JsonMap limited = <String, Object?>{
      'id': 'town:market',
      'pages': <Object?>[
        <String, Object?>{
          'rows': 3,
          'trade': <String, Object?>{
            '0': _trade('plain'),
            '1': _trade('stocked', stock: <String, Object?>{'maximum': 8}),
            '2': _trade('limited', limit: <String, Object?>{'perPlayer': 3}),
            '3': _trade('locked', permission: 'town.vip'),
          },
        },
      ],
    };
    final ChestLayout layout = layoutShop(limited, page: 0, mode: 'trade');

    test('should dim sold-out offers and say what the server says', () {
      final ChestLayout shown = shopShownAs(layout, limited, soldOut: true, noPermission: false);
      expect(shown.cell(0).hidden, isFalse);
      expect(shown.cell(1).hidden, isTrue);
      expect(_lore(shown.cell(1)), contains('&7Stock: &f0'));
      expect(_lore(shown.cell(1)), isNot(contains('&7Stock: &f8')));
      expect(shown.cell(2).hidden, isTrue);
      expect(_lore(shown.cell(2)), contains('&7Limit: &f3/3'));
      expect(shown.cell(3).hidden, isFalse);
      expect(shown.cell(9).source, ChestCellSource.empty);
    });

    test('should dim offers that need a permission the player lacks', () {
      final ChestLayout shown = shopShownAs(layout, limited, soldOut: false, noPermission: true);
      expect(<bool>[for (int slot = 0; slot < 4; slot++) shown.cell(slot).hidden], <bool>[false, false, false, true]);
      expect(_lore(shown.cell(3)).last, '&cNeeds permission');
    });

    test('should leave the window as it is when no state is picked', () {
      expect(identical(shopShownAs(layout, limited, soldOut: false, noPermission: false), layout), isTrue);
    });
  });
}
