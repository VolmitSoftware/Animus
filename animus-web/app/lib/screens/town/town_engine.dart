/// The behaviors of the town: the engine of the plugin, and what the town
/// answers it where a behavior alone would have to assume.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiColorize;
import '../../logic/gui/window_item.dart';
import '../../logic/inspect/behavior_eval.dart';
import '../../logic/inspect/behavior_facts.dart';
import '../../logic/minecraft_ids.dart';
import '../../logic/motion/place.dart';
import '../../logic/offline/behavior_engine.dart';
import '../../logic/offline/behavior_memory.dart';
import '../../logic/offline/behavior_run.dart';
import '../../logic/offline/builtin_steps.dart';
import '../../logic/offline/stage_event.dart';
import 'town_person.dart';
import 'town_player.dart';
import 'town_run.dart';
import 'town_triggers.dart';

/// A step that goes on once an NPC has got somewhere.
typedef _Wait = ({TownPerson person, int due, BehaviorCall call, BehaviorAnswer answer});

final class TownEngine extends BehaviorHost {
  TownEngine(this.town, {required int seed}) : _random = math.Random(seed);

  final TownRun town;
  final math.Random _random;
  final BehaviorMemory memory = BehaviorMemory(now: sampleNow);
  late final BehaviorEngine _engine = BehaviorEngine(this, memory: memory, random: _random);
  late final _TownWorld _world = _TownWorld(town);
  late final BuiltinSteps _steps = BuiltinSteps(memory: memory, random: _random, world: _world);
  final Map<BehaviorRun, TownTrigger> _started = <BehaviorRun, TownTrigger>{};
  final List<_Wait> _waits = <_Wait>[];

  void tick() {
    memory.now = sampleNow + town.tick * 50;
    _waits.removeWhere((_Wait each) {
      if (each.due > town.tick) return false;
      each.call.answer = each.answer;
      return true;
    });
    _engine.tick();
  }

  bool start(TownTrigger trigger, {required JsonMap context, String? player}) {
    final BehaviorRun run = _engine.start(trigger.behavior, (npc: trigger.npc, player: player), routine: asString(trigger.json['routine']), context: context);
    if (run.state == BehaviorState.failed) {
      _fails(trigger, run);
      return false;
    }
    _started[run] = trigger;
    return true;
  }

  /// Ends what runs on [npc], as when it goes away.
  void drop(String npc) {
    for (final BehaviorRun each in _engine.runs.where((BehaviorRun run) => run.subject.npc == npc).toList()) {
      _engine.cancel(each, 'npc-unavailable');
    }
  }

  /// Something else leads [person] now, so nobody waits for its walk.
  void replaced(TownPerson person) => _waits.removeWhere((_Wait each) {
    if (each.person != person) return false;
    each.call.answer = const BehaviorAnswer.refused('cancelled', 'navigation-cancelled', 'Something else led the NPC away.');
    return true;
  });

  /// Whether the trigger [json] of [behavior] keeps the click on [person].
  bool keeps(String behavior, JsonMap json, TownPerson person, JsonMap context) {
    final String? consume = asString(json['consume']);
    if (consume == null) return false;
    final BehaviorSubject subject = (npc: person.key, player: TownPlayer.uuid);
    String key(String owner, String scope, String name) => BehaviorMemory.key(owner, scope, name, subject);
    try {
      return evaluateBehaviorExpression(
            consume,
            BehaviorEvalScope(
              read: (String _) => null,
              flag: (String scope, String name) => memory.read(key(BehaviorMemory.flags(behavior), scope, name)),
              quest: (String scope, String name) => asInt(memory.read(key(BehaviorMemory.quests(behavior), scope, name))) ?? 0,
              random: _random,
              context: context,
              facts: facts(subject, behavior),
            ),
          ) ==
          true;
    } on Exception {
      // The server lets the click go on, too.
      return false;
    }
  }

  // --- the host ------------------------------------------------------------------

  @override
  BehaviorHoles holes(String capability) => BuiltinSteps.holes(capability);

