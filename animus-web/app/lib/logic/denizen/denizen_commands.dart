// A line-for-line copy of core's `DenizenCommands`: Denizen command lists as behavior nodes. Blocks, if/else and
// choose chains, loops and their stop/next, and each command with an Animus action. A command that cannot convert is
// kept in the report with its reason, and so is every line inside a block that is kept.
part of 'denizen_converter.dart';

/// The click-time condition of an NPC event and the `determine cancelled` line it reaches.
class _Consume {
  const _Consume(this.item, this.condition);

  final DenizenItem item;
  final String condition;
}

/// Converted steps, or the reason the command is kept.
class _Converted {
  const _Converted(this.steps, this.reason);

  _Converted.of(List<JObject> steps) : this(steps, '');

  const _Converted.kept(String reason) : this(const <JObject>[], reason);

  final List<JObject> steps;
  final String reason;
}

/// An action under construction: literal arguments, and expressions and templates that fill null placeholders.
class _Action {
  final JObject arguments = JObject();
  final JObject expressions = JObject();
  final JObject templates = JObject();

  void put(String key, JElement value) => arguments.add(key, value);

  void text(String key, _Text text) {
    if (!text.isDynamic) {
      arguments.addString(key, text.literal!);
      return;
    }
    arguments.add(key, JNull.instance);
    templates.addString('/$key', text.template);
  }

  void expression(String key, String expression) {
    arguments.add(key, JNull.instance);
    expressions.addString('/$key', expression);
  }

  JObject node(String capability) {
    final JObject node = actionNode(capability, arguments);
    if (expressions.isNotEmpty) node.add('expressions', expressions);
    if (templates.isNotEmpty) node.add('templates', templates);
    return node;
  }
}

JObject _plain(String type) => JObject()..addString('type', type);

String _raw(DenizenArg arg) => arg.prefix.isEmpty ? arg.value : '${arg.prefix}:${arg.value}';

bool _playerTarget(String value) {
  final String lowered = value.toLowerCase();
  return lowered == '<player>' || lowered == 'player';
}

bool _everyone(String value) => value.toLowerCase() == '<server.online_players>';

final RegExp _heldPlayerPattern = RegExp(r'^(?:player:)?<\[([a-z0-9_]{1,64})](?:\.(?:name|uuid))?>$', caseSensitive: false);

/// A player held in a definition, as Sentinel's target syntax names them: `player:<[target].name>` reads `<[target]>`.
String? _heldPlayer(String value) {
  final RegExpMatch? match = _heldPlayerPattern.firstMatch(value);
  return match == null ? null : '<[${match.group(1)}]>';
}

/// The player who triggered the behavior, as Sentinel's target syntax names them.
bool _triggeringPlayer(String value) {
  String lowered = value.toLowerCase();
  if (lowered.startsWith('player:')) lowered = lowered.substring(7);
  return lowered == '<player>' || lowered == '<player.name>' || lowered == '<player.uuid>';
}

bool _npcTarget(String value) {
  final String lowered = value.toLowerCase();
  return lowered == '<npc>' || lowered == 'npc';
}

bool _mentions(DenizenItem item, String text) {
  if (item.text.toLowerCase().contains(text)) return true;
  if (item.children != null) {
    for (final DenizenItem child in item.children!.items) {
      if (_mentions(child, text)) return true;
    }
  }
  return false;
}

bool _mentionsBody(DenizenItem item, String text) {
  for (final DenizenItem child in item.children!.items) {
    if (_mentions(child, text)) return true;
  }
  return false;
}

/// `cooldown <duration> (global)` in an interact script becomes its click trigger's player or global cooldown.
_Converted _cooldown(DenizenCommand command, _Scope scope) {
  if (scope.interact == null) return const _Converted.kept('cooldown belongs to an interact script');
  bool global = false;
  int? ticks;
  for (final DenizenArg arg in command.args) {
    if (arg.prefix.isEmpty && arg.value.toLowerCase() == 'global') {
      global = true;
    } else if (arg.prefix.isEmpty || arg.prefix == 'duration') {
      ticks = denizenTicks(arg.value);
    } else {
      return _Converted.kept('cooldown ${arg.prefix}: has no Animus equivalent');
    }
  }
  if (ticks == null) return const _Converted.kept('cooldown needs a literal duration');
  if (ticks > 72000) return const _Converted.kept('cooldown longer than an hour');
  if (global) {
    if (ticks > scope.doc.globalCooldown) scope.doc.globalCooldown = ticks;
  } else if (ticks > scope.doc.playerCooldown) {
    scope.doc.playerCooldown = ticks;
  }
  return _Converted.of(<JObject>[]);
}

