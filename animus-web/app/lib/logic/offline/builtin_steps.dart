/// What the built-in actions and conditions do, as `BuiltinCapabilities`:
/// who an action is for, its defaults, what it answers and what it keeps.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../inspect/behavior_eval.dart';
import '../minecraft_ids.dart';
import 'behavior_memory.dart';
import 'behavior_run.dart';
import 'stage_event.dart';

/// The answers a server has and the editor has not.
abstract class BuiltinWorld {
  const BuiltinWorld();

  String? playerName(String player);
  bool inWorld(String npc, String world) => true;

  /// Where an NPC's anchor is, `[x, y, z]`, with its yaw; null when it has
  /// none of that name.
  ({List<double> at, double? yaw})? anchor(String npc, String name) => null;

  /// Whether a condition holds that only a server can tell. Asked of
  /// `animus:command` too: whether the behavior may run commands.
  bool holds(BehaviorAsk ask) => true;

  /// The result map of an action that reads or changes something real;
  /// [usual] is what it comes to when all of it works.
  JsonMap result(BehaviorAsk ask, JsonMap usual) => usual;

  /// How long the walk or recording of a step that waits for it takes, and
  /// how it ends when it does not arrive.
  ({int ticks, BehaviorAnswer? refused}) walk(BehaviorAsk ask, StageEvent event) => (ticks: 0, refused: null);
}

/// Capabilities a server behavior cannot run: they need an NPC.
const Set<String> npcOnlyCapabilities = <String>{
  'animus:say',
  'animus:look',
  'animus:navigate',
  'animus:stop-navigation',
  'animus:play-recording',
  'animus:resume-patrol',
  'animus:set-appearance',
  'animus:set-equipment', //
  'animus:set-attribute',
  'animus:combat-control',
  'animus:build',
  'animus:play-animation',
  'animus:stop-animation',
  'animus:npc-state',
  'animus:player-in-range',
  'animus:choices',
};

/// How long a step waits for its walk when it names no `timeoutTicks`.
const int builtinWaitTicks = 1200;

typedef BuiltinOutcome = ({StageEvent? event, BehaviorAnswer answer, int ticks});

/// The spawned state and health an `npc-state` step asks for.
bool npcStateHolds(JsonMap arguments, {required bool spawned, required double health}) {
  final double? least = asDouble(arguments['minimumHealth']), most = asDouble(arguments['maximumHealth']);
  return (arguments['spawned'] is! bool || arguments['spawned'] == spawned) && (least == null || health >= least) && (most == null || health <= most);
}

final class BuiltinSteps {
  BuiltinSteps({required this.memory, required this.random, required this.world});

  final BehaviorMemory memory;
  final math.Random random;
  final BuiltinWorld world;

  /// Each player's sidebar, which `add` and `set_line` change.
  final Map<String, ({String title, List<String> lines})> _sidebars = <String, ({String title, List<String> lines})>{};

  static bool knows(String capability, {required bool condition}) => (condition ? _conditions : _actions).containsKey(capability);
  static Iterable<String> get capabilities => _actions.keys.followedBy(_conditions.keys);

  /// Text that players read cannot carry a placeholder; a command takes only
  /// single words.
  static BehaviorHoles holes(String capability) => switch (capability) {
    'animus:command' => BehaviorHoles.safe,
    'animus:say' || 'animus:choices' || 'animus:message' || 'animus:title' || 'animus:actionbar' => BehaviorHoles.plain,
    _ => BehaviorHoles.raw,
  };

  /// Does [ask]. A refusal ends the run and leaves no event.
  BuiltinOutcome run(BehaviorAsk ask) {
    final _Step step = _Step(this, ask);
    try {
      if (step.server && npcOnlyCapabilities.contains(ask.capability)) throw _Step._noNpc;
      if (ask.condition) return (event: null, answer: BehaviorAnswer.decided(_conditions[ask.capability]!(step)), ticks: 0);
      final JsonMap result = _actions[ask.capability]!(step);
      final BehaviorAnswer answer = step.refused ?? BehaviorAnswer.done(result);
      return (event: step.event, answer: answer, ticks: step.ticks);
    } on _Refused catch (refused) {
      return (event: null, answer: BehaviorAnswer.refused(refused.status, refused.code, refused.message), ticks: 0);
    }
  }

