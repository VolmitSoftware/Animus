import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart';
import 'package:animus_editor/logic/gui/play/window_visit.dart';
import 'package:animus_editor/logic/gui/shop_offers.dart';
import 'package:animus_editor/logic/gui/shop_viewer.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

JsonMap goods(String id, int amount) => <String, Object?>{
  'item': <String, Object?>{'id': id},
  'amount': amount,
};

JsonMap entry(String id, String type, String item, {int count = 1, JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'id': id,
  'type': type,
  'item': <String, Object?>{'id': item, 'count': count},
  ...more,
};

JsonMap shop(JsonMap page, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'id': 'town:baker',
  'title': 'Bakery',
  'style': 'chest',
  'modes': <Object?>['buy', 'sell', 'trade'],
  'pages': <Object?>[page],
  ...more,
};

WindowVisit visitOf(JsonMap json, {String? style, bool rich = true}) =>
    WindowVisit.shop('town:baker', json, find: (DocumentKind kind, String id) => null, style: style, rich: rich);

String said(WindowVisit visit) => '${visit.events.lastWhere((StageEvent event) => event.kind == 'message' && event.values['to'] == 'player').values['text']}';
int has(WindowVisit visit, String id) => visit.player.count(WindowItem(id));

void main() {
  test('a purchase takes the money, hands the goods over and says so', () {
    final WindowVisit visit = visitOf(
      shop(<String, Object?>{
        'buy': <String, Object?>{
          '0': entry('bread', 'buy', 'minecraft:bread', count: 4, more: <String, Object?>{'price': 10, 'allowStack': true}),
        },
      }),
    );
    visit.click(0, GuiClick.left);
    expect((visit.player.money, has(visit, 'minecraft:bread')), (990, 4));
    expect(said(visit), '&aBought 4x Bread for 10.');
    visit.click(0, GuiClick.shiftLeft);
    expect((visit.player.money, has(visit, 'minecraft:bread')), (830, 68), reason: 'Shift buys a stack: 64 for 160');
  });

  test('a limit and a stock run out, in the lore as well', () {
    final WindowVisit visit = visitOf(
      shop(<String, Object?>{
        'buy': <String, Object?>{
          '0': entry(
            'cake',
            'buy',
            'minecraft:cake',
            more: <String, Object?>{
              'price': 1,
              'limit': <String, Object?>{'perPlayer': 1},
            },
          ),
          '1': entry(
            'pie',
            'buy',
            'minecraft:pumpkin_pie',
            more: <String, Object?>{
              'price': 1,
              'stock': <String, Object?>{'maximum': 1},
            },
          ),
        },
      }),
    );
    visit
      ..click(0, GuiClick.left)
      ..click(0, GuiClick.left);
    expect(said(visit), '&cYou have reached the limit for 1x Cake.');
    expect(visit.chest!.cell(0).item!.lore, contains('§7Limit: §f1/1'));
    visit
      ..click(1, GuiClick.left)
      ..click(1, GuiClick.left);
    expect(said(visit), '&c1x Pumpkin Pie is out of stock.');
    expect(visit.player.money, 998);
  });

  test('a trade needs its goods, and nothing moves without them', () {
    final JsonMap json = shop(
      <String, Object?>{
        'trade': <String, Object?>{
          '0': entry(
            'swap',
            'trade',
            'minecraft:emerald',
            more: <String, Object?>{
              'needs': <Object?>[goods('minecraft:wheat', 40)],
              'gives': <Object?>[goods('minecraft:emerald', 1)],
            },
          ),
        },
      },
      more: <String, Object?>{
        'modes': <Object?>['trade'],
        'defaultMode': 'trade',
      },
    );
    final WindowVisit visit = visitOf(json);
    expect(has(visit, 'minecraft:wheat'), 120);
    for (int time = 0; time < 4; time++) {
      visit.click(0, GuiClick.left);
    }
    expect(said(visit), '&cYou need 40x Wheat; you have 0.');
    expect((has(visit, 'minecraft:wheat'), has(visit, 'minecraft:emerald')), (0, 3));
    expect(said(visitOf(json, rich: false)..click(0, GuiClick.left)), '&cYou need 40x Wheat; you have 0.');
  });

  test('a shop that asks first buys with the green wool only', () {
    final WindowVisit visit = visitOf(
      shop(
        <String, Object?>{
          'buy': <String, Object?>{
            '0': entry('bread', 'buy', 'minecraft:bread', more: <String, Object?>{'price': 2}),
          },
        },
        more: <String, Object?>{'confirm': true},
      ),
    );
    visit.click(0, GuiClick.left);
    expect(visit.asks, isTrue);
    visit.click(15, GuiClick.left);
    expect((visit.asks, visit.player.money), (false, 1000));
    visit
      ..click(0, GuiClick.left)
      ..click(11, GuiClick.left);
    expect((visit.asks, visit.player.money), (false, 998));
  });

  test('the trading screen trades from its last slot', () {
    final WindowVisit visit = visitOf(
      shop(<String, Object?>{
        'buy': <String, Object?>{
          '0': entry(
            'bread',
            'buy',
            'minecraft:bread',
            more: <String, Object?>{
              'price': 2,
              'limit': <String, Object?>{'perPlayer': 1},
            },
          ),
        },
      }),
      style: 'native',
    );
    expect(visit.trades, isTrue);
    visit.takeResult(GuiClick.left);
    expect(visit.events, isEmpty);
    visit
      ..choose(visit.offers.single.key)
      ..takeResult(GuiClick.left);
    expect(visit.player.money, 998);
    expect(visit.offers.single.uses.spent, isTrue);
  });

  test('commands, a broadcast and the end of the visit come after the purchase', () {
    final WindowVisit visit = visitOf(
      shop(<String, Object?>{
        'buy': <String, Object?>{
          '0': entry(
            'rank',
            'command',
            'minecraft:paper',
            more: <String, Object?>{
              'price': 5,
              'commands': <Object?>[
                <String, Object?>{'command': 'rank {player} {price}'},
              ],
              'broadcast': '{player} got {item}',
              'closeAfterPurchase': true,
              'display': <String, Object?>{'name': '&6Rank'},
            },
          ),
        },
      }),
    );
    visit.click(0, GuiClick.left);
    expect(<String>[for (final StageEvent event in visit.events) event.kind], <String>['message', 'command', 'message', 'trade', 'close']);
    expect(visit.events[1].values['command'], 'rank Steve 5');
    expect(visit.events[2].values['text'], 'Steve got &6Rank');
    expect(visit.open, isFalse);
  });

  test('a closed shop says why', () {
    final WindowVisit visit = visitOf(shop(const <String, Object?>{}, more: <String, Object?>{'closed': 'Holiday'}));
    expect(visit.open, isFalse);
    expect(said(visit), contains('is closed: holiday'));
  });

  test('without a permission the offer is refused', () {
    final JsonMap json = shop(<String, Object?>{
      'buy': <String, Object?>{
        '0': entry('bread', 'buy', 'minecraft:bread', more: <String, Object?>{'price': 2, 'permission': 'shop.vip'}),
      },
    });
    final WindowVisit visit = WindowVisit.shop(
      'town:baker',
      json,
      find: (DocumentKind kind, String id) => null,
      viewer: ShopViewer.without(json, permissions: true),
    )..click(0, GuiClick.left);
    expect(said(visit), '&cYou do not have permission for that.');
    expect(nativeShopOffers(json), hasLength(1));
  });
}