_Action _reorder(_Action action, List<String> order) {
  final _Action sorted = _Action();
  for (final String key in order) {
    if (action.arguments.has(key)) sorted.arguments.add(key, action.arguments.get(key));
  }
  for (final MapEntry<String, JElement> entry in action.arguments.entries) {
    if (!sorted.arguments.has(entry.key)) sorted.arguments.add(entry.key, entry.value);
  }
  for (final MapEntry<String, JElement> entry in action.expressions.entries) {
    sorted.expressions.add(entry.key, entry.value);
  }
  for (final MapEntry<String, JElement> entry in action.templates.entries) {
    sorted.templates.add(entry.key, entry.value);
  }
  return sorted;
}

String _locationText(String value) {
  String text = value;
  if (text.toLowerCase().startsWith('l@')) text = text.substring(2);
  if (text.toLowerCase().startsWith('<location[') && text.endsWith(']>')) text = text.substring(10, text.length - 2);
  return text;
}

List<double>? _location(String value) {
  final List<String> parts = _locationText(value).split(',');
  if (parts.length < 3 || parts.length > 6) return null;
  final List<double> coordinates = <double>[];
  for (int index = 0; index < 3; index++) {
    if (!_full(r'-?[0-9]{1,8}(?:\.[0-9]{1,6})?', parts[index])) return null;
    coordinates.add(javaParseDouble(parts[index]));
  }
  return coordinates;
}

/// The world, yaw and pitch of a literal location: `x,y,z,world` or `x,y,z,pitch,yaw,world`.
List<String?>? _locationExtras(String value) {
  final List<String> parts = _locationText(value).split(',');
  if (parts.length == 4) return _full('[A-Za-z0-9_./-]{1,64}', parts[3]) ? <String?>[parts[3], null, null] : null;
  if (parts.length == 5 || parts.length == 6) {
    if (!_full(r'-?[0-9]{1,3}(?:\.[0-9]{1,6})?', parts[3]) || !_full(r'-?[0-9]{1,3}(?:\.[0-9]{1,6})?', parts[4])) return null;
    final String? world = parts.length == 6 ? parts[5] : null;
    if (world != null && !_full('[A-Za-z0-9_./-]{1,64}', world)) return null;
    return <String?>[world, parts[4], parts[3]];
  }
  return <String?>[null, null, null];
}

_Converted _walk(DenizenCommand command) {
  List<DenizenArg> plain = command.plain();
  if (plain.length != command.args.length) return const _Converted.kept('walk argument has no Animus equivalent');
  if (plain.length == 2 && _npcTarget(plain.first.value)) plain = plain.sublist(1, 2);
  if (plain.length != 1) return const _Converted.kept('walk needs one literal location');
  final List<double>? at = _location(plain.first.value);
  if (at == null) return const _Converted.kept('walk needs a literal location');
  return _Converted.of(<JObject>[
    actionNode(
        'animus:navigate',
        JObject()
          ..addDouble('x', at[0])
          ..addDouble('y', at[1])
          ..addDouble('z', at[2])),
  ]);
}

const Map<String, String> _slots = <String, String>{
  'hand': 'main_hand', 'offhand': 'off_hand', 'head': 'head', 'chest': 'chest', 'legs': 'legs', 'boots': 'feet',
};
const List<String> _slotOrder = <String>['hand', 'offhand', 'head', 'chest', 'legs', 'boots'];

/// A place held in a definition: `<[someone]>`, `<[someone].location>` or `<[someone].location.above[2]>`, as the
/// definition's tag and what follows it. The definition is read as players, so a fan-out over it shows the effect at
/// each player and skips anything that is no player.
final RegExp _heldPlacePattern = RegExp(r'^(<\[[A-Za-z0-9_]+])((?:\.location(?:\.above(?:\[[0-9.]{1,6}])?)?)?)>$');
final RegExp _abovePattern = RegExp(r'^<(?:player|npc)\.location\.above(?:\[([0-9]{1,2}(?:\.[0-9]{1,4})?)])?>$');

