import 'dart:math' as math;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/screens/town/town_schedule.dart';
import 'package:test/test.dart';

final class _Body implements ScheduledBody {
  _Body(this.file);

  @override
  JsonMap file;
  final List<Place> goals = <Place>[], looks = <Place>[];
  final List<String> commands = <String>[];
  double speed = 0;
  late void Function(int? tick) then;

  @override
  void walk(Place goal, double speed, void Function(int? tick) then) {
    goals.add(goal);
    this.speed = speed;
    this.then = then;
  }

  @override
  void look(Place at) => looks.add(at);

  @override
  void command(String command) => commands.add(command);
}

JsonMap _npc(List<JsonMap> locations) => <String, Object?>{
  'pose': 'sneaking',
  'equipment': <String, Object?>{
    'head': <String, Object?>{'id': 'minecraft:leather_helmet'},
  },
  'modules': <String, Object?>{
    'animus:schedule': <String, Object?>{'locations': locations},
  },
};

JsonMap _at(int time, int x, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'time': time, 'x': x, 'y': 64, 'z': 0, ...more};

void main() {
  test('it goes where the clock sends it and does there what the place says', () {
    final JsonMap npc = _npc(<JsonMap>[
      _at(0, 5, <String, Object?>{
        'yaw': 90,
        'pose': 'sitting',
        'clearEquipment': true,
        'equipment': <String, Object?>{
          'main_hand': <String, Object?>{'id': 'minecraft:bread'},
        },
        'skin': 'town:cook',
        'commands': <Object?>['say hi'],
      }),
      _at(6000, 9),
    ]);
    final _Body body = _Body(npc);
    final TownSchedule schedule = TownSchedule.of(npc, body, math.Random(1))!;
    schedule.step(20, time: 100, storm: false);
    expect(body.goals.single, const Place(5.5, 64, 0.5));
    expect(body.speed, 2);
    schedule.step(40, time: 120, storm: false);
    expect(body.goals, hasLength(1));
    body.then(50);
    expect(body.file['pose'], 'sitting');
    expect(asMap(body.file['equipment']).keys, <String>['main_hand']);
    expect(body.file['skin'], 'town:cook');
    expect(body.commands, <String>['say hi']);
    expect(body.looks.single.x, closeTo(1.5, 1e-9), reason: 'yaw 90 is west');
    schedule.step(60, time: 6000, storm: false);
    expect(body.goals.last, const Place(9.5, 64, 0.5));
    expect(body.file['pose'], 'sneaking', reason: 'it stands up in its own pose');
  });

  test('a way that something else ends is tried again after half a minute', () {
    final JsonMap npc = _npc(<JsonMap>[_at(0, 5)]);
    final _Body body = _Body(npc);
    final TownSchedule schedule = TownSchedule.of(npc, body, math.Random(1))!..step(20, time: 0, storm: false);
    body.then(null);
    schedule.step(600, time: 0, storm: false);
    expect(body.goals, hasLength(1));
    schedule.step(620, time: 0, storm: false);
    expect(body.goals, hasLength(2));
  });

  test('it wanders around its place and waits between', () {
    final JsonMap npc = _npc(<JsonMap>[
      _at(0, 5, <String, Object?>{
        'wander': <String, Object?>{'radius': 3, 'waitSeconds': 4},
      }),
    ]);
    final _Body body = _Body(npc);
    final TownSchedule schedule = TownSchedule.of(npc, body, math.Random(1))!..step(20, time: 0, storm: false);
    body.then(100);
    schedule.step(160, time: 0, storm: false);
    expect(body.goals, hasLength(1));
    schedule.step(180, time: 0, storm: false);
    expect(body.goals, hasLength(2));
    expect(body.goals.last.flatDistance(const Place(5.5, 64, 0.5)), lessThanOrEqualTo(3));
  });

  test('the weather picks the place', () {
    final JsonMap npc = _npc(<JsonMap>[
      _at(0, 5, <String, Object?>{'weather': 'clear'}),
      _at(0, 9, <String, Object?>{'weather': 'storm'}),
    ]);
    final _Body body = _Body(npc);
    final TownSchedule schedule = TownSchedule.of(npc, body, math.Random(1))!;
    expect(schedule.minds, isTrue);
    schedule.step(20, time: 0, storm: false);
    body.then(30);
    schedule.step(40, time: 0, storm: true);
    expect(body.goals.map((Place each) => each.x), <double>[5.5, 9.5]);
  });

  test('none without places', () {
    expect(TownSchedule.of(_npc(const <JsonMap>[]), _Body(const <String, Object?>{}), math.Random(1)), isNull);
  });
}