  static const Map<String, bool Function(_Step step)> _conditions = <String, bool Function(_Step step)>{
    'animus:has-permission': _Step.asksPlayer,
    'animus:can-afford': _Step.asksNamed,
    'animus:commands-allowed': _Step.asksServer,
    'animus:npc-state': _Step.asksServer,
    'animus:player-in-range': _Step.inRange,
    'animus:flag-state': _Step.flagState,
    'animus:quest-state': _Step.questState,
    'animus:quest-status': _Step.questStatus,
    'animus:can-fit': _Step.asksNamed,
  };

  static const Map<String, JsonMap Function(_Step step)> _actions = <String, JsonMap Function(_Step step)>{
    'animus:say': _Step.say,
    'animus:choices': _Step.choices,
    'animus:command': _Step.command,
    'animus:navigate': _Step.navigate,
    'animus:stop-navigation': _Step.stopNavigation,
    'animus:play-recording': _Step.playRecording,
    'animus:resume-patrol': _Step.resumePatrol,
    'animus:look': _Step.look,
    'animus:pose': _Step.shows,
    'animus:animate': _Step.shows,
    'animus:set-appearance': _Step.appearance,
    'animus:set-equipment': _Step.equipment,
    'animus:set-attribute': _Step.attribute,
    'animus:play-sound': _Step.sound,
    'animus:spawn-particle': _Step.particle,
    'animus:combat-control': _Step.combat,
    'animus:open-shop': _Step.openShop,
    'animus:open-gui': _Step.openGui,
    'animus:build': _Step.build,
    'animus:play-animation': _Step.playAnimation,
    'animus:stop-animation': _Step.stopAnimation,
    'animus:set-flag': _Step.setFlag,
    'animus:set-quest-state': _Step.setQuest,
    'animus:advance-quest-state': _Step.advanceQuest,
    'animus:start-quest': _Step.quest,
    'animus:advance-quest': _Step.quest,
    'animus:complete-quest': _Step.quest,
    'animus:quest-objective': _Step.objective,
    'animus:message': _Step.message,
    'animus:title': _Step.title,
    'animus:actionbar': _Step.actionbar,
    'animus:bossbar': _Step.bossbar,
    'animus:sidebar': _Step.sidebar,
    'animus:ray-trace': _Step.rayTrace,
    'animus:read-block': _Step.readBlock,
    'animus:explode': _Step.explode,
    'animus:look-close': _Step.shows,
    'animus:teleport': _Step.teleport,
    'animus:give-item': _Step.giveItem,
    'animus:read-inventory': _Step.readInventory,
    'animus:take-item': _Step.takeItem,
    'animus:charge': _Step.charge,
    'animus:give-book': _Step.giveBook,
  };
}

final class _Refused implements Exception {
  const _Refused(this.status, this.code, this.message);

  final String status, code, message;
}

/// What `charge` takes and `can-afford` asks for. One `match` goes for all items.
JsonMap stepCost(JsonMap arguments) => <String, Object?>{
  'money': arguments['money'] ?? 0,
  'levels': arguments['levels'] ?? 0,
  'items': <Object?>[
    for (final JsonMap item in asList(arguments['items']).map(asMap))
      <String, Object?>{'item': normalizeMinecraftId(asString(asMap(item['item'])['id'])), 'amount': item['amount'], 'match': arguments['match'] ?? 'strict'},
  ],
};

/// A step while it is done. Every method is one capability.
final class _Step {
  _Step(this.steps, this.ask) : given = ask.arguments;

  final BuiltinSteps steps;
  final BehaviorAsk ask;
  final JsonMap given;

  /// What the step leaves for the stage, and what its wait came to.
  StageEvent? event;
  BehaviorAnswer? refused;
  int ticks = 0;

  static const _Refused _noNpc = _Refused('invalid', 'no-npc', 'A server behavior has no NPC for this step.');

  bool get server => ask.run.behavior['server'] == true;

  String? text(String key) => asString(given[key]);
  bool flag(String key, {bool otherwise = false}) => given[key] is bool ? given[key]! as bool : otherwise;