List<String>? _heldPlace(String value) {
  final RegExpMatch? match = _heldPlacePattern.firstMatch(value);
  return match == null ? null : <String>['${match.group(1)}>', match.group(2)!];
}

/// How far above the feet `<player.location.above[n]>` or `<npc.location.above[n]>` is: n, or 1 without it.
double? _above(String value) {
  final RegExpMatch? match = _abovePattern.firstMatch(value.toLowerCase());
  if (match == null) return null;
  final double height = match.group(1) == null ? 1 : javaParseDouble(match.group(1)!);
  return height <= 16 ? height : null;
}

/// Where a sound or particle plays: `player` or `npc`, or null when the place has no Animus equivalent.
String? _at(String value) {
  final String target = value.toLowerCase();
  if (target == '<player>' || target == '<player.location>' || target == '<player.eye_location>' || _full(r'<player\.location\.above(\[[0-9.]{1,6}])?>', target)) return 'player';
  if (target == '<npc>' || target == '<npc.location>' || target == '<npc.eye_location>' || _full(r'<npc\.location\.above(\[[0-9.]{1,6}])?>', target)) {
    return 'npc';
  }
  return null;
}

double? _number(String value, double minimum, double maximum) {
  if (!_full(r'[0-9]{1,4}(?:\.[0-9]{1,6})?', value)) return null;
  final double number = javaParseDouble(value);
  return number < minimum || number > maximum ? null : number;
}

const Map<String, String> _particleNames = <String, String>{
  'villager_happy': 'happy_villager', 'villager_angry': 'angry_villager', 'spell_witch': 'witch',
  'smoke_normal': 'smoke', 'smoke_large': 'large_smoke', 'explosion_normal': 'poof',
  'explosion_large': 'explosion', 'explosion_huge': 'explosion_emitter', 'water_splash': 'splash',
  'water_bubble': 'bubble', 'water_wake': 'fishing', 'suspended': 'underwater',
  'suspended_depth': 'underwater', 'crit_magic': 'enchanted_hit', 'spell': 'effect',
  'spell_instant': 'instant_effect', 'drip_water': 'dripping_water', 'drip_lava': 'dripping_lava',
  'enchantment_table': 'enchant', 'town_aura': 'mycelium', 'snowball': 'snowflake',
  'snow_shovel': 'snowflake', 'slime': 'item_slime', 'fireworks_spark': 'firework',
  'totem': 'totem_of_undying', 'mob_appearance': 'elder_guardian', 'water_drop': 'rain',
};
const Set<String> _dataParticles = <String>{
  'dust', 'redstone', 'block', 'block_crack', 'block_dust', 'item', 'item_crack', 'falling_dust', 'dust_color_transition',
  'vibration', 'entity_effect', 'spell_mob', 'spell_mob_ambient', 'block_marker', 'sculk_charge', 'shriek', 'dust_pillar', 'trail', 'legacy_block_marker',
};

