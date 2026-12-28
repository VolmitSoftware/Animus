import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/holo_piece.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart';
import 'package:animus_editor/logic/gui/play/hologram_visit.dart';
import 'package:animus_editor/logic/gui/play/menu_visit.dart';
import 'package:animus_editor/logic/gui/play/world_visit.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

JsonMap say(String words, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{'type': 'message', 'message': words, ...more};
JsonMap turn(String target) => <String, Object?>{'type': 'navigate', 'mode': 'page', 'target': target};

HologramVisit hologram(
  JsonMap json, {
  Map<String, JsonMap> others = const <String, JsonMap>{},
  Map<String, JsonMap> animations = const <String, JsonMap>{},
  String? page,
  int? variant,
}) =>
    HologramVisit('town:sign', json, find: (DocumentKind kind, String id) => others['${kind.name} $id'], animations: animations, page: page, variant: variant);

MenuVisit menu(List<JsonMap> components, {JsonMap more = const <String, Object?>{}, Map<String, JsonMap> others = const <String, JsonMap>{}}) =>
    MenuVisit('town:hub', <String, Object?>{
      'offset': <double>[0, 1.6, 2.5],
      'components': components,
      ...more,
    }, find: (DocumentKind kind, String id) => others['${kind.name} $id']);

JsonMap part(String id, JsonMap data, {List<num> at = const <num>[0, 0, 0], JsonMap more = const <String, Object?>{}}) => <String, Object?>{
  'id': id,
  'offset': at,
  'data': data,
  ...more,
};
JsonMap words(String text) => <String, Object?>{'type': 'text', 'text': text};

List<String> kinds(WorldVisit visit) => <String>[for (final StageEvent event in visit.events) event.kind];
String text(WorldVisit visit, String slot) => (visit.pieces[slot]! as HoloText).text;
Object? said(WorldVisit visit) => visit.events.last.values['text'];

/// The eye of a player who opened the menu, and the way to ([x], [y]) on it.
void look(MenuVisit visit, double x, double y) => visit.look(const Place(0, 1.62, 0), Place(-x, y - 1.62, 2.5));

void main() {
  group('hologram', () {
    final JsonMap pages = <String, Object?>{
      'pages': <Object?>[
        <String, Object?>{
          'id': 'news',
          'lines': <String>['News {{ page }} of {{ pages }}'],
        },
        <String, Object?>{
          'id': 'rules',
          'lines': <String>['Rules'],
        },
      ],
      'actions': <Object?>[turn('next')],
    };

    test('should say whether the player sees it', () {
      expect(hologram(<String, Object?>{...pages, 'show': 'viewer.level < 0'}).shows, isFalse);
      expect(<bool>[hologram(pages).shows, hologram(<String, Object?>{...pages, 'show': true}).shows], <bool>[true, true]);
    });

    test('a press turns to the next page, and round again', () {
      final HologramVisit visit = hologram(pages);
      expect(text(visit, 'text'), 'News 1 of 2');
      visit.click(GuiClick.left);
      expect(text(visit, 'text'), 'Rules');
      visit.click(GuiClick.left);
      expect(text(visit, 'text'), 'News 1 of 2');
    });

    test('it opens on the page that is worked on, and shows the variant that is', () {
      expect(text(hologram(pages, page: 'rules'), 'text'), 'Rules');
      final JsonMap json = <String, Object?>{
        'lines': <String>['Day'],
        'variants': <Object?>[
          <String, Object?>{
            'id': 'a',
            'when': 'true',
            'presentation': <String, Object?>{
              'lines': <String>['Always'],
            },
          },
          <String, Object?>{
            'id': 'night',
            'when': 'false',
            'presentation': <String, Object?>{
              'lines': <String>['Night'],
            },
          },
        ],
      };
      expect(text(hologram(json), 'text'), 'Day');
      expect(text(hologram(json, variant: 1), 'text'), 'Night');
    });

    test('texts are read again only as often as the refresh says', () {
      final HologramVisit visit = hologram(
        <String, Object?>{
          'lines': <String>['|animation.blink|'],
          'refresh': <String, Object?>{'contentTicks': 20},
        },
        animations: <String, JsonMap>{
          'town:blink': <String, Object?>{
            'frameIntervalMs': 500,
            'frames': <String>['one', 'two', 'three'],
          },
        },
      );
      final List<String> shown = <String>[];
      for (int tick = 0; tick <= 40; tick += 10) {
        visit.passTo(tick);
        shown.add(text(visit, 'text'));
      }
      expect(shown, <String>['one', 'one', 'three', 'three', 'two']);
    });

    test('an action opens a window that goes on in the same list of events', () {
      final HologramVisit visit = hologram(
        <String, Object?>{
          'lines': <String>['Shop'],
          'actions': <Object?>[
            say('hi'),
            <String, Object?>{'type': 'inventory', 'id': 'board'},
          ],
        },
        others: <String, JsonMap>{
          'inventory town:board': <String, Object?>{
            'title': 'Board',
            'resolution': '9x1',
            'mask': <Object?>[],
            'keys': <String, Object?>{},
            'slots': <String, Object?>{},
          },
        },
      );
      visit
        ..passTo(30)
        ..click(GuiClick.left);
      expect(visit.window!.open, isTrue);
      expect(visit.window!.tick, 30);
      visit.window!.close();
      expect(kinds(visit), <String>['message', 'close']);
      expect(visit.window, isNull);
    });

    test('a row and an object know the line they come from', () {
      final HologramVisit visit = hologram(<String, Object?>{
        'lines': <Object?>[
          'one\ntwo',
          <String, Object?>{'text': 'hidden', 'show': 'false'},
          <String, Object?>{'block': 'minecraft:stone', 'scale': 0.5},
          'last',
        ],
      });
      expect(<int?>[for (int row = 0; row < 6; row++) visit.lineAt(row: row)], <int?>[0, 0, 1, 2, 2, 3]);
      expect(visit.lineAt(slot: 'line:0'), 2);
      expect(visit.lineAt(slot: 'line:1'), isNull);
    });

    test('a delay waits for its tick', () {
      final HologramVisit visit = hologram(<String, Object?>{
        'lines': <String>['a'],
        'actions': <Object?>[
          <String, Object?>{'type': 'delay', 'ticks': 20},
          say('late'),
        ],
      })..click(GuiClick.left);
      expect(visit.events, isEmpty);
      visit.passTo(19);
      expect(visit.events, isEmpty);
      visit.passTo(20);
      expect(said(visit), 'late');
    });
  });

  group('menu', () {
    test('what the player looks at rises, and shows its tooltip after a while', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('a', <String, Object?>{
          'type': 'button',
          'icon': words('Alpha'),
          'highlightModifier': 0.4,
          'hoverDurationTicks': 4,
          'tooltip': <String, Object?>{
            'lines': <String>['More'],
            'delayTicks': 6,
          },
        }),
      ]);
      final double rest = visit.pieces['a']!.at.z;
      expect(visit.hovers, isFalse);
      look(visit, 0, 1.6);
      expect(visit.aimed?.key, 'a');
      expect(visit.hovers, isTrue);
      visit.passTo(4);
      expect(visit.pieces['a']!.at.z, closeTo(rest - .4, 1e-6));
      expect(visit.pieces['a:tooltip'], isNull);
      visit.passTo(8);
      expect(text(visit, 'a:tooltip'), 'More');
      expect(visit.hovers, isFalse);
      visit.lookAway();
      visit.passTo(12);
      expect(visit.pieces['a']!.at.z, closeTo(rest, 1e-6));
    });

    test('without time passing it is there at once', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('a', <String, Object?>{
          'type': 'button',
          'icon': words('Alpha'),
          'tooltip': <String, Object?>{
            'lines': <String>['More'],
          },
        }),
      ]);
      look(visit, 0, 1.6);
      visit.settle();
      expect(text(visit, 'a:tooltip'), 'More');
      expect(visit.tick, 0);
    });

    test('a press on a button runs it, beside it nothing happens', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('a', <String, Object?>{
          'type': 'button',
          'icon': words('Alpha'),
          'actions': <Object?>[say('A')],
        }),
      ]);
      look(visit, 2, 1.6);
      visit.click(GuiClick.left);
      expect(visit.events, isEmpty);
      look(visit, 0, 1.6);
      visit.click(GuiClick.left);
      expect(said(visit), 'A');
    });

    test('a toggle runs the side it turns to, and turns only when nothing stopped it', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('t', <String, Object?>{
          'type': 'toggle', 'condition': 'false', 'trueIcon': words('On '), 'falseIcon': words('Off'), //
          'trueActions': <Object?>[say('goes on')],
          'falseActions': <Object?>[
            say('goes off'),
            <String, Object?>{'type': 'stop'},
          ],
        }),
      ]);
      look(visit, 0, 1.6);
      expect(text(visit, 't'), 'Off');
      visit.click(GuiClick.left);
      expect(<Object?>[said(visit), text(visit, 't')], <Object?>['goes on', 'On ']);
      visit.click(GuiClick.left);
      expect(<Object?>[said(visit), text(visit, 't')], <Object?>['goes off', 'On '], reason: 'a stopped list leaves the toggle as it was');
    });

    test('tabs and sliders write what the texts read', () {
      final MenuVisit visit = menu(
        <JsonMap>[
          part('tabs', <String, Object?>{
            'type': 'tabs',
            'var': 'tab',
            'spacing': 1,
            'tabs': <Object?>[
              <String, Object?>{'id': 'one', 'label': 'One'},
              <String, Object?>{'id': 'two', 'label': 'Two'},
            ],
          }),
          part('many', <String, Object?>{'type': 'slider', 'var': 'many', 'min': 0, 'max': 10, 'step': 2}, at: <num>[0, -1, 0]),
          part('says', <String, Object?>{'type': 'decoration', 'icon': words('{{ session.tab }} {{ session.many }}')}, at: <num>[0, 1, 0]),
        ],
        more: <String, Object?>{
          'vars': <String, Object?>{'tab': 'none', 'many': '4'},
        },
      );
      expect(text(visit, 'says'), 'none 4');
      look(visit, .5, 1.6);
      visit.click(GuiClick.left);
      expect(text(visit, 'says'), 'two 4');
      look(visit, 0, .6);
      visit.click(GuiClick.left);
      expect(text(visit, 'says'), 'two 6');
      visit.click(GuiClick.right);
      expect(text(visit, 'says'), 'two 4');
      visit.click(GuiClick.shiftLeft);
      expect(text(visit, 'says'), 'two 10');
    });

    test('a list turns its pages, and an entry knows which one it is', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('names', <String, Object?>{
          'type': 'list', 'var': 'name', 'source': "['ann', 'ben', 'cat']", 'pageSize': 2, 'flow': <String, Object?>{'columns': 1, 'spacingY': .5}, //
          'template': <String, Object?>{
            'type': 'button',
            'icon': words('{{ name }}'),
            'actions': <Object?>[say('{{ name }} on {{ page }}')],
          },
        }),
        part(
          'next',
          <String, Object?>{
            'type': 'button',
            'icon': words('Next'),
            'actions': <Object?>[turn('next')],
          },
          at: <num>[0, 1, 0],
        ),
      ]);
      expect(<String>[text(visit, 'names[0]'), text(visit, 'names[1]')], <String>['ann', 'ben']);
      look(visit, 0, 1.1);
      visit.click(GuiClick.left);
      expect(said(visit), 'ben on 1');
      look(visit, 0, 2.6);
      visit.click(GuiClick.left);
      expect(text(visit, 'names[0]'), 'cat');
      expect(visit.pieces['names[1]'], isNull);
    });

    test('it goes to other menus and back, each with its own session', () {
      final MenuVisit visit = menu(
        <JsonMap>[
          part('go', <String, Object?>{
            'type': 'button',
            'icon': words('Go {{ session.n }}'),
            'actions': <Object?>[
              <String, Object?>{'type': 'setSession', 'var': 'n', 'value': 'x'},
              <String, Object?>{'type': 'navigate', 'mode': 'push', 'target': 'second'},
            ],
          }),
        ],
        others: <String, JsonMap>{
          'menu town:second': <String, Object?>{
            'offset': <double>[0, 1.6, 2.5],
            'components': <Object?>[
              part('back', <String, Object?>{
                'type': 'button',
                'icon': words('Back'),
                'actions': <Object?>[
                  <String, Object?>{'type': 'navigate', 'mode': 'back'},
                ],
              }),
            ],
          },
        },
      );
      expect(text(visit, 'go'), 'Go ?');
      look(visit, 0, 1.6);
      visit.click(GuiClick.left);
      expect(visit.id, 'town:second');
      look(visit, 0, 1.6);
      visit.click(GuiClick.left);
      expect(visit.id, 'town:hub');
      expect(text(visit, 'go'), 'Go ?', reason: 'the menu opened anew');
    });

    test('it closes, says when another one is missing, and opens again', () {
      final MenuVisit visit = menu(<JsonMap>[
        part('gone', <String, Object?>{
          'type': 'button',
          'icon': words('Gone'),
          'actions': <Object?>[
            <String, Object?>{'type': 'navigate', 'mode': 'push', 'target': 'nowhere'},
            <String, Object?>{'type': 'close'},
          ],
        }),
      ]);
      look(visit, 0, 1.6);
      visit.click(GuiClick.left);
      expect(kinds(visit), <String>['missing', 'message']);
      expect(visit.open, isTrue);
      visit.close();
      expect(visit.pieces, isEmpty);
      visit.reopen();
      expect(visit.pieces, isNotEmpty);
    });

    test('it goes with a player who is taken elsewhere, unless its file closes it', () {
      MenuVisit gone(JsonMap more) {
        final MenuVisit visit = menu(<JsonMap>[
          part('go', <String, Object?>{
            'type': 'button',
            'icon': words('Go'),
            'actions': <Object?>[
              <String, Object?>{'type': 'teleport', 'world': 'minecraft:overworld', 'x': 0, 'y': 64, 'z': 0, 'yaw': 0, 'pitch': 0},
            ],
          }),
        ], more: more);
        look(visit, 0, 1.6);
        return visit..click(GuiClick.left);
      }

      expect(kinds(gone(const <String, Object?>{})), <String>['teleport']);
      expect(gone(const <String, Object?>{}).open, isTrue);
      expect(gone(const <String, Object?>{'closeOnTeleport': true}).open, isFalse);
    });

    test('one whose condition fails does not open', () {
      final MenuVisit visit = menu(
        <JsonMap>[
          part('a', <String, Object?>{'type': 'button', 'icon': words('A')}),
        ],
        more: <String, Object?>{'show': 'viewer.level > 100'},
      );
      expect(visit.open, isFalse);
      expect(said(visit), contains('cannot open'));
    });

    test('a motion follows the time', () {
      final MenuVisit visit = menu(<JsonMap>[
        part(
          'a',
          <String, Object?>{'type': 'button', 'icon': words('A')},
          more: <String, Object?>{
            'motion': <String, Object?>{'y': 'time.ticks % 20 / 20', 'ticks': 2},
          },
        ),
      ]);
      expect(visit.timed, isTrue);
      final double before = visit.pieces['a']!.at.y;
      visit.passTo(10);
      expect((visit.pieces['a']!.at.y - before).abs(), closeTo(.5, 1e-6));
    });
  });
}