  /// The player who started the run.
  String get trigger => ask.subject.player ?? (throw const _Refused('invalid', 'no-triggering-player', 'No player started this, and the step needs one.'));

  /// The player the step names, else the one who started the run.
  String get player => text('player') ?? trigger;
  String get npc => text('npc') ?? (server ? '' : ask.subject.npc);

  JsonMap shown(JsonMap values, {String? npc}) {
    event = StageEvent(ask.tick, npc ?? this.npc, ask.capability.substring('animus:'.length), values);
    return const <String, Object?>{};
  }

  /// Shows [values] and says that one player was reached.
  JsonMap delivered(JsonMap values, {bool reached = true}) {
    shown(values);
    return <String, Object?>{'delivered': reached ? 1 : 0};
  }

  /// [written] with `{player_name}` replaced; [who] is asked for only then.
  String named(String written, String? Function() who) {
    if (!written.contains('{player_name}')) return written;
    final String? player = who();
    if (player == null) return written;
    final String name = steps.world.playerName(player) ?? (throw const _Refused('unavailable', 'player-name-unknown', "The player's name is not known."));
    return written.replaceAll('{player_name}', BehaviorHoles.plain.write(name)!);
  }

  /// Who hears or sees an effect: one player, or everyone within a radius.
  JsonMap get audience => text('audience') == 'nearby' ? <String, Object?>{'radius': given['radius'] ?? 16} : <String, Object?>{'player': player};

  /// `x`, `y` and `z`, or the point of a `location`, and the world it names.
  ({List<double> at, String? world})? get position {
    final String? location = text('location');
    if (location == null) {
      final double? x = asDouble(given['x']), y = asDouble(given['y']), z = asDouble(given['z']);
      return x == null || y == null || z == null ? null : (at: <double>[x, y, z], world: null);
    }
    final List<String> parts = location.split(',');
    final List<double?> axes = <double?>[for (final String part in parts.take(3)) double.tryParse(part.trim())];
    final String world = parts.length == 4 ? parts[3].trim() : '';
    if (parts.length < 3 || parts.length > 4 || axes.any((double? axis) => axis == null || !axis.isFinite) || parts.length == 4 && world.isEmpty) {
      throw const _Refused('invalid', 'location-syntax', 'A location is written x,y,z or x,y,z,world.');
    }
    return (at: <double>[for (final double? axis in axes) axis!], world: parts.length == 4 ? world : null);
  }

  ({List<double> at, double? yaw}) anchor(String name) =>
      steps.world.anchor(npc, name) ?? (throw _Refused('not_found', 'anchor-unknown', 'The NPC has no anchor $name.'));

  JsonMap result(JsonMap usual) => steps.world.result(ask, usual);

  // --- conditions --------------------------------------------------------------

  static bool asksServer(_Step step) => step.steps.world.holds(step.ask);
  static bool asksPlayer(_Step step) => step.ask.subject.player != null && asksServer(step);
  static bool asksNamed(_Step step) => (step.ask.subject.player != null || step.given.containsKey('player')) && asksServer(step);
  static bool inRange(_Step step) => (step.flag('anyPlayer') || step.ask.subject.player != null) && asksServer(step);
  static bool questStatus(_Step step) => step.player.isNotEmpty && asksServer(step);

  /// The key of the flag or quest the step names.
  String slot(String owner) {
    final String scope = text('scope') ?? 'player';
    if ((scope == 'npc' || scope == 'relationship') && server && !given.containsKey('npc')) throw _noNpc;
    final String? player = given.containsKey('player') ? this.player : ask.subject.player;
    if (BehaviorMemory.needsPlayer(scope) && player == null) trigger;
    return BehaviorMemory.key(owner, scope, text('name') ?? '', (npc: text('npc') ?? ask.subject.npc, player: player));
  }

  String get flagSlot => slot(BehaviorMemory.flags(ask.run.behaviorId));
  String get questSlot => slot(BehaviorMemory.quests(ask.run.behaviorId));

  /// An unset flag equals false and nothing else.
  static bool flagState(_Step step) => _same(step.steps.memory.read(step.flagSlot) ?? false, step.given['value'] ?? true);
  static bool _same(Object? left, Object? right) =>
      left.runtimeType == right.runtimeType || left is num && right is num || left is List && right is List || left is Map && right is Map
      ? displayValue(left) == displayValue(right)
      : false;

