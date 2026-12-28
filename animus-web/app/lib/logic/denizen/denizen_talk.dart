/// What players read: narrate, announce, chat, action bars and titles.
part of 'denizen_converter.dart';

extension _Talk on _Commands {
  /// Commands that show something to players, and the actions they become, which take a `player` argument.
  static const Set<String> _fanned = <String>{'narrate', 'actionbar', 'title', 'playsound', 'playeffect'};
  static const Set<String> _playerActions = <String>{'animus:message', 'animus:actionbar', 'animus:title', 'animus:play-sound', 'animus:spawn-particle'};

  /// The definition a fan-out's player goes by inside its filters; `filter_value` is Denizen's own name in filter_tag.
  static const String _fan = '__targets';

  /// A command for players other than the triggering one (`targets:<server.online_players>`, a filtered list, a list in
  /// a flag or definition, or a sound played at `<[someone]>`): the same command for one player, run once for each
  /// listed player in a `foreach` over `players(...)`, which keeps at most 100 of them. Trailing `filter[...]`,
  /// `filter_tag[...]` and `exclude[...]` become a condition on each player.
  _Converted? fanout(DenizenCommand command, _Scope scope, _Pending pending) {
    if (!_fanned.contains(command.name)) return null;
    final List<DenizenArg> args = command.args;
    int at = -1;
    String replacement = '<player>';
    bool anchored = false;
    for (int index = 0; index < args.length && at < 0; index++) {
      final DenizenArg arg = args[index];
      final bool targets = arg.prefix == 'targets' && !_playerTarget(arg.value) && !(command.name == 'narrate' && _everyone(arg.value));
      final bool place = command.name == 'playsound' &&
          arg.prefix.isEmpty &&
          arg.value.startsWith('<') &&
          _at(arg.value) == null &&
          !arg.value.toLowerCase().contains('location') &&
          _location(arg.value) == null;
      final List<String>? held = command.name == 'playeffect' && arg.prefix == 'at' || command.name == 'playsound' && arg.prefix.isEmpty ? _heldPlace(arg.value) : null;
      if (targets || place) {
        at = index;
      } else if (held != null) {
        at = index;
        replacement = command.name == 'playsound' ? '<player>' : '<player${held[1]}>';
        // A particle, or a sound at a location, placed at a held player is still for the players the command
        // names, or everyone near when it names none, as in Denizen; only targets naming the same players make it theirs.
        final String holder = held[0];
        anchored = (command.name == 'playeffect' || held[1].isNotEmpty) &&
            !args.any((DenizenArg other) => other.prefix == 'targets' && other.value.toLowerCase() == holder.toLowerCase());
      }
    }
    if (at < 0) return null;
    final String value = _heldPlace(args[at].value)?[0] ?? args[at].value;
    final List<DenizenPart> filters = <DenizenPart>[];
    final List<DenizenSegment> segments = denizenSegments(value);
    _Result<_Expr>? list;
    if (segments.length == 1 && segments.first.tag) {
      final DenizenTag tag = denizenTag(segments.first.text);
      final List<DenizenPart> parts = List<DenizenPart>.of(tag.parts);
      while (tag.fallback == null &&
          parts.length > 1 &&
          parts.last.parameter != null &&
          <String>['filter', 'filter_tag', 'exclude'].contains(parts.last.name.toLowerCase())) {
        filters.insert(0, parts.removeLast());
      }
      final List<String> written = <String>[
        for (final DenizenPart part in parts) part.name + (part.parameter == null ? '' : '[${part.parameter}]'),
      ];
      list = expressions.value('<${written.join('.')}${tag.fallback == null ? '' : '||${tag.fallback}'}>', scope, pending);
    } else {
      final List<String> items = <String>[];
      for (final String piece in _pipes(value)) {
        if (piece.isEmpty) continue;
        final _Result<_Expr> item = expressions.value(piece, scope, pending);
        if (item.failed) {
          list = item;
          break;
        }
        items.add(item.value!.text);
      }
      list ??= _Result<_Expr>.ok(_Expr('[${items.join(', ')}]', 'l'));
    }
    if (list.failed) return _Converted.kept('targets ${list.reason}');
    if (list.value!.kind == 'e' || list.value!.kind == 'N') {
      if (_heldPlace(args[at].value) == null) return _Converted.kept('${command.name} for NPCs has no viewer; only players see particles and hear sounds');
      return atNpcs(command, at, list.value!, scope, pending);
    }
    final String variable = converter.temporary(scope);
    final SplayTreeMap<String, String> definitions = SplayTreeMap<String, String>.of(scope.definitions);
    definitions[_fan] = '@$variable';
    definitions['filter_value'] = '@$variable';
    final _Scope inner = scope.loop(definitions, scope.loops);
    final _Pending body = _Pending();
    final List<String> conditions = <String>[];
    for (final DenizenPart filter in filters) {
      final String name = filter.name.toLowerCase();
      final String parameter = filter.parameter!;
      final _Result<_Expr> test = expressions.value(name == 'filter' ? '<[$_fan].$parameter>' : parameter, inner, body);
      if (test.failed) return _Converted.kept('targets $name: ${test.reason}');
      conditions.add(name == 'exclude' ? '!contains(players(${test.value!.text}), $variable)' : _truth(test.value!));
    }
    final List<DenizenArg> replaced = List<DenizenArg>.of(args);
    replaced[at] = DenizenArg(args[at].prefix, replacement, false);
    // Shown to the same players it is shown at: the player of each pass.
    for (int index = 0; index < args.length; index++) {
      if (index != at && args[index].prefix == 'targets' && args[index].value.toLowerCase() == value.toLowerCase()) replaced[index] = const DenizenArg('targets', '<player>', false);
    }
    final _Converted single = simple(DenizenCommand(command.name, replaced), inner, body);
    if (single.reason.isNotEmpty) return single;
    final List<JObject> actions = <JObject>[];
    for (final JObject step in single.steps) {
      if (!_gatherPlayerActions(step, actions, anchored ? 1 : 0, false)) return _Converted.kept('${command.name} for other players has no Animus equivalent');
    }
    final bool named = replaced.any((DenizenArg arg) => arg.prefix == 'targets');
    for (final JObject step in actions) {
      final String argument = anchored ? 'atPlayer' : 'player';
      step.object('arguments')!.add(argument, JNull.instance);
      if (anchored && !named) step.object('arguments')!.addString('audience', 'nearby');
      final JObject filled = step.object('expressions') ?? JObject();
      filled.addString('/$argument', variable);
      step.add('expressions', filled);
    }
    final List<JObject> steps = <JObject>[...body.steps, ...single.steps];
    JObject each = _sequence(steps);
    if (conditions.isNotEmpty) each = _build(_Atom(conditions.join(' && ')), each, null);
    final JObject loop = _plain('foreach')
      ..add('list', JObject()..addString('expression', 'players(${list.value!.text})'))
      ..addString('as', variable)
      ..addInt('maximum', 100)
      ..add('body', each);
    return _Converted.of(<JObject>[loop]);
  }