  @override
  BehaviorCall call(BehaviorAsk ask) {
    if (!BuiltinSteps.knows(ask.capability, condition: ask.condition)) {
      return BehaviorCall(answer: ask.condition ? const BehaviorAnswer.decided(true) : const BehaviorAnswer.done());
    }
    _world
      ..led = null
      ..refusal = null;
    final BuiltinOutcome done = _steps.run(ask);
    final TownPerson? led = _world.led;
    if (done.event case final StageEvent event when led == null && _world.refusal == null) town.happens(event);
    if (_world.refusal case final String code) return BehaviorCall(answer: BehaviorAnswer.refused('conflict', code, _refusals[code] ?? code));
    if (led == null) return BehaviorCall(answer: done.answer, ticks: done.ticks);
    final BehaviorCall waits = BehaviorCall();
    _waits.add((person: led, due: town.tick + done.ticks + 1, call: waits, answer: done.answer));
    return waits;
  }

  static const Map<String, String> _refusals = <String, String>{
    'quest-unknown': 'There is no such quest.',
    'quest-active': 'The player is on this quest already.',
    'quest-refused': 'The player cannot take this quest now.',
    'quest-not-active': 'The player is not on this quest.',
    'objective-unknown': 'The stage of the quest has no such objective.',
  };

  (int, Map<String, JsonMap>)? _npcs;

  /// What everybody is like in this tick.
  Map<String, JsonMap> get _people {
    if (_npcs case (final int tick, final Map<String, JsonMap> facts) when tick == town.tick) return facts;
    final Map<String, JsonMap> made = <String, JsonMap>{for (final TownPerson each in town.people) each.key: _factsOf(each)};
    _npcs = (town.tick, made);
    return made;
  }

  JsonMap _factsOf(TownPerson person) => <String, Object?>{
    'name': asString(person.file['name']) ?? 'NPC',
    'id': person.local,
    'uuid': person.key,
    'spawned': person.alive,
    'health': person.health.left,
    ..._where(person.place),
    'citizens_id': '',
    'behaviors': asList(person.npc.json['behaviors']),
  };

  JsonMap _where(Place at) => <String, Object?>{'world': town.world, 'x': at.x, 'y': at.y, 'z': at.z, 'location': locationOf(at, town.world)};

  static String locationOf(Place at, String world) => '${at.x.toStringAsFixed(2)},${at.y.toStringAsFixed(2)},${at.z.toStringAsFixed(2)},$world';

  @override
  FactBook facts(BehaviorSubject subject, String behavior) => FactBook(
    player: subject.player,
    npc: subject.npc.isEmpty ? null : subject.npc,
    players: <String, JsonMap>{
      TownPlayer.uuid: <String, Object?>{
        ...sampleBook.players[TownPlayer.uuid]!,
        ..._where(town.feet),
        'level': town.player.goods.levels.toDouble(),
        'sneaking': town.sneaks,
      },
    },
    npcs: _people,
    server: <String, Object?>{...sampleBook.server, 'tick': town.tick.toDouble(), 'time_millis': memory.now},
    worlds: sampleBook.worlds,
    now: memory.now,
    anyName: sampleBook.anyName,
    playerFlags: memory.flagsOf('player', behavior),
    npcFlags: memory.flagsOf('npc', behavior),
    expiries: memory.flagExpiries(behavior, subject),
    playerExpiries: memory.playerExpiries(behavior),
  );

  @override
  void ended(BehaviorRun run) {
    final TownTrigger? trigger = _started.remove(run);
    if (trigger == null) return;
    town.triggers.ended(trigger);
    if (run.state != BehaviorState.completed && run.state != BehaviorState.cancelled) _fails(trigger, run);
  }

  void _fails(TownTrigger trigger, BehaviorRun run) => town.fails(trigger, run.message.isEmpty ? run.reason : run.message);
}

/// What a behavior asks of the server, as it is in the town.
final class _TownWorld extends BuiltinWorld {
  _TownWorld(this.town);

  final TownRun town;

  /// Whom the present step sent somewhere and waits for, and why it cannot do
  /// what it wants.
  TownPerson? led;
  String? refusal;

  TownPlayer get _player => town.player;

  @override
  String playerName(String player) => TownPlayer.name;

  @override
  bool inWorld(String npc, String world) => (sampleBook.worlds[world.toLowerCase()] ?? world) == town.world;

  @override
  ({List<double> at, double? yaw})? anchor(String npc, String name) => switch (asMap(town.personOf(npc)?.npc.json['anchors'])[name]) {
    {'x': final num x, 'y': final num y, 'z': final num z} && final JsonMap anchor => (
      at: <double>[x.toDouble(), y.toDouble(), z.toDouble()],
      yaw: asDouble(anchor['yaw']),
    ),
    _ => null,
  };