  static bool questState(_Step step) {
    final int stage = asInt(step.steps.memory.read(step.questSlot)) ?? 0;
    final int? equals = asInt(step.given['equals']), least = asInt(step.given['atLeast']), most = asInt(step.given['atMost']);
    return (equals == null || stage == equals) && (least == null || stage >= least) && (most == null || stage <= most);
  }

  // --- flags and quests -----------------------------------------------------------

  static JsonMap setFlag(_Step step) {
    final BehaviorMemory memory = step.steps.memory;
    final String slot = step.flagSlot;
    final int? seconds = asInt(step.given['expireSeconds']);
    if (step.flag('clear')) {
      memory.clear(slot);
    } else {
      memory.write(slot, step.given['value'] ?? true, expires: seconds == null ? null : memory.now + seconds * 1000);
    }
    return const <String, Object?>{};
  }

  static JsonMap setQuest(_Step step) {
    final int? below = asInt(step.given['random']);
    step.steps.memory.write(step.questSlot, below == null ? asInt(step.given['value']) ?? 0 : step.steps.random.nextInt(below));
    return const <String, Object?>{};
  }

  static JsonMap advanceQuest(_Step step) {
    final String slot = step.questSlot;
    final int now = asInt(step.steps.memory.read(slot)) ?? 0, next = now + (asInt(step.given['by']) ?? 1);
    final int? most = asInt(step.given['maximum']);
    final int stage = most == null ? next : math.min(next, math.max(now, most));
    step.steps.memory.write(slot, stage);
    return <String, Object?>{'value': stage};
  }

  /// A quest without a namespace is one of the behavior's own.
  JsonMap get questArguments {
    final String quest = text('quest') ?? '';
    return <String, Object?>{'player': player, 'quest': quest.contains(':') ? quest : '${BehaviorMemory.pack(ask.run.behaviorId)}:$quest'};
  }

  static JsonMap quest(_Step step) {
    step.shown(<String, Object?>{
      ...step.questArguments,
      ...switch (step.ask.capability) {
        'animus:start-quest' => <String, Object?>{'force': step.flag('force')},
        'animus:advance-quest' => <String, Object?>{'stage': ?step.given['stage']},
        _ => <String, Object?>{'rewards': step.flag('rewards', otherwise: true)},
      },
    });
    return step.result(const <String, Object?>{'stage': 1});
  }

  static JsonMap objective(_Step step) {
    final int amount = asInt(step.given['amount']) ?? 1;
    step.shown(<String, Object?>{...step.questArguments, 'objective': step.text('objective'), 'amount': amount});
    return step.result(<String, Object?>{'count': amount});
  }

  // --- words -----------------------------------------------------------------------

  static JsonMap say(_Step step) {
    final JsonMap audience = step.audience;
    final bool chat = step.flag('chat', otherwise: true);
    final String spoken = step.named(step.text('text') ?? '', () => step.player);
    return step.delivered(<String, Object?>{...audience, 'text': spoken, 'bubbleTicks': ?step.given['bubbleTicks'], 'chat': chat}, reached: chat);
  }

  static JsonMap choices(_Step step) => step.delivered(<String, Object?>{
    'player': step.trigger,
    'id': step.text('id'),
    'prompt': step.text('prompt') ?? '',
    'options': asList(step.given['options']),
  });

  static JsonMap message(_Step step) {
    final String written = step.text('text') ?? '';
    final String to = step.text('to') ?? 'trigger';
    String? here() => step.ask.subject.player;
    return step.delivered(switch (to) {
      'nearby' when step.server => throw const _Refused(
        'invalid',
        'message-needs-npc',
        'A message to everyone near needs an NPC, and a server behavior has none.',
      ),
      'nearby' => <String, Object?>{'to': to, 'radius': step.given['radius'] ?? 16, 'text': step.named(written, here)},
      'world' => <String, Object?>{'to': to, 'player': ?(step.server ? step.trigger : here()), 'text': step.named(written, here)},
      'all' || 'console' => <String, Object?>{'to': to, 'text': step.named(written, () => step.trigger), 'player': ?here()},
      _ => <String, Object?>{'to': 'player', 'player': step.player, 'text': step.named(written, () => step.player)},
    });
  }