  /// A particle or sound placed at an NPC held in a definition, or at each NPC of a list: the action at the NPC with the
  /// `npc` argument, for the triggering player with `targets:<player>` or for everyone near.
  _Converted atNpcs(DenizenCommand command, int at, _Expr npcs, _Scope scope, _Pending pending) {
    final List<DenizenArg> args = command.args;
    for (final DenizenArg arg in args) {
      if (arg.prefix == 'targets' && !_playerTarget(arg.value)) return _Converted.kept('${command.name} for NPCs has no viewer; only players see particles and hear sounds');
    }
    final List<String> held = _heldPlace(args[at].value)!;
    final List<DenizenArg> replaced = List<DenizenArg>.of(args);
    replaced[at] = DenizenArg(args[at].prefix, command.name == 'playsound' ? '<npc>' : '<npc${held[1]}>', false);
    final DenizenCommand placed = DenizenCommand(command.name, replaced);
    final _Converted single = command.name == 'playeffect' ? _particle(placed, scope, true) : sound(placed, scope, pending, true);
    if (single.reason.isNotEmpty) return single;
    final JObject node = single.steps.first;
    final String each = npcs.kind == 'e' ? npcs.text : converter.temporary(scope);
    node.object('arguments')!.add('npc', JNull.instance);
    final JObject filled = node.object('expressions') ?? JObject();
    filled.addString('/npc', each);
    node.add('expressions', filled);
    if (npcs.kind == 'e') return _Converted.of(<JObject>[node]);
    return _Converted.of(<JObject>[
      _plain('foreach')
        ..add('list', JObject()..addString('expression', npcs.text))
        ..addString('as', each)
        ..addInt('maximum', 1024)
        ..add('body', node),
    ]);
  }

