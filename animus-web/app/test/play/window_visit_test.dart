import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart';
import 'package:animus_editor/logic/gui/play/window_visit.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

JsonMap button(List<JsonMap> actions, {String item = 'minecraft:stone', Object? show}) => <String, Object?>{
  'type': 'button',
  'icon': <String, Object?>{'type': 'item', 'item': item},
  'actions': actions,
  'show': ?show,
};

JsonMap window(JsonMap slots, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'id': 'town:board',
  'title': 'Board',
  'resolution': '9x1',
  'mask': <Object?>[],
  'keys': <String, Object?>{},
  'slots': slots,
  ...more,
};

WindowVisit visitOf(JsonMap json, {Map<String, JsonMap> others = const <String, JsonMap>{}}) =>
    WindowVisit.gui('town:board', json, find: (DocumentKind kind, String id) => others['${kind.name} $id']);

List<String> kinds(WindowVisit visit) => <String>[for (final StageEvent event in visit.events) event.kind];
Object? last(WindowVisit visit, String key) => visit.events.last.values[key];

JsonMap say(String words, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{'type': 'message', 'message': words, ...more};

void main() {
  test('a click runs the actions of its slot in order, and a stop ends them', () {
    final WindowVisit visit = visitOf(
      window(<String, Object?>{
        '0': button(<JsonMap>[
          say('&aHello {{ viewer.name }}'),
          <String, Object?>{'type': 'sound', 'sound': 'ui.button.click'},
          <String, Object?>{'type': 'title', 'title': 'Hi'},
          <String, Object?>{'type': 'stop'},
          say('never'),
        ]),
      }),
    );
    visit.click(0, GuiClick.left);
    expect(kinds(visit), <String>['message', 'play-sound', 'title']);
    expect(visit.events.first.values['text'], '&aHello Steve');
    expect(visit.events[1].values['sound'], 'minecraft:ui.button.click');
    expect(<Object?>[last(visit, 'fadeIn'), last(visit, 'stay'), last(visit, 'fadeOut')], <Object?>[10, 70, 20]);
    visit.click(5, GuiClick.left);
    expect(visit.events, hasLength(3), reason: 'an empty slot does nothing');
  });

  test('trigger, when and cooldown decide whether an action runs', () {
    final WindowVisit visit = visitOf(
      window(<String, Object?>{
        '0': button(<JsonMap>[
          say('right', more: <String, Object?>{'trigger': 'right_click'}),
          say('unset', more: <String, Object?>{'when': "session.tab == 'a'"}),
          say('server', more: <String, Object?>{'when': "placeholder('vault_rank') == 'vip'"}),
          say('rarely', more: <String, Object?>{'cooldownTicks': 40}),
        ]),
      }),
    );
    List<Object?> click(GuiClick how) {
      final int before = visit.events.length;
      visit.click(0, how);
      return <Object?>[for (final StageEvent event in visit.events.skip(before)) event.values['text']];
    }

    expect(click(GuiClick.left), <String>['server', 'rarely'], reason: 'an unset session value is false, what only a server knows is assumed');
    expect(click(GuiClick.right), <String>['right', 'server']);
    visit.passTo(40);
    expect(click(GuiClick.left), <String>['server', 'rarely']);
  });

  test('a delay, a sequence and a repeat go on with the ticks, and not after the window closed', () {
    final JsonMap json = window(<String, Object?>{
      '0': button(<JsonMap>[
        say('now'),
        <String, Object?>{'type': 'delay', 'ticks': 10},
        say('later'),
      ]),
      '1': button(<JsonMap>[
        <String, Object?>{
          'type': 'repeat',
          'times': 3,
          'everyTicks': 5,
          'steps': <Object?>[say('again')],
        },
      ]),
      '2': button(<JsonMap>[
        <String, Object?>{'type': 'close'},
      ]),
    });
    final WindowVisit visit = visitOf(json)..click(0, GuiClick.left);
    expect(visit.idle, isFalse);
    visit.passTo(9);
    expect(visit.events, hasLength(1));
    visit.passTo(10);
    expect(last(visit, 'text'), 'later');
    expect(visit.events.last.tick, 10);
    visit
      ..click(1, GuiClick.left)
      ..passTo(30);
    expect(<int>[for (final StageEvent event in visit.events.skip(2)) event.tick], <int>[10, 15, 20]);
    visit
      ..click(0, GuiClick.left)
      ..click(2, GuiClick.left)
      ..passTo(100);
    expect(visit.open, isFalse);
    expect(kinds(visit).last, 'close');
    visit.reopen();
    expect(visit.open, isTrue);
  });

  test('items and money come and go, and a refusal says why and ends the list', () {
    final JsonMap bread = <String, Object?>{'type': 'item', 'item': 'minecraft:bread'};
    final WindowVisit visit = visitOf(
      window(<String, Object?>{
        '0': button(<JsonMap>[
          <String, Object?>{'type': 'take', 'item': bread, 'amount': 60, 'denyMessage': '&cNo bread'},
          <String, Object?>{
            'type': 'give',
            'item': <String, Object?>{'type': 'item', 'item': 'minecraft:emerald', 'name': '&aCoin'},
            'amount': '1 + 1',
          },
        ]),
        '1': button(<JsonMap>[
          <String, Object?>{'type': 'economy', 'op': 'withdraw', 'amount': 600, 'denyMessage': '&cToo poor'},
          say('paid'),
        ]),
      }),
    );
    expect(visit.player.count(const WindowItem('minecraft:bread')), 64, reason: 'whoever tries it carries what it takes');
    visit.click(0, GuiClick.left);
    expect(kinds(visit), <String>['take-item', 'give-item']);
    expect(
      visit.player.bag.whereType<WindowItem>().map((WindowItem item) => (item.id, item.count, item.name)),
      containsAll(<Object>[('minecraft:bread', 4, null), ('minecraft:emerald', 2, '§aCoin')]),
    );
    visit.click(0, GuiClick.left);
    expect(kinds(visit).skip(2), <String>['refused', 'message']);
    expect(last(visit, 'text'), '&cNo bread');
    visit.click(1, GuiClick.left);
    expect(visit.player.money, 400);
    visit.click(1, GuiClick.left);
    expect(last(visit, 'text'), '&cToo poor');
  });

  test('session values, pages and other windows change what shows', () {
    final JsonMap board = window(
      <String, Object?>{
        '0': button(<JsonMap>[
          <String, Object?>{'type': 'setSession', 'var': 'tab', 'value': 'b'},
        ]),
        '1': button(const <JsonMap>[], show: "session.tab == 'b'"),
        '2': button(<JsonMap>[
          <String, Object?>{'type': 'navigate', 'mode': 'page', 'target': 'next'},
        ]),
        '3': button(<JsonMap>[
          <String, Object?>{
            'type': 'inventory',
            'id': 'other',
            'args': <String, Object?>{'who': '{{ viewer.name }}'},
          },
        ]),
        '4': button(<JsonMap>[
          <String, Object?>{'type': 'inventory', 'id': 'none'},
        ]),
      },
      more: <String, Object?>{
        'title': '{{ page }}/{{ pages }}',
        'mask': <Object?>['       XX'],
        'list': <String, Object?>{
          'area': 'X',
          'source': "['a', 'b', 'c']",
          'template': button(<JsonMap>[say('{{ entry }}')], item: 'minecraft:paper'),
        },
      },
    );
    final JsonMap other = window(
      <String, Object?>{
        '0': button(<JsonMap>[
          <String, Object?>{'type': 'navigate', 'mode': 'back'},
        ]),
      },
      more: <String, Object?>{'title': 'For {{ args.who }}'},
    );
    final WindowVisit visit = visitOf(board, others: <String, JsonMap>{'inventory town:other': other});
    ChestCell cell(int slot) => visit.chest!.cell(slot);
    expect(cell(1).hidden, isTrue);
    visit.click(0, GuiClick.left);
    expect(cell(1).hidden, isFalse);
    visit.click(8, GuiClick.left);
    expect(last(visit, 'text'), 'b');
    visit.click(2, GuiClick.left);
    expect(visit.chest!.shownTitle, '2/2');
    visit.click(7, GuiClick.left);
    expect(last(visit, 'text'), 'c');
    visit.click(3, GuiClick.left);
    expect(visit.chest!.shownTitle, 'For Steve');
    expect(visit.shown, (DocumentKind.inventory, 'town:other'));
    visit.click(0, GuiClick.left);
    expect(visit.chest!.shownTitle, '2/2');
    visit.click(4, GuiClick.left);
    expect(kinds(visit).skip(visit.events.length - 2), <String>['missing', 'message']);
    expect(visit.open, isTrue);
  });

  test('a player who is taken elsewhere has no window any more, unless its file keeps it', () {
    WindowVisit gone(JsonMap more) => visitOf(
      window(<String, Object?>{
        '0': button(<JsonMap>[
          <String, Object?>{'type': 'teleport', 'world': 'minecraft:overworld', 'x': 0, 'y': 64, 'z': 0, 'yaw': 0, 'pitch': 0},
          say('after'),
        ]),
      }, more: more),
    )..click(0, GuiClick.left);
    expect(kinds(gone(const <String, Object?>{})), <String>['teleport', 'close']);
    expect(gone(const <String, Object?>{}).open, isFalse);
    expect(kinds(gone(const <String, Object?>{'closeOnTeleport': false})), <String>['teleport', 'message']);
  });

  test('a branch follows its condition, its value and its chance', () {
    final WindowVisit visit = visitOf(
      window(
        <String, Object?>{
          '0': button(<JsonMap>[
            <String, Object?>{
              'type': 'if',
              'when': 'viewer.health > 5',
              'then': <Object?>[say('well')],
              'else': <Object?>[say('ill')],
            },
            <String, Object?>{
              'type': 'switch',
              'on': '1 + 1',
              'cases': <String, Object?>{
                '2': <Object?>[say('two')],
              },
              'default': <Object?>[say('other')],
            },
            <String, Object?>{
              'type': 'chance',
              'percent': 100,
              'then': <Object?>[say('sure')],
            },
            <String, Object?>{'type': 'call', 'action': 'more'},
          ]),
        },
        more: <String, Object?>{
          'actions': <String, Object?>{
            'more': <Object?>[say('called')],
          },
        },
      ),
    )..click(0, GuiClick.left);
    expect(<Object?>[for (final StageEvent event in visit.events) event.values['text']], <String>['well', 'two', 'sure', 'called']);
  });
}
