import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';

import 'settings_walk.dart';
import 'windows_seen.dart';

JsonMap _item(String id, [int count = 1]) => <String, Object?>{'id': 'minecraft:$id', 'count': count};

JsonMap _goods(String id, int amount) => <String, Object?>{'item': _item(id), 'amount': amount};

JsonMap _entry(String id, String type, JsonMap more) => <String, Object?>{'id': id, 'type': type, 'item': _item('bread'), ...more};

const JsonMap _list = <String, Object?>{
  'schemaVersion': 1,
  'title': 'The list',
  'resolution': '9x2',
  'mask': <Object?>['LLLL', '........x'],
  'keys': <String, Object?>{
    'x': <String, Object?>{
      'type': 'decoration',
      'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:barrier'},
    },
  },
  'list': <String, Object?>{'area': 'L'},
};

final JsonMap _shop = <String, Object?>{
  'schemaVersion': 1,
  'revision': 1,
  'id': 'town:bakery',
  'title': '&6Bakery',
  'permission': 'town.shop',
  'style': 'chest',
  'modes': <Object?>['buy', 'sell', 'trade'],
  'defaultMode': 'buy',
  'match': 'strict',
  'closeAfterPurchase': false,
  'confirm': false,
  'log': false,
  'pages': <Object?>[
    <String, Object?>{
      'name': 'Breads',
      'rows': 2,
      'buy': <String, Object?>{
        '0': _entry('bread', 'buy', <String, Object?>{
          'display': <String, Object?>{
            'name': '&eWarm bread',
            'lore': <Object?>['&7Of this morning'],
            'showPrice': true,
            'showLimit': true,
          },
          'price': 4,
          'levels': 2,
          'allowStack': true,
          'limit': <String, Object?>{'perPlayer': 40, 'global': 200, 'resetSeconds': 3600},
          'stock': <String, Object?>{'maximum': 30, 'restockSeconds': 600},
          'broadcast': '&a{player} bought bread',
          'closeAfterPurchase': false,
          'dropWhenFull': false,
          'discount': <String, Object?>{'price': 3, 'start': '2026-06-01T00:00:00Z', 'end': '2026-07-01T00:00:00Z'},
        }),
        '1': _entry('secret', 'buy', <String, Object?>{'price': 1, 'permission': 'town.secret'}),
        '2': _entry('sign', 'static', const <String, Object?>{}),
        '3': _entry('feast', 'command', <String, Object?>{
          'price': 10,
          'commands': <Object?>[
            <String, Object?>{'command': 'feast start', 'as': 'console'},
          ],
        }),
      },
      'sell': <String, Object?>{
        '0': _entry('wheat', 'sell', <String, Object?>{'item': _item('wheat', 8), 'price': 2, 'sellPartial': false}),
      },
      'trade': <String, Object?>{
        '0': _entry('swap', 'trade', <String, Object?>{
          'needs': <Object?>[_goods('wheat', 6), _goods('egg', 1)],
          'gives': <Object?>[_goods('cake', 1)],
          'match': 'strict',
        }),
      },
    },
    <String, Object?>{
      'name': 'Cakes',
      'rows': 1,
      'permission': 'town.cakes',
      'buy': <String, Object?>{
        '4': _entry('cake', 'buy', <String, Object?>{'item': _item('cake'), 'price': 20}),
      },
    },
  ],
};

const JsonMap _books = <String, Object?>{
  'schemaVersion': 1,
  'id': 'town:books',
  'title': 'Books',
  'kind': 'book',
  'owner': <String, Object?>{'uuid': '8f14e45f-ceea-467a-9d3c-0d7a3f1b2c4d', 'name': 'Cyberpwn'},
  'containers': <Object?>[
    <String, Object?>{'world': 'world', 'x': 1, 'y': 64, 'z': 1},
  ],
  'pages': <Object?>[
    <String, Object?>{
      'trade': <String, Object?>{
        '0': <String, Object?>{
          'id': 'story',
          'type': 'trade',
          'item': <String, Object?>{'id': 'minecraft:written_book'},
          'needs': <Object?>[
            <String, Object?>{
              'item': <String, Object?>{'id': 'minecraft:emerald'},
              'amount': 3,
            },
          ],
          'book': 'The long way',
        },
      },
    },
  ],
};

SeenKind shopKind(Map<String, JsonMap> schemas) => SeenKind(
  'shop',
  schema: 'shop-v1.schema.json',
  schemas: schemas,
  examples: <JsonMap>[_shop, _books],
  print: (JsonMap json) => shopSeen(json, find: (DocumentKind kind, String id) => kind == DocumentKind.inventory && id == 'town:list' ? _list : null),
  samples: const <String, List<Object?>>{
    'shop.layout': <Object?>['town:list'],
    'entry.discount.start': <Object?>['2026-06-20T00:00:00Z'],
    'entry.discount.end': <Object?>['2026-06-10T00:00:00Z'],
    'item.components': <Object?>['[enchantment_glint_override=true]'],
  },
  unseen: const <String, String>{
    '*.revision': 'counts the edits',
    'shop.id': 'the place of the file',
    'entry.id': 'the name of the entry for its limits and the log',
    '*.imported': 'notes of an importer',
    'shop.log': 'writes to the log of the server',
    'page.name': 'the name of the page in the log and in the editor',
    'shop.permission': 'without it nothing opens',
    '*.match=*': 'the player has the goods as the entry asks for them',
    'entry.stock.restockSeconds': 'the stock fills with hours, not with the clicks of a test',
    'shop.kind=*': 'whose goods it trades: the offers are the same',
    'shop.owner*': 'who gets the goods and the money on a server',
    'shop.containers*': 'the chests of a server',
  },
);