  static JsonMap title(_Step step) {
    final String player = step.player;
    String? words(String key) => step.text(key) == null ? null : step.named(step.text(key)!, () => player);
    return step.delivered(<String, Object?>{
      'player': player,
      'title': ?words('title'),
      'subtitle': ?words('subtitle'),
      'fadeIn': step.given['fadeIn'] ?? 10,
      'stay': step.given['stay'] ?? 70,
      'fadeOut': step.given['fadeOut'] ?? 20,
    });
  }

  static JsonMap actionbar(_Step step) =>
      step.delivered(<String, Object?>{'player': step.player, 'text': step.named(step.text('text') ?? '', () => step.player)});

  /// Only what the step names; a new bar starts empty, white and solid.
  static JsonMap bossbar(_Step step) {
    final String player = step.player;
    return step.delivered(<String, Object?>{
      'player': player,
      'id': step.text('id'),
      'remove': step.text('operation') == 'remove',
      if (step.text('title') case final String title) 'title': step.named(title, () => player),
      for (final String key in const <String>['progress', 'color', 'style']) key: ?step.given[key],
    });
  }

  static JsonMap sidebar(_Step step) {
    final String player = step.player, operation = step.text('operation') ?? 'show';
    final Map<String, ({String title, List<String> lines})> sidebars = step.steps._sidebars;
    if (operation == 'remove') {
      sidebars.remove(player);
      return step.delivered(<String, Object?>{'player': player});
    }
    final List<String> given = jsonStrings(step.given['lines']);
    final ({String title, List<String> lines})? before = operation == 'show' ? null : sidebars[player];
    final List<String> lines = <String>[...?before?.lines];
    if (operation == 'set_line') {
      final int line = asInt(step.given['line']) ?? 1;
      while (lines.length < line) {
        lines.add('');
      }
      lines[line - 1] = given.firstOrNull ?? '';
    } else {
      lines.addAll(given.take(sidebarLines - lines.length));
    }
    final String title = step.text('title') ?? before?.title ?? '';
    sidebars[player] = (title: title, lines: lines);
    return step.delivered(<String, Object?>{
      'player': player,
      'title': title,
      'lines': <String>[...lines],
    });
  }

  // --- the NPC ----------------------------------------------------------------------

  /// A step whose arguments need nothing filled in.
  static JsonMap shows(_Step step) => step.shown(<String, Object?>{...step.given}..remove('npc'));

  static JsonMap look(_Step step) =>
      step.shown(step.given.containsKey('target') ? <String, Object?>{'player': step.trigger} : <String, Object?>{'at': step.position?.at});

  static JsonMap navigate(_Step step) {
    final String? route = step.text('route'), anchor = step.text('anchor');
    if (route != null) {
      step.shown(<String, Object?>{'route': route, 'wait': step.flag('wait')});
      return step.waits(const <String, Object?>{}, 'arrived');
    }
    final ({List<double> at, String? world})? place = anchor == null ? step.position : null;
    if (place?.world case final String world when !step.steps.world.inWorld(step.npc, world)) {
      throw const _Refused('invalid', 'location-in-another-world', 'The location is in another world.');
    }
    step.shown(<String, Object?>{
      'at': anchor == null ? place?.at : step.anchor(anchor).at,
      'mode': step.text('mode') ?? 'walk',
      'speed': step.given['speed'] ?? 2,
      'wait': step.flag('wait'),
    });
    return step.waits(step.result(const <String, Object?>{'route': 'walk-1'}), 'arrived');
  }

  static JsonMap playRecording(_Step step) {
    step.shown(<String, Object?>{'recording': step.text('recording'), 'playback': ?step.given['playback'], 'wait': step.flag('wait')});
    return step.waits(const <String, Object?>{}, 'finished');
  }

  JsonMap waits(JsonMap started, String finished) {
    if (!flag('wait')) return started;
    final ({int ticks, BehaviorAnswer? refused}) walk = steps.world.walk(ask, event!);
    final int most = asInt(given['timeoutTicks']) ?? builtinWaitTicks;
    ticks = math.min(walk.ticks, most);
    refused = walk.ticks > most ? const BehaviorAnswer.refused('failed', 'navigation-timeout', 'The NPC does not arrive in time.') : walk.refused;
    return <String, Object?>{...started, finished: true};
  }

