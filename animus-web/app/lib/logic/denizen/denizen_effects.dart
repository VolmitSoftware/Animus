/// Sounds, moves, looks and bars.
part of 'denizen_converter.dart';

extension _Effects on _Commands {
  /// [npcGiven] says the caller names the NPC with the npc argument, which a server behavior may do too.
  _Converted sound(DenizenCommand command, _Scope scope, _Pending pending, bool npcGiven) {
    String? sound;
    String? place;
    bool custom = false;
    final _Action levels = _Action();
    for (final DenizenArg arg in command.args) {
      if (arg.isWord('custom')) {
        custom = true;
        continue;
      }
      switch (arg.prefix) {
        case 'sound':
          sound = arg.value;
        // The sound category picks the player's volume slider; Animus plays every sound in the master category.
        case 'sound_category':
          break;
        case 'volume':
        case 'pitch':
          final String? reason = level(levels, arg.prefix, arg.value, arg.prefix == 'volume' ? 0 : 0.5, arg.prefix == 'volume' ? 4 : 2, scope, pending);
          if (reason != null) return _Converted.kept(reason);
        case '':
          if (place != null) return const _Converted.kept('sound for several targets has no Animus equivalent');
          final String? where = _at(arg.value);
          if (where != null) {
            place = where;
          } else if (sound == null && !arg.value.startsWith('<')) {
            sound = arg.value;
          } else {
            return const _Converted.kept('sound location must be the NPC or the player');
          }
        default:
          return _Converted.kept('playsound argument ${arg.prefix}: has no Animus equivalent');
      }
    }
    if (sound == null) return const _Converted.kept('playsound needs a sound');
    if (place == 'npc' && scope.server && !npcGiven) return const _Converted.kept('a sound at the NPC needs an NPC; $_noNpc');
    _Action action = _Action();
    if (sound.contains('<')) {
      final _Result<_Expr> named = expressions.value(sound, scope, pending);
      if (named.failed) return _Converted.kept(named.reason!);
      final String held = converter.temporary(scope);
      pending.steps.add(_plain('set')
        ..addString('variable', held)
        ..add('value', JObject()..addString('expression', 'lower(${_textual(named.value!)})')));
      action.expression('sound', _soundKey(held, custom));
    } else {
      final String? key = denizenSoundKey(sound, custom);
      if (key == null) return _Converted.kept('sound $sound has no resource key');
      converter.sounds[sound] = key;
      action.put('sound', JString(key));
    }
    action = _merged(action, levels, const <String>['volume', 'pitch']);
    if (place == 'player' || scope.server && !npcGiven) {
      action.put('at', const JString('player'));
    } else if (place == 'npc') {
      action.put('audience', const JString('nearby'));
    }
    return _Converted.of(<JObject>[action.node('animus:play-sound')]);
  }

  /// A sound's volume or pitch: a literal number held to the range, as the game holds pitch to 0.5-2, or a tag read as
  /// a number and held there when it plays. Null when it converts, otherwise the reason.
  String? level(_Action action, String name, String value, double minimum, double maximum, _Scope scope, _Pending pending) {
    if (_full(r'[0-9]{1,4}(?:\.[0-9]{1,6})?', value)) {
      final double number = javaParseDouble(value);
      action.arguments.addDouble(name, number < minimum ? minimum : number > maximum ? maximum : number);
      return null;
    }
    if (!value.contains('<')) return '$name must be a number';
    final _Result<_Expr> expr = expressions.value(value, scope, pending);
    if (expr.failed) return expr.reason;
    action.expression(name, 'clamp(${_numeric(expr.value!)}, ${_literal(_trimmed(minimum)).text}, ${_literal(_trimmed(maximum)).text})');
    return null;
  }