/// [npcGiven] says the caller names the NPC with the npc argument, which a server behavior may do too.
_Converted _particle(DenizenCommand command, _Scope scope, bool npcGiven) {
  String? effect;
  String place = scope.server ? 'player' : 'npc';
  bool trigger = false;
  int? count;
  double? spread;
  double? height;
  for (final DenizenArg arg in command.args) {
    switch (arg.prefix) {
      case 'effect':
        effect = arg.value.toLowerCase();
      case 'at':
        final String? where = _at(arg.value);
        if (where == null) return const _Converted.kept('particles show only at the NPC or a player in Animus');
        place = where;
        height = _above(arg.value);
      case 'quantity':
        if (!_full('[0-9]{1,2}', arg.value) || int.parse(arg.value) < 1 || int.parse(arg.value) > 64) return const _Converted.kept('quantity must be from 1 to 64');
        count = int.parse(arg.value);
      case 'offset':
        double widest = 0;
        for (final String part in arg.value.split(',')) {
          final double? value = _number(part, 0, 8);
          if (value == null) return const _Converted.kept('offset must be from 0 to 8 blocks');
          widest = widest > value ? widest : value;
        }
        spread = widest;
      case 'targets':
        if (!_playerTarget(arg.value)) return const _Converted.kept('particles for other targets have no Animus equivalent');
        trigger = true;
      case 'visibility':
      case 'data':
        // range and particle speed are not carried; the docs list this
        break;
      default:
        return _Converted.kept('playeffect argument ${arg.prefix.isEmpty ? arg.value : '${arg.prefix}:'} has no Animus equivalent');
    }
  }
  if (place == 'npc' && scope.server && !npcGiven) return const _Converted.kept('particles at the NPC need an NPC; $_noNpc');
  if (effect == null || effect.contains('<')) return const _Converted.kept('playeffect needs a literal effect');
  String name = effect.startsWith('minecraft:') ? effect.substring(10) : effect;
  if (_dataParticles.contains(name)) return const _Converted.kept('particles that need extra data have no Animus equivalent');
  name = _particleNames[name] ?? name;
  if (!_full('[a-z0-9_]{1,64}', name)) return _Converted.kept('effect $effect has no particle key');
  final JObject arguments = JObject()..addString('particle', 'minecraft:$name');
  if (count != null) arguments.addInt('count', count);
  if (spread != null) arguments.addDouble('spread', spread);
  if (height != null) arguments.addDouble('height', height);
  if (place == 'player') {
    arguments.addString('at', 'player');
  } else if (!trigger) {
    arguments.addString('audience', 'nearby');
  }
  return _Converted.of(<JObject>[actionNode('animus:spawn-particle', arguments)]);
}

/// The resource key of a sound name read as the sound plays, as [denizenSoundKey] makes it from a written name: a key
/// stays, a dotted name gets the namespace, and a Bukkit name has its first and last underscores turned into dots.
String _soundKey(String name, bool custom) {
  final String words = "split($name, '_')";
  final String bukkit = custom ? name : "(contains($name, '.') ? $name : first($words) + '.' + join(slice($words, 1, len($words) - 1), '_') + '.' + last($words))";
  return "(contains($name, ':') ? $name : 'minecraft:' + $bukkit)";
}

/// [action] followed by the named arguments of [from], with their expressions.
_Action _merged(_Action action, _Action from, List<String> names) {
  for (final String name in names) {
    if (!from.arguments.has(name)) continue;
    action.arguments.add(name, from.arguments.get(name));
    if (from.expressions.has('/$name')) action.expressions.add('/$name', from.expressions.get('/$name'));
  }
  return action;
}

const Map<String, String> _animations = <String, String>{
  'arm_swing': 'swing', 'swing_main_hand': 'swing', 'arm_swing_offhand': 'swing_offhand', 'swing_off_hand': 'swing_offhand',
  'hurt': 'hurt', 'crit': 'crit', 'magic_crit': 'magic_crit', 'sit': 'sit', 'stop_sitting': 'stand',
  'sleep': 'sleep', 'stop_sleeping': 'wake', 'sneak': 'sneak', 'stop_sneaking': 'stand',
  'start_use_mainhand_item': 'use_item', 'stop_use_item': 'stop_using_item',
};

/// Denizen reads a prefix inside quotes too: `"title:Town gate"` is the title argument.
DenizenArg _quotedPrefix(DenizenArg arg, List<String> names) {
  if (!arg.quoted || arg.prefix.isNotEmpty) return arg;
  final int colon = arg.value.indexOf(':');
  if (colon <= 0 || !names.contains(arg.value.substring(0, colon).toLowerCase())) return arg;
  return DenizenArg(arg.value.substring(0, colon).toLowerCase(), arg.value.substring(colon + 1), true);
}

class _Commands {
  _Commands(this.converter, this.expressions);

  final _Converter converter;
  final _Expressions expressions;

  // ---- Blocks ----

