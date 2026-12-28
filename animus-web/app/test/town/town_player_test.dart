import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/town/town_player.dart';
import 'package:test/test.dart';

AnimusDocument _file(DocumentKind kind, String id, Map<String, Object?> json) =>
    AnimusDocument(kind: kind, id: id, path: '', source: '', json: json, diagnostics: const <Diagnostic>[]);

void main() {
  test('every permission that the workspace asks about can be switched', () {
    final TownPlayer player = TownPlayer()
      ..knows(<AnimusDocument>[
        _file(DocumentKind.npc, 'npcs/a', <String, Object?>{
          'viewers': <String, Object?>{
            'mode': 'allow',
            'permissions': <Object?>['town.guest'],
            'groups': <Object?>['vip'],
          },
          'bossBar': <String, Object?>{'permission': 'town.bar'},
        }),
        _file(DocumentKind.npc, 'npcs/b', <String, Object?>{
          'viewers': <String, Object?>{
            'mode': 'deny',
            'permissions': <Object?>['town.banned'],
          },
        }),
        _file(DocumentKind.behavior, 'town:talk', <String, Object?>{
          'routines': <String, Object?>{
            'main': <String, Object?>{
              'type': 'sequence',
              'steps': <Object?>[
                <String, Object?>{
                  'type': 'condition',
                  'capability': 'animus:has-permission',
                  'arguments': <String, Object?>{'permission': 'town.talk'},
                },
                <String, Object?>{
                  'type': 'action',
                  'capability': 'animus:command',
                  'arguments': <String, Object?>{
                    'command': 'spawn',
                    'permissions': <Object?>['essentials.spawn'],
                  },
                },
              ],
            },
          },
        }),
      ]);
    expect(player.nodes, <String, bool>{'group.vip': true, 'town.banned': false, 'town.bar': true, 'town.guest': true, 'town.talk': true});
    expect(player.seen.permitted('town.guest'), isTrue);
    expect(player.seen.permitted('town.banned'), isFalse);

    player.nodes['town.guest'] = false;
    expect(player.seen.permitted('town.guest'), isFalse);
    expect(player.refused, <String>{'town.guest', 'town.banned'});
  });

  test('a choice stays when the files are read again', () {
    final List<AnimusDocument> files = <AnimusDocument>[
      _file(DocumentKind.shop, 'town:food', <String, Object?>{'permission': 'town.shop'}),
    ];
    final TownPlayer player = TownPlayer()..knows(files);
    player.nodes['town.shop'] = false;
    player.knows(files);
    expect(player.nodes, <String, bool>{'town.shop': false});
    player.knows(const <AnimusDocument>[]);
    expect(player.nodes, isEmpty);
  });

  test('a cost is paid from what the player has', () {
    final TownPlayer player = TownPlayer()
      ..carries = false
      ..goods.money = 10;
    Map<String, Object?> cost({double money = 0, int bread = 0}) => <String, Object?>{
      'money': money,
      'levels': 0,
      'items': <Object?>[
        if (bread > 0) <String, Object?>{'item': 'minecraft:bread', 'amount': bread, 'match': 'strict'},
      ],
    };
    expect(player.affords(cost(money: 10)), isTrue);
    expect(player.affords(cost(money: 11)), isFalse);
    expect(player.affords(cost(bread: 1)), isFalse);
    player.goods.add(const WindowItem('minecraft:bread', count: 3), 3);
    expect(player.pays(cost(money: 4, bread: 2)), isTrue);
    expect(player.goods.money, 6);
    expect(player.goods.count(const WindowItem('minecraft:bread')), 1);
    player.carries = true;
    expect(player.affords(cost(bread: 40)), isTrue, reason: 'he has what is asked for');
  });
}