  /// Gathers the player actions of a converted command into [actions], through at most [loops] fan-outs over the players
  /// it is for and the filters inside them; false when anything else is there.
  static bool _gatherPlayerActions(JObject node, List<JObject> actions, int loops, bool looped) {
    switch (node.get('type')!.asPrimitive.asString) {
      case 'action':
        if (!_playerActions.contains(node.get('capability')!.asPrimitive.asString)) return false;
        actions.add(node);
        return true;
      case 'set':
        return true;
      case 'sequence':
        for (final JElement step in (node.get('steps')! as JArray).elements) {
          if (!_gatherPlayerActions(step as JObject, actions, loops, looped)) return false;
        }
        return true;
      case 'condition':
        return looped && !node.has('else') && _gatherPlayerActions(node.object('then')!, actions, loops, true);
      case 'foreach':
        return loops > 0 && _gatherPlayerActions(node.object('body')!, actions, loops - 1, true);
      default:
        return false;
    }
  }

  /// Text of an argument with a length limit on the literal and the template.
  _Result<_Text> text(String raw, _Scope scope, _Pending pending, bool command, int limit) {
    final _Result<_Text> text = expressions.text(raw, scope, pending, command, 0);
    if (text.failed) return text;
    final _Text value = text.value!;
    if (value.isDynamic ? value.template.length > _maximumExpression : value.literal!.length > limit) {
      return _Result<_Text>.fail('text longer than ${value.isDynamic ? _maximumExpression : limit} characters');
    }
    return text;
  }