  List<JObject> block(List<DenizenItem> items, int from, _Scope scope) {
    final List<JObject> steps = <JObject>[];
    for (int index = from; index < items.length; index++) {
      final DenizenItem item = items[index];
      final DenizenCommand command = denizenCommand(item.text);
      switch (command.name) {
        case 'stop':
          converter.outcome(scope, item, 'command', 'stop', true, '');
          steps.add(_plain('return'));
          preserveItems(scope, items, index + 1, 'never runs: after stop');
          return steps;
        case 'determine':
          bool passive = false;
          for (final DenizenArg arg in command.args) {
            if (arg.isWord('passively')) passive = true;
          }
          if (identical(item, scope.cancel)) {
            converter.outcome(scope, item, 'command', 'determine', true, '');
            if (passive) continue;
            steps.add(_plain('return'));
            preserveItems(scope, items, index + 1, 'never runs: after determine');
            return steps;
          }
          if (passive) {
            converter.outcome(
                scope,
                item,
                'command',
                'determine',
                false,
                const <String>['task', 'procedure'].contains(scope.container.type)
                    ? 'determine passively sets a value and goes on; a routine returns only by ending'
                    : scope.cancellable
                        ? 'only a top-level determine cancelled after plain guards and rate limits cancels the event in Animus; this one is not reached that way'
                        : "determine changes the event's outcome, and Animus cannot cancel or change this event");
            _hold(scope, item);
            continue;
          }
          steps.addAll(determine(item, command, scope));
          preserveItems(scope, items, index + 1, 'never runs: after determine');
          return steps;
        case 'if':
        case 'choose':
          int end = index + 1;
          if (command.name == 'if') {
            while (end < items.length && denizenCommand(items[end].text).name == 'else') {
              end++;
            }
          }
          final List<JObject>? chained = chain(items, index, end, scope);
          if (chained != null) {
            steps.addAll(chained);
          } else if (_held(scope, item, items.sublist(index, end))) {
            return close(scope, items, end, steps);
          }
          index = end - 1;
        case 'else':
          preserveTree(scope, item, 'else without a matching if');
          if (_held(scope, item, <DenizenItem>[item])) return close(scope, items, index + 1, steps);
        case 'ratelimit':
          if (item.children != null) {
            preserveTree(scope, item, 'no Animus equivalent for the ratelimit block');
          } else {
            final _Converted converted = ratelimit(item, command, scope);
            converter.outcome(scope, item, 'command', 'ratelimit', converted.reason.isEmpty, converted.reason);
            if (converted.reason.isEmpty) {
              steps.addAll(converted.steps);
              continue;
            }
          }
          _hold(scope, item);
          return close(scope, items, index + 1, steps);
        case 'random':
          if (item.children == null || command.args.isNotEmpty || item.children!.items.isEmpty) {
            preserveTree(scope, item, 'random needs a block of lines to choose from and no arguments');
            if (item.children != null && _stops(item.children!.items, const <String>{})) {
              _hold(scope, item);
              return close(scope, items, index + 1, steps);
            }
            continue;
          }
          steps.addAll(random(item, scope));
        case 'repeat':
        case 'foreach':
        case 'while':
          final List<JObject>? converted = item.children == null ? control(item, command, scope) : loop(item, command, scope);
          if (converted != null) {
            steps.addAll(converted);
          } else if (_held(scope, item, <DenizenItem>[item])) {
            return close(scope, items, index + 1, steps);
          }
        default:
          if (item.children != null) {
            preserveTree(scope, item, 'no Animus equivalent for the ${command.name} block');
            if (_stops(item.children!.items, const <String>{})) {
              _hold(scope, item);
              return close(scope, items, index + 1, steps);
            }
            continue;
          }
          final _Pending pending = _Pending();
          final _Converted converted = simple(command, scope, pending);
          converter.outcome(scope, item, 'command', command.name, converted.reason.isEmpty, converted.reason);
          if (converted.reason.isEmpty) {
            steps
              ..addAll(pending.steps)
              ..addAll(converted.steps);
            continue;
          }
          if (_guards.contains(command.name)) _hold(scope, item);
          if (_stops(<DenizenItem>[item], const <String>{})) return close(scope, items, index + 1, steps);
      }
    }
    return steps;
  }

  /// Commands that limit or end a run; when one does not convert, the behavior is held back from binding.
  static const Set<String> _guards = <String>{'stop', 'determine', 'queue', 'inject', 'ratelimit', 'cooldown'};