  static WindowItem _item(JsonMap arguments) {
    final JsonMap stack = asMap(arguments['stack']), item = stack.isEmpty ? arguments : stack;
    return WindowItem(
      normalizeMinecraftId(asString(item['item'])),
      name: switch (asString(item['name'])) {
        final String name => guiColorize(name),
        null => null,
      },
      lore: jsonStrings(item['lore']).map(guiColorize).toList(),
    );
  }

  static int _amount(JsonMap arguments) => asInt(arguments['amount']) ?? asInt(asMap(arguments['stack'])['amount']) ?? 1;

  static String _quest(BehaviorAsk ask) {
    final String quest = '${ask.arguments['quest']}';
    return quest.contains(':') ? quest : '${BehaviorMemory.pack(ask.run.behaviorId)}:$quest';
  }

  @override
  bool holds(BehaviorAsk ask) {
    final JsonMap arguments = ask.arguments;
    final TownPerson? person = town.personOf(asString(arguments['npc']) ?? ask.subject.npc);
    return switch (ask.capability) {
      'animus:has-permission' => _player.permitted('${arguments['permission']}'),
      'animus:can-afford' => _player.affords(stepCost(arguments)),
      'animus:can-fit' => _player.goods.room(_item(arguments)) >= _amount(arguments),
      'animus:npc-state' => npcStateHolds(arguments, spawned: person?.alive ?? false, health: person?.health.left ?? 0),
      'animus:player-in-range' => person != null && person.distance <= (asDouble(arguments['radius']) ?? 0),
      'animus:quest-status' => town.quests.statusOf(_quest(ask)) == arguments['status'],
      _ => true,
    };
  }

  @override
  JsonMap result(BehaviorAsk ask, JsonMap usual) {
    final JsonMap arguments = ask.arguments;
    switch (ask.capability) {
      case 'animus:give-item':
        _player.goods.add(_item(arguments), _amount(arguments));
      case 'animus:take-item':
        final int asked = _amount(arguments), has = _player.goods.count(_item(arguments), strict: false);
        final int taken = _player.carries ? asked : math.min(asked, has);
        _player.goods.remove(_item(arguments), math.min(asked, has), strict: false);
        return <String, Object?>{'taken': taken};
      case 'animus:charge':
        return <String, Object?>{'charged': _player.pays(stepCost(arguments))};
      case 'animus:start-quest':
        refusal = town.quests.start(_quest(ask), force: arguments['force'] == true);
      case 'animus:advance-quest':
        refusal = town.quests.advance(_quest(ask), asInt(arguments['stage']));
      case 'animus:complete-quest':
        refusal = town.quests.ends(_quest(ask), rewards: arguments['rewards'] != false);
      case 'animus:quest-objective':
        refusal = town.quests.counts(_quest(ask), '${arguments['objective']}', asInt(arguments['amount']) ?? 1);
      case 'animus:read-inventory':
        return <String, Object?>{
          'items': <Object?>[
            for (final (int slot, WindowItem? item) in _player.goods.bag.indexed)
              if (item != null) <String, Object?>{'slot': (slot + 9) % 36, 'item': item.id, 'amount': item.count, 'name': ?item.name},
          ],
        };
      case 'animus:ray-trace':
        return _seen;
      case 'animus:read-block':
        return <String, Object?>{'block': _under};
    }
    return usual;
  }

  /// The plain he looks at.
  static const String _under = 'minecraft:grass_block';
  JsonMap get _seen {
    final Place eye = town.eye;
    final double down = math.sin(town.pitch * math.pi / 180), along = math.cos(town.pitch * math.pi / 180), yaw = town.yaw * math.pi / 180;
    final double far = down <= 0 ? double.infinity : (eye.y - town.plan.ground) / down;
    if (far > 50) return const <String, Object?>{'location': '', 'block': ''};
    return <String, Object?>{
      'location': TownEngine.locationOf(eye + Place(-math.sin(yaw) * along, -down, math.cos(yaw) * along) * far, town.world),
      'block': _under,
    };
  }

  @override
  ({int ticks, BehaviorAnswer? refused}) walk(BehaviorAsk ask, StageEvent event) {
    final TownPerson? person = town.personOf(event.npc);
    town.happens(event);
    led = person;
    // One that goes on for ever ends in the time out of the step.
    return (ticks: person?.arrivesIn ?? 1 << 30, refused: null);
  }
}