  _Converted narrate(DenizenCommand command, _Scope scope, _Pending pending) {
    final List<String> words = <String>[];
    String to = 'trigger';
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        if (!arg.isWord('per_player')) words.add(arg.value);
        continue;
      }
      if (arg.prefix == 'targets' && _playerTarget(arg.value)) continue;
      if (arg.prefix == 'targets' && _everyone(arg.value)) {
        to = 'all';
        continue;
      }
      if (arg.prefix == 'targets') return const _Converted.kept('narrate targets other than the player or every online player have no Animus equivalent');
      return _Converted.kept('narrate argument ${arg.prefix}: has no Animus equivalent');
    }
    return message(words, to, scope, pending);
  }

  _Converted message(List<String> words, String to, _Scope scope, _Pending pending) {
    if (words.isEmpty) return const _Converted.kept('nothing to say');
    final _Result<_Text> text = this.text(words.join(' '), scope, pending, false, _maximumText);
    if (text.failed) return _Converted.kept(text.reason!);
    final _Action action = _Action();
    // A blank narrate is an empty chat line; a lone reset code sends one.
    if (!text.value!.isDynamic && javaIsBlank(text.value!.literal!)) {
      action.put('text', const JString('&r'));
    } else {
      action.text('text', text.value!);
    }
    if (to != 'trigger') action.put('to', JString(to));
    return _Converted.of(<JObject>[action.node('animus:message')]);
  }

  _Converted announce(DenizenCommand command, _Scope scope, _Pending pending) {
    final List<String> words = <String>[];
    String to = 'all';
    for (final DenizenArg arg in command.args) {
      if (arg.isWord('to_console')) {
        to = 'console';
        continue;
      }
      if (arg.prefix.isEmpty && !arg.quoted && <String>['to_ops', 'to_flagged', 'to_permission'].contains(arg.value.toLowerCase())) {
        return _Converted.kept('announce ${arg.value} has no Animus audience');
      }
      if (arg.prefix.isNotEmpty) return _Converted.kept('announce argument ${arg.prefix}: has no Animus equivalent');
      words.add(arg.value);
    }
    return message(words, to, scope, pending);
  }

  _Converted chat(DenizenCommand command, _Scope scope, _Pending pending) {
    if (scope.server) return const _Converted.kept('chat makes the NPC speak; $_noNpc');
    final List<String> words = <String>[];
    bool trigger = false;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        words.add(arg.value);
        continue;
      }
      if (arg.prefix == 'targets' && _playerTarget(arg.value)) {
        trigger = true;
        continue;
      }
      if (arg.prefix == 'talkers' && _npcTarget(arg.value)) continue;
      return _Converted.kept('chat argument ${arg.prefix}: has no Animus equivalent');
    }
    if (words.isEmpty) return const _Converted.kept('nothing to say');
    final _Result<_Text> text = this.text(words.join(' '), scope, pending, false, _maximumText);
    if (text.failed) return _Converted.kept(text.reason!);
    final _Action action = _Action()..text('text', text.value!);
    if (!trigger) action.put('audience', const JString('nearby'));
    return _Converted.of(<JObject>[action.node('animus:say')]);
  }

  _Converted actionbar(DenizenCommand command, _Scope scope, _Pending pending) {
    final List<String> words = <String>[];
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        words.add(arg.value);
        continue;
      }
      if (arg.prefix == 'targets' && _playerTarget(arg.value)) continue;
      return _Converted.kept('actionbar argument ${arg.prefix}: has no Animus equivalent');
    }
    if (words.isEmpty) return const _Converted.kept('actionbar without text');
    final _Result<_Text> text = this.text(words.join(' '), scope, pending, false, 256);
    if (text.failed) return _Converted.kept(text.reason!);
    final _Action action = _Action()..text('text', text.value!);
    return _Converted.of(<JObject>[action.node('animus:actionbar')]);
  }

  _Converted title(DenizenCommand command, _Scope scope, _Pending pending) {
    final _Action action = _Action();
    bool any = false;
    final SplayTreeMap<int, int> times = SplayTreeMap<int, int>();
    for (final DenizenArg written in command.args) {
      final DenizenArg arg = _quotedPrefix(written, const <String>['title', 'subtitle', 'fade_in', 'stay', 'fade_out', 'targets']);
      switch (arg.prefix) {
        case 'title':
        case 'subtitle':
          final _Result<_Text> text = this.text(arg.value, scope, pending, false, 256);
          if (text.failed) return _Converted.kept(text.reason!);
          action.text(arg.prefix, text.value!);
          any = true;
        case 'fade_in':
        case 'stay':
        case 'fade_out':
          final int? ticks = denizenTicks(arg.value);
          if (ticks == null || ticks > 72000) return const _Converted.kept('title timing needs a literal duration up to an hour');
          times[arg.prefix == 'fade_in'
              ? 0
              : arg.prefix == 'stay'
                  ? 1
                  : 2] = ticks;
        case 'targets':
          if (!_playerTarget(arg.value)) return const _Converted.kept('titles for other targets have no Animus equivalent');
        default:
          return _Converted.kept('title argument ${arg.prefix.isEmpty ? arg.value : '${arg.prefix}:'} has no Animus equivalent');
      }
    }
    if (!any) return const _Converted.kept('title without text');
    const List<String> names = <String>['fadeIn', 'stay', 'fadeOut'];
    for (final MapEntry<int, int> time in times.entries) {
      action.put(names[time.key], JInt.of(time.value));
    }
    return _Converted.of(<JObject>[_reorder(action, <String>['title', 'subtitle', 'fadeIn', 'stay', 'fadeOut']).node('animus:title')]);
  }
}