  /// Records a guard or stop that did not convert, which holds its behavior back from binding until an admin reviews it.
  static void _hold(_Scope scope, DenizenItem item) => scope.doc.held.add('${scope.container.file}:${item.line}');

  /// Holds the behavior for a kept control block; true when the block may end the script, so the routine must end too.
  static bool _held(_Scope scope, DenizenItem item, List<DenizenItem> trees) {
    _hold(scope, item);
    return _stops(trees, const <String>{});
  }

  /// Fails closed after a kept line that may end the script: the routine returns there, as if the guard had stopped it,
  /// and every later line is kept, so nothing a guard protected runs unchecked.
  List<JObject> close(_Scope scope, List<DenizenItem> items, int from, List<JObject> steps) {
    steps.add(_plain('return'));
    preserveItems(scope, items, from, 'never runs: after a line that did not convert and may stop the script; the routine ends there');
    return steps;
  }

  /// Whether running these lines may end the script or the loop around them: a `stop`, a `determine` that is not
  /// passive, a `queue` command, an `inject` (its task may stop), a `ratelimit`, or a loop's stop or next that no loop
  /// inside these lines takes. [loops] are the loop kinds already inside.
  static bool _stops(List<DenizenItem> items, Set<String> loops) {
    for (final DenizenItem item in items) {
      final DenizenCommand command = denizenCommand(item.text);
      final String name = command.name;
      switch (name) {
        case 'stop':
        case 'queue':
        case 'inject':
        case 'ratelimit':
          return true;
        case 'determine':
          if (!command.args.any((DenizenArg arg) => arg.isWord('passively'))) return true;
        case 'foreach':
        case 'repeat':
        case 'while':
          if (item.children == null) {
            if (!loops.contains(name)) return true;
            continue;
          }
          if (_stops(item.children!.items, <String>{...loops, name})) return true;
          continue;
        default:
      }
      if (item.children != null && _stops(item.children!.items, loops)) return true;
    }
    return false;
  }

  void preserveTree(_Scope scope, DenizenItem item, String reason) {
    converter.outcome(scope, item, 'command', denizenCommand(item.text).name, false, reason);
    if (item.children != null) preserveItems(scope, item.children!.items, 0, reason.startsWith('inside ') ? reason : 'inside a block that is kept: $reason');
  }

  void preserveItems(_Scope scope, List<DenizenItem> items, int from, String reason) {
    for (int index = from; index < items.length; index++) {
      preserveTree(scope, items[index], reason);
    }
  }

  /// The `consume` condition of an NPC click event, or the `cancel` condition of a cancellable server event: the event's
  /// switch guards, the top-level `if ...: stop` guards and the top-level `ratelimit` windows before a top-level
  /// `determine cancelled`, all of which hold when the event reaches it. A rate-limited event is therefore left alone, as
  /// in Denizen, where the script stops before it cancels. Other lines in between run without deciding anything. Null
  /// when the event never cancels or when something before the cancel cannot be decided as the event happens: a block,
  /// a wait, or a guard that reads definitions, runs a procedure or checks a permission.
  _Consume? consume(List<DenizenItem> items, List<_Cond> guards, _Scope scope) {
    final List<String> parts = <String>[];
    for (final _Cond guard in guards) {
      if (_capabilities(guard)) return null;
      parts.add(_render(guard));
    }
    for (int index = 0; index < items.length; index++) {
      final DenizenItem item = items[index];
      final DenizenCommand command = denizenCommand(item.text);
      if (command.name == 'determine') {
        bool cancelled = false;
        for (final DenizenArg arg in command.args) {
          if (arg.isWord('cancelled')) {
            cancelled = true;
          } else if (!arg.isWord('passively')) {
            return null;
          }
        }
        if (!cancelled || item.children != null) return null;
        return _Consume(item, parts.isEmpty ? 'true' : parts.join(' && '));
      }
      if (command.name == 'wait') return null;
      if (command.name == 'ratelimit' && item.children == null) {
        final String? window = ratelimitFlag(item, command, scope);
        if (window == null) return null;
        parts.add("!has_flag('player', ${_quote(window)})");
        continue;
      }
      if (item.children == null) continue;
      if (command.name != 'if' || index + 1 < items.length && denizenCommand(items[index + 1].text).name == 'else') return null;
      final List<DenizenItem> body = item.children!.items;
      if (body.isEmpty || denizenCommand(body.last.text).name != 'stop' || body.last.children != null) return null;
      final List<String> tokens = <String>[];
      denizenSplit(item.text, tokens, <bool>[]);
      final _Scope probe = _Scope.of(_Doc(false), false, scope.container, null, -1, scope.context);
      final _Pending pending = _Pending();
      final _Result<_Cond> condition = expressions.condition(tokens.sublist(1), probe, pending);
      if (condition.failed || pending.steps.isNotEmpty || probe.doc.variables.isNotEmpty || probe.doc.routines.isNotEmpty || _capabilities(condition.value!)) {
        return null;
      }
      final _Cond stops = condition.value!;
      final String rendered = _render(stops);
      if (rendered == 'true') return null;
      if (rendered == 'false' || rendered == '!(true)') continue;
      parts.add(stops is _Not ? _render(stops.inner) : '!($rendered)');
    }
    return null;
  }

