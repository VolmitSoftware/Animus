import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/screens/town/town_triggers.dart';
import 'package:test/test.dart';

final class _Town {
  final List<(int, String, String?)> started = <(int, String, String?)>[];
  final List<TownTrigger> running = <TownTrigger>[];
  bool refuses = false;
  int tick = 0;

  late final TownTriggers triggers = TownTriggers((TownTrigger trigger, {required JsonMap context, String? player}) {
    if (refuses) return false;
    started.add((tick, trigger.id, player));
    running.add(trigger);
    return true;
  });

  void bind(JsonMap trigger) => triggers.bind('npc', <String, JsonMap>{
    'town:talk': <String, Object?>{
      'triggers': <Object?>[
        <String, Object?>{'id': 'go', ...trigger},
      ],
    },
  }, tick: tick);

  TownTrigger get only => triggers.of('npc').single;

  void to(int until) {
    while (tick < until) {
      tick++;
      triggers.pump(tick);
    }
  }

  void click() => triggers.fire(only, tick: tick, player: 'you');

  void end() => triggers.ended(running.removeAt(0));
}

void main() {
  test('a click starts, waits its cooldown and is dropped while the last one runs', () {
    final _Town town = _Town()..bind(<String, Object?>{'event': 'interaction'});
    town.click();
    town.to(1);
    expect(town.started, <(int, String, String?)>[(1, 'go', 'you')]);
    town.to(30);
    town.click();
    town.to(31);
    expect(town.started, hasLength(1), reason: 'it still runs');
    town.end();
    town.click();
    town.to(32);
    expect(town.started, hasLength(2));
    town.end();
    town.click();
    town.to(33);
    expect(town.started, hasLength(2), reason: 'twenty ticks have to pass');
  });

  test('with a queue the next click waits for the run before it, but not for ever', () {
    final _Town town = _Town()..bind(<String, Object?>{'event': 'interaction', 'queue': true, 'playerCooldownTicks': 0});
    for (int click = 0; click < 5; click++) {
      town.click();
    }
    town.to(1);
    expect(town.started, hasLength(1));
    town.end();
    town.to(2);
    expect(town.started, hasLength(2), reason: 'two wait for one trigger');
    town.end();
    town.to(3);
    expect(town.started, hasLength(2));
    town.click();
    town.to(4);
    town.click();
    town.to(200);
    town.end();
    town.to(201);
    expect(town.started, hasLength(3), reason: 'it waited more than a hundred ticks');
  });

  test('a timer comes round, and never two at once', () {
    final _Town town = _Town()..bind(<String, Object?>{'event': 'timer', 'intervalTicks': 40});
    town.to(130);
    expect(town.started, <(int, String, String?)>[(40, 'go', null)]);
    town.end();
    town.to(131);
    expect(town.started.last.$1, 131);
  });

  test('a cooldown of its own holds back everybody', () {
    final _Town town = _Town()..bind(<String, Object?>{'event': 'interaction', 'cooldownTicks': 100, 'queue': true});
    town.click();
    town.to(1);
    town.end();
    town.to(50);
    town.click();
    town.to(100);
    expect(town.started, hasLength(1));
    town.click();
    town.to(101);
    expect(town.started, hasLength(2));
  });

  test('one that cannot start leaves the way free', () {
    final _Town town = _Town()
      ..bind(<String, Object?>{'event': 'interaction', 'playerCooldownTicks': 0})
      ..refuses = true;
    town.click();
    town.to(1);
    town.refuses = false;
    town.click();
    town.to(2);
    expect(town.started, hasLength(1));
  });

  test('an edited character begins anew', () {
    final _Town town = _Town()..bind(<String, Object?>{'event': 'timer', 'intervalTicks': 40});
    town.to(30);
    town.bind(<String, Object?>{'event': 'timer', 'intervalTicks': 60});
    town.to(100);
    expect(town.started.single.$1, 90);
  });

  test('words are matched as on the server', () {
    expect(townMatches('*Hello*', 'well, hello there'), isTrue);
    expect(townMatches('hello', 'hello there'), isFalse);
    expect(townKeyMatches('guard,smith*', 'smith_2'), isTrue);
    expect(townKeyMatches('sheep', 'minecraft:sheep'), isTrue);
    expect(townKeyMatches('minecraft:cow', 'minecraft:sheep'), isFalse);
  });
}