  static JsonMap stopNavigation(_Step step) {
    step.shown(const <String, Object?>{});
    return step.result(const <String, Object?>{'stopped': true});
  }

  static JsonMap resumePatrol(_Step step) {
    step.shown(const <String, Object?>{});
    return step.result(const <String, Object?>{'result': 'resumed'});
  }

  static JsonMap appearance(_Step step) => step.shown(<String, Object?>{'name': ?step.text('name'), 'skin': ?step.text('skin'), 'reset': step.flag('reset')});

  static JsonMap equipment(_Step step) =>
      step.shown(<String, Object?>{'slot': step.text('slot'), if (step.text('item') case final String item) 'item': normalizeMinecraftId(item)});

  static JsonMap attribute(_Step step) => step.shown(<String, Object?>{
    'attribute': (step.text('attribute') ?? '').replaceFirst('minecraft:', ''),
    if (!step.flag('reset')) 'value': ?step.given['value'],
  });

  static JsonMap playAnimation(_Step step) => step.shown(<String, Object?>{
    'animation': step.text('animation'),
    'speed': step.given['speed'] ?? 1,
    'loop': ?step.given['loop'],
    'layer': step.given['layer'] ?? 0,
  });

  static JsonMap stopAnimation(_Step step) => step.shown(<String, Object?>{'layer': ?step.given['layer'], 'fadeTicks': step.given['fadeTicks'] ?? 0});

  static JsonMap combat(_Step step) {
    final String? target = step.text('target');
    return step.shown(<String, Object?>{'operation': step.text('operation'), 'target': ?(target == 'player' ? step.trigger : target)});
  }

  static JsonMap build(_Step step) {
    const Set<String> named = <String>{'operation', 'schematic', 'x', 'y', 'z', 'location'};
    return step.shown(<String, Object?>{
      'operation': step.text('operation'),
      'schematic': ?step.text('schematic'),
      'at': ?step.position?.at,
      'options': <String, Object?>{
        for (final MapEntry<String, Object?> option in step.given.entries)
          if (!named.contains(option.key)) option.key.toLowerCase(): '${option.value}',
      },
    });
  }

  // --- effects ---------------------------------------------------------------------

  /// Where an effect happens and who notices: at the NPC unless the step says
  /// `at: player` or there is no NPC.
  JsonMap get placed {
    final String at = text('at') ?? (server ? 'player' : 'npc');
    if (at == 'npc' && server) throw _noNpc;
    return <String, Object?>{if (at == 'player') 'atPlayer': text('atPlayer') ?? player, ...audience};
  }

  static JsonMap sound(_Step step) => step.delivered(<String, Object?>{
    ...step.placed,
    'sound': normalizeMinecraftId(step.text('sound')),
    'volume': step.given['volume'] ?? 1,
    'pitch': step.given['pitch'] ?? 1,
  });

  static JsonMap particle(_Step step) => step.delivered(<String, Object?>{
    ...step.placed,
    'particle': normalizeMinecraftId(step.text('particle')),
    'count': step.given['count'] ?? 1,
    'spread': step.given['spread'] ?? 0,
    'height': ?step.given['height'],
  });

  /// Fire and broken blocks need a setting of the server.
  static JsonMap explode(_Step step) {
    if (step.server && !step.given.containsKey('npc')) throw _noNpc;
    final ({List<double> at, String? world})? place = step.position;
    return step.shown(<String, Object?>{'at': ?place?.at, 'world': ?(place?.world ?? step.text('world')), 'power': step.given['power'] ?? 1});
  }

  // --- the player ----------------------------------------------------------------------

  static JsonMap openShop(_Step step) => step.delivered(<String, Object?>{'player': step.player, 'kind': 'shop', 'id': step.text('shop')});
  static JsonMap openGui(_Step step) =>
      step.delivered(<String, Object?>{'player': step.player, 'kind': step.text('kind') ?? 'inventory', 'id': step.text('gui')});