  /// `ratelimit <player> 2s`: a per-player flag that expires after the window, checked and set where the line runs.
  /// Expiry counts whole seconds.
  _Converted ratelimit(DenizenItem item, DenizenCommand command, _Scope scope) {
    if (command.args.length != 2 || command.args.first.prefix.isNotEmpty || !_playerTarget(command.args.first.value)) {
      return const _Converted.kept('ratelimit keyed on anything but the player has no Animus equivalent');
    }
    final int? ticks = denizenTicks(_raw(command.args[1]));
    if (ticks == null) return const _Converted.kept('ratelimit needs a literal duration');
    final int seconds = (ticks + 19) ~/ 20 < 1 ? 1 : (ticks + 19) ~/ 20;
    if (seconds > 31536000) return const _Converted.kept('ratelimit longer than a year');
    final String flag = ratelimitFlag(item, command, scope)!;
    final JObject guard = JObject()
      ..addString('type', 'condition')
      ..addString('expression', "has_flag('player', ${_quote(flag)})")
      ..add('then', _plain('return'));
    final JObject arguments = JObject()
      ..addString('name', flag)
      ..addString('scope', 'player')
      ..addInt('expireSeconds', seconds);
    return _Converted.of(<JObject>[guard, actionNode('animus:set-flag', arguments)]);
  }

  /// The flag of a `ratelimit <player> <duration>` line that converts; null for any other ratelimit.
  String? ratelimitFlag(DenizenItem item, DenizenCommand command, _Scope scope) {
    if (command.args.length != 2 || command.args.first.prefix.isNotEmpty || !_playerTarget(command.args.first.value)) return null;
    final int? ticks = denizenTicks(_raw(command.args[1]));
    if (ticks == null || ((ticks + 19) ~/ 20 < 1 ? 1 : (ticks + 19) ~/ 20) > 31536000) return null;
    return converter.ratelimitFlag(scope.container, item.line);
  }

  /// `determine` ends a task or procedure with its value; elsewhere it would change an event, so it is kept and the
  /// routine still ends.
  List<JObject> determine(DenizenItem item, DenizenCommand command, _Scope scope) {
    final JObject node = _plain('return');
    if (!<String>['task', 'procedure'].contains(scope.container.type)) {
      _hold(scope, item);
      converter.outcome(
          scope,
          item,
          'command',
          'determine',
          false,
          scope.cancellable
              ? 'only a top-level determine cancelled after plain guards and rate limits cancels the event in Animus; this one is not reached that way; the routine still ends here'
              : "determine changes the event's outcome, and Animus cannot cancel or change this event; the routine still ends here");
      return <JObject>[node];
    }
    if (command.args.length > 1) {
      _hold(scope, item);
      converter.outcome(scope, item, 'command', 'determine', false, 'determine takes one value');
      return <JObject>[node];
    }
    final _Pending pending = _Pending();
    if (command.args.length == 1) {
      final _Result<JElement> value = typedOperand(_raw(command.args.first), scope, pending, (String kind) {
        if (scope.container.type == 'procedure') converter.returned(scope.container, kind);
      });
      if (value.failed) {
        _hold(scope, item);
        converter.outcome(scope, item, 'command', 'determine', false, value.reason!);
        return <JObject>[node];
      }
      node.add('value', value.value);
    }
    converter.outcome(scope, item, 'command', 'determine', true, '');
    return <JObject>[...pending.steps, node];
  }