  _Converted teleport(DenizenCommand command, _Scope scope, _Pending pending) {
    final List<DenizenArg> plain = command.plain();
    if (plain.length != command.args.length) return const _Converted.kept('teleport argument has no Animus equivalent');
    if (plain.isEmpty || plain.length > 2) return const _Converted.kept('teleport needs a target and a destination');
    String target = 'player';
    if (plain.length == 2) {
      final String who = plain.first.value;
      if (_npcTarget(who)) {
        target = 'npc';
      } else if (!_playerTarget(who)) {
        return const _Converted.kept('teleporting other entities has no Animus equivalent');
      }
    }
    if (target == 'npc' && scope.server) return const _Converted.kept('teleport of the NPC needs an NPC; $_noNpc');
    final String destination = plain.last.value;
    final String lowered = destination.toLowerCase();
    final JObject arguments = JObject();
    if (target == 'npc') arguments.addString('target', 'npc');
    if (lowered == '<npc>' || lowered == '<npc.location>') {
      if (scope.server) return const _Converted.kept('teleport to the NPC needs an NPC; $_noNpc');
      arguments.addString('to', 'npc');
    } else if (lowered == '<player>' || lowered == '<player.location>') {
      arguments.addString('to', 'player');
    } else {
      final List<double>? at = _location(destination);
      final List<String?>? extras = _locationExtras(destination);
      if (at == null || extras == null) {
        final _Action computed = _Action();
        for (final MapEntry<String, JElement> entry in arguments.entries) {
          computed.put(entry.key, entry.value);
        }
        final String? problem = destination.startsWith('<')
            ? place(destination, computed, scope, pending, false)
            : 'teleport destination must be the player, the NPC, a literal location or a location value';
        if (problem != null) return _Converted.kept(problem);
        return _Converted.of(<JObject>[computed.node('animus:teleport')]);
      }
      arguments
        ..addDouble('x', at[0])
        ..addDouble('y', at[1])
        ..addDouble('z', at[2]);
      if (extras[0] != null) arguments.addString('world', extras[0]!);
      if (extras[1] != null) arguments.addDouble('yaw', javaParseDouble(extras[1]!));
      if (extras[2] != null) arguments.addDouble('pitch', javaParseDouble(extras[2]!));
    }
    if (target == 'npc' && arguments.has('to') && arguments.get('to')!.asPrimitive.asString == 'npc') return const _Converted.kept('teleporting the NPC to itself does nothing');
    if (target == 'player' && arguments.has('to') && arguments.get('to')!.asPrimitive.asString == 'player') {
      return const _Converted.kept('teleporting the player to itself does nothing');
    }
    return _Converted.of(<JObject>[actionNode('animus:teleport', arguments)]);
  }

