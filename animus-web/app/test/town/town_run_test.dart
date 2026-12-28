import 'dart:math' as math;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/town/town_person.dart';
import 'package:animus_editor/screens/town/town_place.dart';
import 'package:animus_editor/screens/town/town_run.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:test/test.dart';

import '../support/coverage/way_kinds.dart' show WayLand;

AnimusDocument _file(DocumentKind kind, String id, JsonMap json) =>
    AnimusDocument(kind: kind, id: id, path: '${kind.folder}/$id.json', source: '', json: json, diagnostics: const <Never>[]);

const String _guard = '00000000-0000-4000-8000-00000000000a', _smith = '00000000-0000-4000-8000-00000000000b';

AnimusDocument _npc(String id, String uuid, double x, {double y = 64, JsonMap more = const <String, Object?>{}}) =>
    _file(DocumentKind.npc, id, <String, Object?>{
      'id': id,
      'uuid': uuid,
      'name': id == 'guard' ? 'Guard' : 'Smith',
      'type': 'minecraft:player',
      'spawned': true,
      'position': <String, Object?>{'world': 'world', 'x': x, 'y': y, 'z': 0, 'yaw': 0, 'pitch': 0},
      ...more,
    });

JsonMap _step(String capability, JsonMap arguments) => <String, Object?>{'type': 'action', 'capability': 'animus:$capability', 'arguments': arguments};

AnimusDocument _behavior(String id, List<Object?> triggers, Map<String, List<Object?>> routines) => _file(DocumentKind.behavior, id, <String, Object?>{
  'id': id,
  'entry': 'main',
  'triggers': triggers,
  'routines': <String, Object?>{
    for (final MapEntry<String, List<Object?>> each in routines.entries) each.key: <String, Object?>{'type': 'sequence', 'steps': each.value},
  },
});

TownRun _town(List<AnimusDocument> files, {String? world}) => TownRun(
  WorkspaceSnapshot(id: 'town', name: 'Town', generation: 1, documents: files),
  world: world,
  nameOf: (DocumentKind kind, String id) => id,
);

void _pass(TownRun town, int ticks) {
  for (int tick = 0; tick < ticks; tick++) {
    town.step();
  }
}

List<String> _words(TownRun town) => <String>[for (final TownLine each in town.lines) each.words.replaceAll(RegExp('§.'), '')];