  /// [_Expressions.operand], telling [kind] what a single tag gives, or `a` for anything else, so a definition or a
  /// procedure keeps holding NPCs.
  _Result<JElement> typedOperand(String raw, _Scope scope, _Pending pending, void Function(String kind) kind) {
    final List<DenizenSegment> segments = denizenSegments(raw);
    if (segments.length == 1 && segments.first.tag && _literalTag(denizenTag(segments.first.text), false) == null) {
      final _Result<_Expr> value = expressions.value(raw, scope, pending);
      if (value.failed) return _Result<JElement>.fail(value.reason!);
      if (value.value!.text.length > _maximumExpression) return const _Result<JElement>.fail('expression longer than $_maximumExpression characters');
      kind(value.value!.kind);
      return _Result<JElement>.ok(JObject()..addString('expression', value.value!.text));
    }
    kind('a');
    return expressions.operand(raw, scope, pending);
  }

  _Converted waitFor(DenizenCommand command, _Scope scope, _Pending pending) {
    if (command.args.length > 1 || command.args.length == 1 && command.args.first.prefix.isNotEmpty) return const _Converted.kept('wait argument has no Animus equivalent');
    int? ticks = command.args.isEmpty ? 60 : denizenTicks(command.args.first.value);
    final _Result<String> computed = ticks == null ? this.ticks(command.args.first.value, scope, pending) : const _Result<String>.ok('');
    if (computed.failed) return _Converted.kept('wait ${computed.reason}');
    if (_full('[0-9]{1,8}', computed.value!)) ticks = int.parse(computed.value!);
    if (ticks == null) {
      return _Converted.of(<JObject>[
        _plain('wait')..add('ticks', JObject()..addString('expression', 'clamp(${computed.value}, 0, 72000)')),
      ]);
    }
    if (ticks == 0) return _Converted.of(<JObject>[]);
    if (ticks > 72000) return const _Converted.kept('wait longer than an hour');
    return _Converted.of(<JObject>[_plain('wait')..addInt('ticks', ticks)]);
  }

  static const Map<String, int> _units = <String, int>{'t': 1, 's': 20, 'm': 1200, 'h': 72000, 'd': 1728000};

  /// A duration that is not written out, as an expression of ticks: a tag with a unit after it (`<[delay]>s`), a tag
  /// giving a number of seconds, or a data value holding a written duration. Otherwise the reason.
  _Result<String> ticks(String raw, _Scope scope, _Pending pending) {
    String value = javaTrim(raw);
    int factor = 20;
    if (value.length > 1 && _units.containsKey(value[value.length - 1].toLowerCase()) && value[value.length - 2] == '>') {
      factor = _units[value[value.length - 1].toLowerCase()]!;
      value = value.substring(0, value.length - 1);
    }
    if (!value.startsWith('<') || denizenTagEnd(value, 0) != value.length - 1) return const _Result<String>.fail('needs a literal duration');
    final _Result<_Expr> expr = expressions.value(value, scope, pending);
    if (expr.failed) return _Result<String>.fail(expr.reason!);
    final String text = expr.value!.text;
    if (expr.value!.kind == 's' && _full(r"'[^'\\]*'", text)) {
      final int? written = denizenTicks(text.substring(1, text.length - 1));
      if (written == null || javaTrim(raw).length != value.length) return const _Result<String>.fail('needs a literal duration');
      return _Result<String>.ok('$written');
    }
    // A value without a unit after it is a duration as Denizen reads one: seconds, or text such as 5m.
    if (javaTrim(raw).length == value.length && expr.value!.kind != 'n' && expr.value!.kind != 'd') return _Result<String>.ok('round(${_seconds(expr.value!)} * 20)');
    return _Result<String>.ok('round(${_numeric(expr.value!)} * $factor)');
  }
}

final RegExp _definitionArgument = RegExp(r'^def\.[a-z0-9_]+:.*$', caseSensitive: false);