  /// `look (<entity>) <target> (duration:..)`: the NPC, or another NPC held in a definition, turns to the player, a literal
  /// location or a location value. A duration is not held; the look-close module turns the NPC again as usual.
  _Converted look(DenizenCommand command, _Scope scope, _Pending pending) {
    List<DenizenArg> plain = command.plain();
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isNotEmpty && arg.prefix != 'duration') return _Converted.kept('look argument ${arg.prefix}: has no Animus equivalent');
    }
    final _Action action = _Action();
    if (plain.length == 2) {
      final _Converted? other = subjectNpc(plain.first.value, action, scope, pending);
      if (other != null) return other;
      plain = plain.sublist(1, 2);
    } else if (scope.server) {
      return const _Converted.kept(_noNpc);
    }
    if (plain.length != 1) return const _Converted.kept('look at more than one target has no Animus equivalent');
    final String target = plain.first.value.toLowerCase();
    if (target == '<player>' || target == '<player.location>' || target == '<player.eye_location>') {
      action.put('target', const JString('player'));
    } else {
      final List<double>? at = _location(plain.first.value);
      if (at != null) {
        action.put('x', JDouble(at[0]));
        action.put('y', JDouble(at[1]));
        action.put('z', JDouble(at[2]));
      } else {
        final String? problem = place(plain.first.value, action, scope, pending, false);
        if (problem != null) return _Converted.kept(problem);
      }
    }
    return _Converted.of(<JObject>[_reorder(action, <String>['target', 'x', 'y', 'z', 'location', 'npc']).node('animus:look')]);
  }

  /// The entity a command acts on, written first: the NPC itself, or another NPC held in a definition as the `npc`
  /// argument. A reason when it is anything else, or the NPC itself in a server behavior.
  _Converted? subjectNpc(String raw, _Action action, _Scope scope, _Pending pending) {
    if (_npcTarget(raw)) return scope.server ? const _Converted.kept(_noNpc) : null;
    if (!_full(r'<\[[A-Za-z0-9_]{1,64}]>', raw)) return const _Converted.kept('only NPCs can be turned or animated');
    final _Result<_Expr> held = expressions.value(raw, scope, pending);
    if (held.failed) return _Converted.kept(held.reason!);
    // Only a value known to hold an NPC, such as an item of an NPC list, may be one; a player held there could not be turned.
    if (held.value!.kind != 'e') return const _Converted.kept('only NPCs held in a definition, such as an item of an NPC list, can be turned or animated');
    action.expression('npc', held.value!.text);
    return null;
  }

  /// The `location` argument from a location value, such as a definition holding one, which names its own world. [anything]
  /// also reads a value of unknown kind as location text, written with or without `l@`. Null when it converts.
  String? place(String raw, _Action action, _Scope scope, _Pending pending, bool anything) {
    final _Result<_Expr> place = expressions.value(raw, scope, pending);
    if (place.failed) return place.reason;
    final bool unknown = anything && place.value!.kind == 'a';
    if (place.value!.kind != 'L' && !unknown) return 'the target must be the player, the NPC, a literal location or a location value';
    action.expression('location', unknown ? "replace(text(${place.value!.text}), 'l@', '')" : place.value!.text);
    return null;
  }

  /// `animate <npc> animation:arm_swing`: the vanilla animation every viewer of the NPC sees.
  _Converted animate(DenizenCommand command, _Scope scope, _Pending pending) {
    String? animation;
    bool npc = false;
    final _Action subject = _Action();
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        if (npc) return const _Converted.kept('animating several entities has no Animus equivalent');
        final _Converted? other = subjectNpc(arg.value, subject, scope, pending);
        if (other != null) return other;
        npc = true;
        continue;
      }
      if (arg.prefix == 'animation') {
        animation = arg.value.toLowerCase();
      } else if (arg.prefix == 'for') {
        return const _Converted.kept('animate for: has no Animus equivalent; every viewer sees the animation');
      } else {
        return _Converted.kept('animate argument ${arg.prefix}: has no Animus equivalent');
      }
    }
    if (!npc) return const _Converted.kept('animate needs the NPC');
    if (animation == null || animation.contains('<')) return const _Converted.kept('animate needs a literal animation');
    final String? mapped = _animations[animation];
    if (mapped == null) return _Converted.kept('animation $animation has no Animus equivalent');
    final _Action action = _Action();
    action.put('animation', JString(mapped));
    final JElement? npcExpression = subject.expressions.get('/npc');
    if (npcExpression != null) action.expression('npc', npcExpression.asPrimitive.asString);
    return _Converted.of(<JObject>[action.node('animus:animate')]);
  }

  /// `lookclose (<npc>) state:true|false (range:n) (realistic)`: the NPC's look-close until a restart or a definition
  /// change, with line of sight for realistic. Without a state it toggles, which has no Animus equivalent.
  _Converted lookclose(DenizenCommand command, _Scope scope, _Pending pending) {
    final _Action action = _Action();
    bool? state;
    for (final DenizenArg arg in command.args) {
      switch (arg.prefix) {
        case 'state':
          if (arg.value.toLowerCase() != 'true' && arg.value.toLowerCase() != 'false') return const _Converted.kept('lookclose state must be true or false');
          state = arg.value.toLowerCase() == 'true';
        case 'range':
          final double? range = _number(arg.value, 1, 64);
          if (range == null) return const _Converted.kept('lookclose range must be a written number from 1 to 64');
          action.put('range', JDouble(range));
        case '':
          if (arg.isWord('realistic')) {
            action.put('lineOfSight', const JBool(true));
          } else {
            final _Converted? other = subjectNpc(arg.value, action, scope, pending);
            if (other != null) return other;
          }
        default:
          return _Converted.kept('lookclose argument ${arg.prefix}: has no Animus equivalent');
      }
    }
    if (scope.server && !action.expressions.has('/npc')) return const _Converted.kept(_noNpc);
    if (state == null) return const _Converted.kept('lookclose without state: toggles, which has no Animus equivalent; write state:true or state:false');
    final _Action ordered = _Action();
    ordered.put('enabled', JBool(state));
    for (final MapEntry<String, JElement> entry in action.arguments.entries) {
      ordered.arguments.add(entry.key, entry.value);
    }
    for (final MapEntry<String, JElement> entry in action.expressions.entries) {
      ordered.expressions.add(entry.key, entry.value);
    }
    return _Converted.of(<JObject>[ordered.node('animus:look-close')]);
  }

  /// `explode (power:n) (<location>) (fire) (breakblocks)`: an explosion at the location, or at the NPC. Fire and broken
  /// blocks need `explosionsDamageBlocks`, which is off by default.
  _Converted explode(DenizenCommand command, _Scope scope, _Pending pending) {
    if (scope.server) return const _Converted.kept("explode happens at the NPC's place; $_noNpc");
    final _Action action = _Action();
    for (final DenizenArg arg in command.args) {
      if (arg.isWord('fire')) {
        action.put('fire', const JBool(true));
        continue;
      }
      if (arg.isWord('breakblocks')) {
        action.put('breakBlocks', const JBool(true));
        continue;
      }
      switch (arg.prefix) {
        case 'power':
          final double? power = _number(arg.value, 0, 16);
          if (power != null) {
            action.put('power', JDouble(power));
          } else {
            if (!arg.value.contains('<')) return const _Converted.kept('explode power must be from 0 to 16');
            final _Result<_Expr> computed = expressions.value(arg.value, scope, pending);
            if (computed.failed) return _Converted.kept(computed.reason!);
            action.expression('power', 'clamp(${_numeric(computed.value!)}, 0, 16)');
          }
        case '':
          if (_npcTarget(arg.value)) continue;
          final List<double>? at = _location(arg.value);
          if (at != null) {
            action.put('x', JDouble(at[0]));
            action.put('y', JDouble(at[1]));
            action.put('z', JDouble(at[2]));
            continue;
          }
          // A definition given to explode holds a place, which Denizen writes as location text.
          final String? problem = arg.value.startsWith('<') ? place(arg.value, action, scope, pending, true) : 'explode argument ${arg.value} has no Animus equivalent';
          if (problem != null) return _Converted.kept(problem);
        default:
          return _Converted.kept('explode argument ${arg.prefix}: has no Animus equivalent');
      }
    }
    return _Converted.of(<JObject>[_reorder(action, <String>['x', 'y', 'z', 'location', 'world', 'power', 'fire', 'breakBlocks']).node('animus:explode')]);
  }

  /// Mechanisms with an Animus action: the NPC's name and held or worn items, and showing a book script to the player.
  _Converted adjust(DenizenCommand command, _Scope scope, _Pending pending) {
    if (command.args.length == 2 && command.args.first.prefix == 'def') return adjustItem(command.args.first.value, command.args[1], scope, pending);
    if (command.args.length != 2 || command.args.first.prefix.isNotEmpty) return const _Converted.kept('adjust takes one object and one mechanism');
    final String object = command.args.first.value;
    final DenizenArg mechanism = command.args[1];
    final String name = mechanism.prefix.isEmpty ? mechanism.value.toLowerCase() : mechanism.prefix;
    if (_npcTarget(object)) {
      if (scope.server) return const _Converted.kept('adjust of the NPC needs an NPC; $_noNpc');
      switch (name) {
        case 'name':
          final _Result<_Text> text = this.text(mechanism.value, scope, pending, false, 16);
          if (text.failed) return _Converted.kept(text.reason!);
          final _Action action = _Action()..text('name', text.value!);
          return _Converted.of(<JObject>[action.node('animus:set-appearance')]);
        case 'item_in_hand':
        case 'item_in_offhand':
          final JObject? equipment = this.equipment(name == 'item_in_hand' ? 'main_hand' : 'off_hand', mechanism.value);
          return equipment != null ? _Converted.of(<JObject>[equipment]) : const _Converted.kept('only plain materials can be equipped');
        default:
          return _Converted.kept('NPC mechanism $name has no Animus equivalent');
      }
    }
    if (_playerTarget(object) && name == 'show_book') {
      final DenizenContainer? book = converter.containers[mechanism.value.toLowerCase()];
      if (book == null || book.type != 'book') return const _Converted.kept('show_book needs a book script');
      final JObject? given = converter.book(book, scope, pending);
      return given != null ? _Converted.of(<JObject>[given]) : _Converted.kept('book script ${book.name} did not convert');
    }
    return _Converted.kept('mechanism $name of $object has no Animus equivalent');
  }

  static final RegExp _barId = RegExp(r'^([A-Za-z0-9_.-]{1,64})(?:<(player|\[[A-Za-z0-9_]{1,64}])\.uuid>)?$');

  /// `bossbar create|update|auto|remove id ...`: a boss bar for each player, by the written part of its id. An id that ends
  /// with a player's uuid, as scripts write bars meant for one player, is that player's bar.
  _Converted bossbar(DenizenCommand command, _Scope scope, _Pending pending) {
    const List<String> named = <String>['title', 'progress', 'color', 'style', 'players'];
    final List<DenizenArg> plain = <DenizenArg>[
      for (final DenizenArg arg in command.args)
        if (_quotedPrefix(arg, named).prefix.isEmpty) arg,
    ];
    if (plain.length != 2 || !const <String>['create', 'update', 'auto', 'remove'].contains(plain.first.value.toLowerCase())) {
      return const _Converted.kept('bossbar needs create, update, auto or remove and one id');
    }
    final bool remove = plain.first.value.toLowerCase() == 'remove';
    final RegExpMatch? id = _barId.firstMatch(plain[1].value);
    if (id == null) return const _Converted.kept("a bossbar id must be written out, with at most a player's uuid after it");
    String? players = id.group(2) == null || id.group(2) == 'player' ? null : '<${id.group(2)}>';
    final _Action action = _Action();
    action.put('id', JString(id.group(1)!.toLowerCase()));
    if (remove) action.put('operation', const JString('remove'));
    for (final DenizenArg written in command.args) {
      if (plain.contains(written)) continue;
      final DenizenArg arg = _quotedPrefix(written, named);
      switch (arg.prefix) {
        case 'players':
          if (players != null && players.toLowerCase() != arg.value.toLowerCase()) return const _Converted.kept('a bossbar for players its id does not name has no Animus equivalent');
          if (!_playerTarget(arg.value)) players = arg.value;
        case 'title':
          if (remove) return const _Converted.kept('a removed bossbar takes no title');
          final _Result<_Text> text = this.text(arg.value, scope, pending, false, 256);
          if (text.failed) return _Converted.kept(text.reason!);
          action.text('title', text.value!);
        case 'progress':
          if (remove) return const _Converted.kept('a removed bossbar takes no progress');
          if (_full(r'(?:0|1)(?:\.[0-9]{1,6})?', arg.value) && double.parse(arg.value) <= 1) {
            action.put('progress', JDouble(double.parse(arg.value)));
          } else {
            final _Result<_Expr> progress = expressions.value(arg.value, scope, pending);
            if (progress.failed) return _Converted.kept(progress.reason!);
            action.expression('progress', 'clamp(${_numeric(progress.value!)}, 0, 1)');
          }
        case 'color':
        case 'style':
          final String value = arg.value.toLowerCase();
          final List<String> known = arg.prefix == 'color'
              ? const <String>['pink', 'blue', 'red', 'green', 'yellow', 'purple', 'white']
              : const <String>['solid', 'segmented_6', 'segmented_10', 'segmented_12', 'segmented_20'];
          if (remove || !known.contains(value)) return _Converted.kept('bossbar ${arg.prefix} $value has no Animus equivalent');
          action.put(arg.prefix, JString(value));
        default:
          return _Converted.kept('bossbar argument ${arg.prefix.isEmpty ? arg.value : '${arg.prefix}:'} has no Animus equivalent');
      }
    }
    return forPlayers(action.node('animus:bossbar'), players, scope, pending);
  }

  /// `sidebar set|add|set_line|remove (title:..) (values:a|b) (scores:n) (players:..)`: the players' sidebar, its lines top
  /// first, up to 15. add puts lines below the last ones, and set_line writes the line its one score names.
  _Converted sidebar(DenizenCommand command, _Scope scope, _Pending pending) {
    const List<String> named = <String>['title', 'values', 'players', 'scores'];
    final List<DenizenArg> plain = <DenizenArg>[
      for (final DenizenArg arg in command.args)
        if (_quotedPrefix(arg, named).prefix.isEmpty) arg,
    ];
    final String operation = plain.isEmpty ? 'set' : plain.first.value.toLowerCase();
    if (plain.length > 1 || !const <String>['set', 'add', 'set_line', 'remove'].contains(operation)) {
      return const _Converted.kept('only sidebar set, add, set_line and remove have an Animus equivalent');
    }
    final _Action action = _Action();
    String? players;
    bool titled = false, lined = false;
    if (operation != 'set') action.put('operation', JString(operation));
    for (final DenizenArg written in command.args) {
      final DenizenArg arg = _quotedPrefix(written, named);
      if (arg.prefix != 'scores') continue;
      if (operation != 'set_line' || !_full('[0-9]{1,2}', arg.value) || int.parse(arg.value) < 1 || int.parse(arg.value) > 15) {
        return const _Converted.kept('sidebar scores: takes one written line from 1 to 15, with set_line only');
      }
      action.put('line', JInt.of(int.parse(arg.value)));
      lined = true;
    }
    if (operation == 'set_line' && !lined) return const _Converted.kept('sidebar set_line needs scores: naming its line');
    for (final DenizenArg written in command.args) {
      if (plain.contains(written)) continue;
      final DenizenArg arg = _quotedPrefix(written, named);
      switch (arg.prefix) {
        case 'scores':
          break;
        case 'players':
          if (!_playerTarget(arg.value)) players = arg.value;
        case 'title':
          if (operation == 'remove') return const _Converted.kept('a removed sidebar takes no title');
          final _Result<_Text> text = this.text(arg.value, scope, pending, false, 128);
          if (text.failed) return _Converted.kept(text.reason!);
          action.text('title', text.value!);
          titled = true;
        case 'values':
          if (operation == 'remove') return const _Converted.kept('a removed sidebar takes no values');
          final _Result<_Expr> lines = denizenSegments(arg.value).length == 1 && arg.value.startsWith('<') ? expressions.value(arg.value, scope, pending) : literalList(arg.value, scope, pending);
          if (lines.failed) return _Converted.kept(lines.reason!);
          final String held = lines.value!.text;
          final String text = lines.value!.kind == 'l' ? "join($held, '|')" : "(same(type_of($held), 'list') ? join($held, '|') : text($held))";
          action.expression('lines', "slice(split($text, '|'), 0, ${operation == 'set_line' ? 1 : 15})");
        default:
          return _Converted.kept('sidebar argument ${arg.prefix.isEmpty ? arg.value : '${arg.prefix}:'} has no Animus equivalent');
      }
    }
    if (operation == 'set' && !titled) return const _Converted.kept('a sidebar needs a title in Animus');
    return forPlayers(action.node('animus:sidebar'), players, scope, pending);
  }

  /// One action for the triggering player, or for each player a list names, up to 100, as the player argument.
  _Converted forPlayers(JObject node, String? players, _Scope scope, _Pending pending) {
    if (players == null) return _Converted.of(<JObject>[node]);
    final _Result<_Expr> list = expressions.value(players, scope, pending);
    if (list.failed) return _Converted.kept('players ${list.reason}');
    if (list.value!.kind == 'e' || list.value!.kind == 'N') return const _Converted.kept('only players can be shown bars and sidebars');
    final String each = converter.temporary(scope);
    node.object('arguments')!.add('player', JNull.instance);
    final JObject filled = node.object('expressions') ?? JObject();
    filled.addString('/player', each);
    node.add('expressions', filled);
    return _Converted.of(<JObject>[
      _plain('foreach')
        ..add('list', JObject()..addString('expression', 'players(${list.value!.text})'))
        ..addString('as', each)
        ..addInt('maximum', 100)
        ..add('body', node),
    ]);
  }
}