void main() {
  test('the player begins before somebody, looking at him', () {
    final TownRun town = _town(<AnimusDocument>[_npc('guard', _guard, 0)]);
    expect(town.feet, const Place(0, 64, townStart));
    expect(town.yaw.abs(), 180);
    expect(town.people.single.shows, isTrue);
  });

  test('a press starts the behavior, and the answer to its question the next one', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:talk'],
        },
      ),
      _behavior(
        'town:talk',
        const <Object?>[
          <String, Object?>{'id': 'click', 'event': 'interaction'},
          <String, Object?>{'id': 'yes', 'event': 'dialogue_choice', 'dialogue': 'ask', 'choice': 'yes', 'routine': 'yes'},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            _step('say', const <String, Object?>{'text': 'Hello {player_name}'}),
            _step('choices', const <String, Object?>{
              'id': 'ask',
              'prompt': 'Do you like bread?',
              'options': <Object?>[
                <String, Object?>{'id': 'yes', 'text': 'Yes'},
                <String, Object?>{'id': 'no', 'text': 'No'},
              ],
            }),
          ],
          'yes': <Object?>[
            _step('give-item', const <String, Object?>{'item': 'minecraft:bread', 'amount': 3}),
          ],
        },
      ),
    ]);
    expect(town.reaches(town.people.single), isFalse);
    town.visits('guard');
    expect(town.feet, const Place(0, 64, townBefore));
    expect(town.reaches(town.people.single), isTrue);
    town.press(town.people.single);
    _pass(town, 10);
    expect(_words(town), <String>['Guard » Hello Steve', 'Guard » Do you like bread?']);
    town.answer(town.questions.single, 0);
    _pass(town, 10);
    expect(town.questions, isEmpty);
    expect(town.player.goods.bag.nonNulls.single.count, 3);
    expect(_words(town).last, '3 Bread');
    expect(town.problems, isEmpty);
  });

  test('coming near fires at the radius, and going away behind it', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:near'],
        },
      ),
      _behavior(
        'town:near',
        const <Object?>[
          <String, Object?>{'id': 'in', 'event': 'proximity', 'phase': 'enter', 'radius': 5},
          <String, Object?>{'id': 'out', 'event': 'proximity', 'phase': 'leave', 'radius': 5, 'routine': 'bye'},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            _step('say', const <String, Object?>{'text': 'Hello'}),
          ],
          'bye': <Object?>[
            _step('say', const <String, Object?>{'text': 'Bye', 'audience': 'nearby', 'radius': 20}),
          ],
        },
      ),
    ])..feet = const Place(0, 64, 9);
    _pass(town, 20);
    expect(_words(town), isEmpty);
    town.feet = const Place(0, 64, 4.9);
    _pass(town, 20);
    expect(_words(town), <String>['Guard » Hello']);
    town.feet = const Place(0, 64, 5.4);
    _pass(town, 20);
    expect(_words(town), hasLength(1));
    town.feet = const Place(0, 64, 5.6);
    _pass(town, 20);
    expect(_words(town).last, 'Guard » Bye');
  });

  test('what one says is heard by the other', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:call'],
        },
      ),
      _npc(
        'smith',
        _smith,
        3,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:reply'],
        },
      ),
      _behavior(
        'town:call',
        const <Object?>[
          <String, Object?>{'id': 'time', 'event': 'timer', 'intervalTicks': 40},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            _step('say', const <String, Object?>{'text': '&aAll is well', 'audience': 'nearby'}),
          ],
        },
      ),
      _behavior(
        'town:reply',
        const <Object?>[
          <String, Object?>{'id': 'hears', 'event': 'npc_speech', 'radius': 4, 'npc': 'guard', 'pattern': 'all is*'},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            <String, Object?>{
              ..._step('say', const <String, Object?>{'text': null, 'audience': 'nearby'}),
              'templates': const <String, Object?>{'/text': 'Heard {{ context.text }}'},
            },
          ],
        },
      ),
    ]);
    _pass(town, 45);
    expect(_words(town), <String>['Guard » All is well', 'Smith » Heard All is well']);
  });

  test('a walk that is waited for ends where it goes, and another one ends the waiting', () {
    JsonMap walk(double x) => _step('navigate', <String, Object?>{'x': x, 'y': 64, 'z': 0, 'speed': 2, 'wait': true});
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:walk'],
        },
      ),
      _behavior(
        'town:walk',
        const <Object?>[
          <String, Object?>{'id': 'click', 'event': 'interaction'},
          <String, Object?>{'id': 'hit', 'event': 'interaction', 'action': 'attack', 'routine': 'back'},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            walk(4),
            _step('say', const <String, Object?>{'text': 'Here'}),
          ],
          'back': <Object?>[
            walk(0),
            _step('say', const <String, Object?>{'text': 'Back'}),
          ],
        },
      ),
    ]);
    final TownPerson guard = town.people.single;
    town.press(guard);
    _pass(town, 30);
    expect(guard.place.x, inExclusiveRange(1, 4));
    expect(_words(town), isEmpty);
    _pass(town, 30);
    expect(guard.place, const Place(4, 64, 0));
    expect(_words(town), <String>['Guard » Here']);
    town.press(guard, attack: true);
    _pass(town, 10);
    town.press(guard);
    _pass(town, 100);
    expect(guard.place, const Place(4, 64, 0));
    expect(_words(town), <String>['Guard » Here', 'Guard » Here']);
    expect(town.problems, isEmpty);
  });

  test('a patrol begins by itself, stops at a click and sleeps when nobody is near', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'modules': <String, Object?>{
            'animus:navigation': <String, Object?>{
              'enabled': true,
              'points': <Object?>[
                <String, Object?>{'x': 10, 'y': 64, 'z': 0},
                <String, Object?>{'x': 0, 'y': 64, 'z': 0},
              ],
              'order': 'loop',
              'waitTicks': 0,
              'speed': 2,
              'pause': <String, Object?>{'onClick': true, 'ticks': 40},
            },
          },
        },
      ),
    ]);
    final TownPerson guard = town.people.single;
    _pass(town, 40);
    expect(guard.place.x, closeTo(4, .5));
    town.press(guard);
    _pass(town, 2);
    final Place held = guard.place;
    _pass(town, 30);
    expect(guard.place, held);
    _pass(town, 20);
    expect(guard.place.x, greaterThan(held.x));
    town.feet = const Place(200, 64, 0);
    _pass(town, 25);
    final Place asleep = guard.place;
    _pass(town, 100);
    expect(guard.place, asleep);
    expect(guard.shows, isFalse);
  });

  test('a patrol that is not turned on stays where it is', () {
    for (final Object? enabled in const <Object?>[null, false]) {
      final TownRun town = _town(<AnimusDocument>[
        _npc(
          'guard',
          _guard,
          0,
          more: <String, Object?>{
            'modules': <String, Object?>{
              'animus:navigation': <String, Object?>{
                'enabled': ?enabled,
                'points': const <Object?>[
                  <String, Object?>{'x': 10, 'y': 64, 'z': 0},
                ],
              },
            },
          },
        ),
      ]);
      _pass(town, 100);
      expect(town.people.single.place.x, 0);
    }
  });

  test('it dies, falls, and comes back', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'behaviors': <Object?>['town:last'],
          'modules': <String, Object?>{
            'animus:health': <String, Object?>{
              'killable': true,
              'maximumHealth': 2,
              'showHealth': true,
              'invulnerableTicks': 0,
              'respawn': <String, Object?>{'delayTicks': 60},
            },
          },
        },
      ),
      _behavior(
        'town:last',
        const <Object?>[
          <String, Object?>{'id': 'dies', 'event': 'death'},
          <String, Object?>{'id': 'back', 'event': 'spawn', 'routine': 'back'},
        ],
        <String, List<Object?>>{
          'main': <Object?>[
            _step('message', const <String, Object?>{'text': 'It fell'}),
          ],
          'back': <Object?>[
            _step('say', const <String, Object?>{'text': 'Again', 'audience': 'nearby'}),
          ],
        },
      ),
    ]);
    _pass(town, 5);
    town.press(town.people.single, attack: true);
    _pass(town, 5);
    expect(town.events.where((StageEvent each) => each.kind == 'actionbar').single.values['text'], 'Guard 1/2');
    town.press(town.people.single, attack: true);
    _pass(town, 30);
    expect(town.people.single.gone, isTrue);
    expect(_words(town), <String>['Guard » Again', 'Guard 1/2', 'Guard 0/2', 'It fell']);
    _pass(town, 40);
    expect(town.people.single.alive, isTrue);
    expect(_words(town).last, 'Guard » Again');
  });

  test('it carries the player where he steers it, and he gets off beside it', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'type': 'minecraft:horse',
          'modules': <String, Object?>{
            'animus:riding': <String, Object?>{'enabled': true, 'speed': 5},
          },
        },
      ),
    ]);
    final TownPerson horse = town.people.single;
    town.press(horse);
    _pass(town, 1);
    expect(town.seat, (on: horse, rides: true));
    town
      ..yaw = -90
      ..steers = (ahead: 1, left: 0);
    _pass(town, 40);
    expect(horse.place.x, closeTo(10, .3));
    expect(town.feet.y, greaterThan(64.5));
    town.leaves();
    expect(town.seat, isNull);
    expect(town.sent!.place.y, 64);
    final Place left = horse.place;
    _pass(town, 40);
    expect(horse.place, left);
  });

  test('it goes home once it has nothing to do', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'modules': <String, Object?>{
            'animus:home': <String, Object?>{'enabled': true, 'x': 4, 'y': 64, 'z': 0, 'delayTicks': 40, 'return': 'walk'},
          },
        },
      ),
    ]);
    _pass(town, 39);
    expect(town.people.single.place.x, 0);
    _pass(town, 61);
    expect(town.people.single.place, const Place(4, 64, 0));
    expect(town.people.single.lead, TownLead.nobody);
  });

  test('it spends the day where its schedule has it', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'modules': <String, Object?>{
            'animus:schedule': <String, Object?>{
              'locations': <Object?>[
                <String, Object?>{'name': 'forge', 'x': 3, 'y': 64, 'z': 0, 'time': 0},
                <String, Object?>{'name': 'bed', 'x': -3, 'y': 64, 'z': 0, 'time': 13000, 'pose': 'sleeping'},
              ],
            },
          },
        },
      ),
    ]);
    _pass(town, 100);
    expect(town.people.single.place, const Place(3.5, 64, .5));
    town.time = 13000;
    _pass(town, 120);
    expect(town.people.single.place, const Place(-2.5, 64, .5));
    expect(town.people.single.file['pose'], 'sleeping');
  });

  test('its viewers keep it from a player without the permission', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'viewers': <String, Object?>{
            'mode': 'allow',
            'permissions': <Object?>['town.friend'],
          },
        },
      ),
    ]);
    expect(town.people.single.shows, isTrue);
    town.player.nodes['town.friend'] = false;
    expect(town.people.single.shows, isFalse);
  });

  test('a shop opens over the town, and what is bought is his', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        0,
        more: const <String, Object?>{
          'modules': <String, Object?>{
            'animus:gui': <String, Object?>{
              'open': <String, Object?>{'id': 'town:chest'},
            },
          },
        },
      ),
      _file(DocumentKind.inventory, 'town:chest', const <String, Object?>{
        'title': 'Chest',
        'resolution': '9x1',
        'slots': <String, Object?>{
          '0': <String, Object?>{
            'type': 'button',
            'icon': <String, Object?>{'item': 'minecraft:bread'},
            'actions': <Object?>[
              <String, Object?>{'type': 'message', 'message': 'Pressed'},
              <String, Object?>{'type': 'close'},
            ],
          },
        },
      }),
    ]);
    town.press(town.people.single);
    _pass(town, 2);
    expect(town.window, isNotNull);
    town.closes();
    expect(town.window, isNull);
    expect(town.lines.last.label, 'Closed');
  });

  test('an edit starts only the one it changed anew', () {
    final AnimusDocument smith = _npc('smith', _smith, 3);
    final TownRun town = _town(<AnimusDocument>[_npc('guard', _guard, 0), smith]);
    _pass(town, 30);
    final TownPerson first = town.people.last;
    town.update(
      WorkspaceSnapshot(
        id: 'town',
        name: 'Town',
        generation: 2,
        documents: <AnimusDocument>[
          _npc('guard', _guard, 0, more: const <String, Object?>{'name': 'Captain'}),
          smith,
        ],
      ),
    );
    expect(town.people, contains(first));
    expect(town.people.firstWhere((TownPerson each) => each.local == 'guard').born, 30);
    expect(town.people.firstWhere((TownPerson each) => each.local == 'guard').name, 'Captain');
  });

  test('a patrol finds its way over the land of a server, once that is here', () {
    final TownRun town = _town(<AnimusDocument>[
      _npc(
        'guard',
        _guard,
        .5,
        more: const <String, Object?>{
          'position': <String, Object?>{'world': 'world', 'x': .5, 'y': 64, 'z': .5, 'yaw': 0, 'pitch': 0},
          'modules': <String, Object?>{
            'animus:navigation': <String, Object?>{
              'enabled': true,
              'waitTicks': 0,
              'loop': true,
              'points': <Object?>[
                <String, Object?>{'x': .5, 'y': 64, 'z': .5},
                <String, Object?>{'x': 5.5, 'y': 64, 'z': .5},
              ],
            },
          },
        },
      ),
    ]);
    Iterable<double> heights(int ticks) => <double>[for (int tick = 0; tick < ticks; tick++) (town..step()).people.single.place.y];
    expect(heights(200).toSet(), <double>{64});
    town.land = const WayLand();
    expect(heights(200).reduce(math.max), greaterThanOrEqualTo(65));
  });
}