  static JsonMap command(_Step step) {
    if (!asksServer(step)) throw const _Refused('unavailable', 'privileged-capability-not-granted', 'The server does not let this behavior run commands.');
    final String as = step.text('as') ?? 'console';
    final String? player = as == 'player' ? step.player : null;
    String written = step.text('command') ?? '';
    if (written.contains('{player}')) written = written.replaceAll('{player}', step.player);
    return step.shown(<String, Object?>{
      'as': as,
      'player': ?player,
      'command': step.named(written, () => step.player),
      'permissions': jsonStrings(step.given['permissions']),
      'permissionTicks': step.given['permissionTicks'] ?? 0,
      'asOperator': step.flag('asOperator'),
    });
  }

  static JsonMap teleport(_Step step) {
    final String target = step.text('target') ?? 'player';
    final bool moves = target == 'npc' || step.given.containsKey('anchor');
    if (step.server && (moves || step.text('to') == 'npc')) throw _noNpc;
    JsonMap to;
    if (step.text('anchor') case final String name) {
      final ({List<double> at, double? yaw}) anchor = step.anchor(name);
      to = <String, Object?>{'at': anchor.at, 'yaw': ?anchor.yaw};
    } else if (step.text('to') case final String who) {
      to = <String, Object?>{'to': who == 'npc' ? 'npc' : step.player};
    } else {
      final ({List<double> at, String? world})? place = step.position;
      to = <String, Object?>{'at': place?.at, 'world': ?(place?.world ?? step.text('world')), 'yaw': ?step.given['yaw'], 'pitch': ?step.given['pitch']};
    }
    if (moves) return step.shown(<String, Object?>{'target': 'npc', ...to});
    step.shown(<String, Object?>{'target': 'player', 'player': step.player, ...to});
    return step.result(const <String, Object?>{'teleported': true});
  }

  static JsonMap giveItem(_Step step) {
    final JsonMap stack = asMap(step.given['stack']), item = stack.isEmpty ? step.given : stack;
    final int amount = asInt(step.given['amount']) ?? asInt(stack['amount']) ?? 1;
    step.shown(<String, Object?>{
      'player': step.player,
      'item': normalizeMinecraftId(asString(item['item'])),
      'amount': amount,
      'name': ?item['name'],
      'lore': jsonStrings(item['lore']),
      'enchantments': asMap(item['enchantments']),
    });
    return step.result(<String, Object?>{'given': amount});
  }

  static JsonMap takeItem(_Step step) {
    final int amount = asInt(step.given['amount']) ?? 1;
    step.shown(<String, Object?>{'player': step.player, 'item': normalizeMinecraftId(step.text('item')), 'amount': amount});
    final int taken = asInt(step.result(<String, Object?>{'taken': amount})['taken']) ?? 0;
    return <String, Object?>{'taken': taken.clamp(0, amount)};
  }

  static JsonMap giveBook(_Step step) {
    step.shown(<String, Object?>{'player': step.player, 'title': step.text('title'), 'author': step.text('author'), 'pages': asList(step.given['pages'])});
    return step.result(const <String, Object?>{'given': 1});
  }

  static JsonMap charge(_Step step) {
    step.shown(<String, Object?>{'player': step.player, ...stepCost(step.given)});
    final JsonMap result = step.result(const <String, Object?>{'charged': true});
    return result['charged'] == false ? throw const _Refused('conflict', 'cannot-afford', 'The player cannot pay this.') : result;
  }

  // --- what a server reads ---------------------------------------------------------------

  static JsonMap readInventory(_Step step) {
    step.shown(<String, Object?>{'player': step.player});
    return step.result(const <String, Object?>{'items': <Object?>[]});
  }

  static JsonMap rayTrace(_Step step) {
    step.shown(<String, Object?>{'player': step.player, 'range': step.given['range'] ?? 50});
    return step.result(const <String, Object?>{'location': '', 'block': ''});
  }

  static JsonMap readBlock(_Step step) {
    if (step.server) step.trigger;
    step.shown(<String, Object?>{'location': step.text('location') ?? ''});
    return step.result(const <String, Object?>{'block': ''});
  }
}

/// The most lines a sidebar shows.
const int sidebarLines = 15;
