/// Tasks that are run, and commands of the server.
part of 'denizen_converter.dart';

extension _Calls on _Commands {
  /// `run` and `inject`: a call of the task's routine, with definitions as arguments and a saved determination as its
  /// result.
  _Converted call(DenizenCommand command, _Scope scope, _Pending pending) {
    String? name;
    String? path;
    String? save;
    final List<String> positional = <String>[];
    final LinkedHashMap<String, String> named = LinkedHashMap<String, String>();
    String? npcFor, playerFor;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        if (arg.isWord('instantly') || arg.isWord('local') || arg.isWord('locally')) continue;
        if (!arg.quoted && _definitionArgument.hasMatch(arg.value)) {
          final int colon = arg.value.indexOf(':');
          named[arg.value.substring(4, colon).toLowerCase()] = arg.value.substring(colon + 1);
          continue;
        }
        if (name != null) return _Converted.kept('argument ${arg.value} has no Animus equivalent');
        name = arg.value;
        continue;
      }
      switch (arg.prefix) {
        case 'path':
          path = arg.value;
        case 'npc':
          if (arg.value.toLowerCase() != '<npc>') npcFor = arg.value;
        case 'player':
          if (arg.value.toLowerCase() != '<player>') playerFor = arg.value;
        case 'def':
        case 'definitions':
        case 'context':
          positional.addAll(_pipes(arg.value));
        case 'defmap':
          final String map = arg.value;
          if (!map.toLowerCase().startsWith('<map[') || !map.endsWith(']>') || map.substring(5, map.length - 2).contains('<')) {
            return const _Converted.kept('defmap needs a literal <map[...]>');
          }
          for (final String entry in map.substring(5, map.length - 2).split(';')) {
            final int equals = entry.indexOf('=');
            if (equals <= 0) return const _Converted.kept('defmap entry without a key');
            named[entry.substring(0, equals).toLowerCase()] = entry.substring(equals + 1);
          }
        case 'save':
          save = arg.value.toLowerCase();
        default:
          return _Converted.kept('argument ${arg.prefix}: has no Animus equivalent');
      }
    }
    final JObject subject = JObject();
    if (playerFor != null || npcFor != null) {
      if (command.name == 'inject') return const _Converted.kept('inject runs in place for the same player and NPC');
      final String? problem = this.subject(playerFor, npcFor, subject, scope, pending);
      if (problem != null) return _Converted.kept(problem);
    }
    if (name != null && name.contains('<')) return dynamic(name, path, save, positional, named, subject, scope, pending);
    final DenizenContainer? task;
    if (name == null && path != null && scope.container.type == 'task') {
      task = scope.container;
    } else {
      if (name == null) return const _Converted.kept('running a computed script has no Animus equivalent');
      task = converter.containers[name.toLowerCase()];
    }
    if (task == null) return _Converted.kept('no script named ${name ?? ''}');
    if (command.name == 'inject' && task.type == 'task') {
      final DenizenNode? injected = task.body.get(path?.toLowerCase() ?? 'script');
      if (injected is DenizenSequence && _Commands._stops(injected.items, const <String>{})) {
        // A stop there ends this script too, so the lines run in place, sharing this script's definitions.
        if (save != null || positional.isNotEmpty || named.isNotEmpty) {
          return _Converted.kept('inject runs ${task.name} inside this script, so a stop there ends this script too; an Animus call ends only the task');
        }
        final String routine = converter.routineFor(task, path);
        if (scope.calling.contains(routine)) return const _Converted.kept('recursive inject has no Animus equivalent');
        scope.calling.add(routine);
        final _Scope inside = scope.injected(task);
        final List<JObject> steps = block(injected.items, 0, inside);
        scope.calling.remove(routine);
        return _Converted.of(steps);
      }
    }
    return callTask(task, path, save, positional, named, subject, scope, pending);
  }

  /// The player and NPC a run for someone else is for, as the call node's `player` and `npc`: a player or NPC held in a
  /// definition or read by a tag. Null when both convert, otherwise the reason.
  String? subject(String? player, String? npc, JObject subject, _Scope scope, _Pending pending) {
    if (player != null) {
      final _Result<_Expr> who = expressions.value(player, scope, pending);
      if (who.failed) return who.reason;
      if (who.value!.kind == 'e' || who.value!.kind == 'N') return 'player: names an NPC';
      subject.add('player', JObject()..addString('expression', "get(players(${who.value!.text}), 0, '')"));
    }
    if (npc != null) {
      final _Result<_Expr> which = expressions.value(npc, scope, pending);
      if (which.failed) return which.reason;
      if (which.value!.kind == 'N' || which.value!.kind == 'l') return 'npc: names a list; run the task for each NPC in a foreach';
      subject.add('npc', JObject()..addString('expression', which.value!.kind == 'e' ? which.value!.text : "replace(text(${which.value!.text}), 'n@', '')"));
    }
    return null;
  }

  /// `run <npc.flag[name]>`: the script the flag names, chosen when the line runs from the task scripts that a `flag`
  /// command or an NPC's saved flags give that flag. A value naming none of them runs nothing.
  _Converted dynamic(String raw, String? path, String? save, List<String> positional, Map<String, String> named, JObject subject, _Scope scope, _Pending pending) {
    if (!raw.startsWith('<') || !raw.endsWith('>') || denizenTagEnd(raw, 0) != raw.length - 1) {
      return const _Converted.kept('running a computed script has no Animus equivalent');
    }
    final DenizenTag tag = denizenTag(raw.substring(1, raw.length - 1));
    final String base = tag.base.toLowerCase();
    final String flagScope = base == 'npc'
        ? 'npc'
        : base == 'player'
            ? 'player'
            : base == 'server'
                ? 'global'
                : '';
    if (flagScope.isEmpty ||
        tag.parts.length != 2 ||
        tag.parts.first.parameter != null ||
        tag.parts[1].name.toLowerCase() != 'flag' ||
        tag.parts[1].parameter == null ||
        tag.parts[1].parameter!.contains('<')) {
      return const _Converted.kept('running a computed script has no Animus equivalent');
    }
    if (flagScope == 'npc' && scope.server) return const _Converted.kept(_noNpc);
    if (save != null || path != null) return const _Converted.kept('save: and path: of a script chosen by a flag have no Animus equivalent');
    final String? flag = _flagName(tag.parts[1].parameter!);
    if (flag == null) return _Converted.kept('flag name ${tag.parts[1].parameter!} cannot be an Animus flag name');
    final List<DenizenContainer> tasks = <DenizenContainer>[];
    for (final String value in converter.flagValues(flagScope, flag)) {
      final DenizenContainer? task = converter.containers[value];
      if (task != null && task.type == 'task') tasks.add(task);
    }
    if (tasks.isEmpty) return _Converted.kept('no script gives the flag $flag the name of a task script');
    final String read = "lower(text(flag(${_quote(flagScope)}, ${_quote(flag)}, '')))";
    final List<JObject> calls = <JObject>[];
    for (final DenizenContainer task in tasks) {
      final _Converted call = callTask(task, null, null, positional, named, subject, scope, pending);
      if (call.reason.isNotEmpty) return call;
      calls.add(_sequence(call.steps));
    }
    JObject? chain;
    for (int index = tasks.length - 1; index >= 0; index--) {
      final _Cond chosen = _Atom('same($read, ${_quote(tasks[index].name.toLowerCase())})');
      chain = _build(chosen, calls[index], chain);
    }
    return _Converted.of(<JObject>[chain!]);
  }

  _Converted callTask(DenizenContainer task, String? path, String? save, List<String> positional, Map<String, String> named, JObject subject, _Scope scope, _Pending pending) {
    if (task.type != 'task') return const _Converted.kept('only task scripts can become routines');
    final String key = path?.toLowerCase() ?? 'script';
    final DenizenNode? body = task.body.get(key);
    if (body is! DenizenSequence) return _Converted.kept('task ${task.name} has no $key list');
    final List<String> names = _definitionNames(task);
    if (positional.length > names.length) return _Converted.kept('task ${task.name} takes ${names.length} definitions');
    final JObject arguments = JObject();
    for (int index = 0; index < positional.length; index++) {
      final _Converted? problem = argument(arguments, names[index], positional[index], scope, pending);
      if (problem != null) return problem;
    }
    for (final MapEntry<String, String> entry in named.entries) {
      final _Converted? problem = argument(arguments, entry.key, entry.value, scope, pending);
      if (problem != null) return problem;
    }
    // A server behavior running a task for an NPC converts it again as an NPC's routine, since it then has an NPC.
    final bool asNpc = scope.server && subject.has('npc');
    String routine = converter.routineFor(task, path);
    if (asNpc) routine = '${routine.length > 60 ? routine.substring(0, 60) : routine}-npc';
    if (scope.calling.contains(routine)) return const _Converted.kept('recursive task calls have no Animus equivalent');
    final JObject call = _plain('call')..addString('routine', routine);
    if (arguments.isNotEmpty) call.add('arguments', arguments);
    for (final MapEntry<String, JElement> entry in subject.entries) {
      call.add(entry.key, entry.value.deepCopy());
    }
    if (save != null) {
      final String result = _variable('r_', save);
      converter.declare(scope, result, 'any');
      call.addString('result', result);
    }
    if (!scope.doc.routines.containsKey(routine)) {
      if (scope.doc.routines.length >= behaviorMaximumRoutines) return const _Converted.kept('more than 32 routines in one behavior');
      scope.doc.routines[routine] = JObject();
      scope.calling.add(routine);
      final List<JObject> steps = block(body.items, 0, asNpc ? scope.inContainer(task).withNpc() : scope.inContainer(task));
      scope.calling.remove(routine);
      scope.doc.routines[routine] = _sequence(steps);
    }
    if (save != null) scope.saves[save] = call.get('result')!.asPrimitive.asString;
    return _Converted.of(<JObject>[call]);
  }

  _Converted? argument(JObject arguments, String name, String raw, _Scope scope, _Pending pending) {
    final _Result<JElement> operand = expressions.operand(raw, scope, pending);
    if (operand.failed) return _Converted.kept(operand.reason!);
    final String variable = _definitionVariable(name);
    converter.declare(scope, variable, 'any');
    arguments.add(variable, operand.value);
    return null;
  }

  _Converted execute(DenizenCommand command, _Scope scope, _Pending pending) {
    String? as;
    bool operator = false;
    final List<String> words = <String>[];
    for (final DenizenArg arg in command.args) {
      if (arg.isWord('as_server')) {
        as = 'console';
        continue;
      }
      if (arg.isWord('as_player')) {
        as = 'player';
        continue;
      }
      // as_op makes the player an operator for the one line, as asOperator does.
      if (arg.isWord('as_op')) {
        as = 'player';
        operator = true;
        continue;
      }
      if (arg.isWord('as_npc')) return const _Converted.kept('commands run as the NPC have no Animus equivalent');
      if (arg.isWord('silent')) continue;
      words.add(_raw(arg));
    }
    if (as == null) return const _Converted.kept('execute needs as_server, as_op or as_player');
    String line = javaTrim(words.join(' '));
    if (line.startsWith('/')) line = line.substring(1);
    final List<String> split = line.split(RegExp(r'\s+'));
    if (split.first.toLowerCase() == 'sentinel') return _sentinel(split.sublist(1), scope, pending);
    final _Result<_Text> text = this.text(line, scope, pending, true, 1024);
    if (text.failed) return _Converted.kept(text.reason!);
    if (!text.value!.isDynamic && javaIsBlank(text.value!.literal!)) return const _Converted.kept('command is empty');
    final _Action action = _Action()..text('command', text.value!);
    if (as == 'player') action.put('as', const JString('player'));
    if (operator) action.put('asOperator', const JBool(true));
    return _Converted.of(<JObject>[action.node('animus:command')]);
  }

  /// A `/sentinel` command. Sentinel is replaced by animus:combat, so the forms that act on the NPC become
  /// combat-control on the behavior's own NPC; target types and Sentinel settings are kept with the reason.
  _Converted _sentinel(List<String> words, _Scope scope, _Pending pending) {
    if (scope.server) return const _Converted.kept('sentinel acts on an NPC, and $_noNpc');
    final List<String> rest = <String>[];
    for (int i = 0; i < words.length; i++) {
      final String word = words[i];
      String? id;
      if (word.toLowerCase() == '--id' && i + 1 < words.length) {
        id = words[++i];
      } else if (word.toLowerCase().startsWith('--id=')) {
        id = word.substring(5);
      }
      if (id == null) {
        rest.add(word);
        continue;
      }
      if (id.toLowerCase() != '<npc.id>' && id.toLowerCase() != '<npc>') {
        return const _Converted.kept("sentinel names another NPC with --id; animus:combat acts on the behavior's own NPC");
      }
    }
    final String operation = rest.isEmpty ? '' : rest.first.toLowerCase();
    final List<String> arguments = rest.isEmpty ? const <String>[] : rest.sublist(1);
    final bool player = arguments.length == 1 && _triggeringPlayer(arguments.first);
    final String? held = arguments.length == 1 ? _heldPlayer(arguments.first) : null;
    final _Action action = _Action();
    switch (operation) {
      case 'addtarget':
      case 'removetarget':
        if (!player && held == null) {
          return _Converted.kept("sentinel ${rest.join(' ')}: target types are animus:combat settings; set them in the NPC's animus:combat targets");
        }
        // Taking the player off the target list stops the attack on them; combat-control releases the current target.
        action.put('operation', JString(operation == 'addtarget' ? 'target' : 'release'));
        if (operation == 'addtarget' && player) {
          action.put('target', const JString('player'));
        } else if (operation == 'addtarget') {
          final _Result<_Expr> who = expressions.value(held!, scope, pending);
          if (who.failed) return _Converted.kept(who.reason!);
          action.expression('target', "get(players(${who.value!.text}), 0, '')");
        }
      case 'forgive':
      case 'forgiveall':
        if (arguments.isNotEmpty) return _Converted.kept('sentinel $operation with arguments has no combat action');
        action.put('operation', const JString('release'));
      case 'guard':
        if (arguments.isNotEmpty && !player) return const _Converted.kept('sentinel guard guards only the triggering player in Animus');
        action.put('operation', const JString('guard'));
        if (player) action.put('target', const JString('player'));
      case '':
        return const _Converted.kept('sentinel without a subcommand');
      default:
        return _Converted.kept("sentinel $operation has no combat action; set it in the NPC's animus:combat settings");
    }
    return _Converted.of(<JObject>[action.node('animus:combat-control')]);
  }

  /// `trait state:true|false sentinel`: Sentinel on or off becomes the NPC's combat on or off.
  _Converted _trait(DenizenCommand command) {
    String state = 'toggle';
    String? name;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix == 'state') {
        state = arg.value.toLowerCase();
      } else if (arg.prefix == 'to' && _npcTarget(arg.value)) {
        continue;
      } else if (arg.prefix.isEmpty && name == null) {
        name = arg.value.toLowerCase();
      } else {
        return _Converted.kept('trait argument ${_raw(arg)} has no Animus equivalent');
      }
    }
    if (name != 'sentinel') return _Converted.kept('no Animus equivalent for the ${name ?? 'unnamed'} trait');
    if (state != 'true' && state != 'false') return const _Converted.kept('trait toggles Sentinel without saying on or off; use state:true or state:false');
    final _Action action = _Action()..put('operation', JString(state == 'true' ? 'enable' : 'disable'));
    return _Converted.of(<JObject>[action.node('animus:combat-control')]);
  }
}
