/// Commands that hold commands of their own: choices, loops and waits.
part of 'denizen_converter.dart';

extension _Branches on _Commands {
  // ---- Chains ----

  /// An if/else-if/else chain or a choose block as nested condition nodes.
  List<JObject>? chain(List<DenizenItem> items, int start, int end, _Scope scope) {
    final DenizenItem head = items[start];
    final DenizenCommand command = denizenCommand(head.text);
    final List<_Cond> conditions = <_Cond>[];
    final List<DenizenItem> bodies = <DenizenItem>[];
    DenizenItem? otherwise;
    final _Pending pending = _Pending();
    String? reason;
    if (command.name == 'choose') {
      final _Result<String> subject =
          command.args.length == 1 ? choice(_raw(command.args.first), scope, pending) : const _Result<String>.fail('choose takes one value');
      if (subject.failed) {
        reason = subject.reason;
      } else if (head.children == null) {
        reason = 'choose without cases';
      } else {
        for (final DenizenItem option in head.children!.items) {
          final DenizenCommand when = denizenCommand(option.text);
          if (option.children == null) {
            reason = 'case without commands';
            break;
          }
          if (when.name == 'default' && when.args.isEmpty) {
            otherwise = option;
            continue;
          }
          if (when.name != 'case' || when.args.isEmpty) {
            reason = 'choose holds a line that is not case or default';
            break;
          }
          _Cond? any;
          for (final DenizenArg value in when.args) {
            final _Result<_Expr> expr = expressions.value(_raw(value), scope, pending);
            if (expr.failed) {
              reason = expr.reason;
              break;
            }
            final _Cond test = _Atom('same(${subject.value}, ${expr.value!.text})');
            any = any == null ? test : _Or(any, test);
          }
          if (reason != null) break;
          conditions.add(any!);
          bodies.add(option);
        }
      }
    } else {
      for (int index = start; index < end; index++) {
        final DenizenItem branch = items[index];
        final List<String> tokens = <String>[];
        denizenSplit(branch.text, tokens, <bool>[]);
        final bool isElse = index > start;
        if (branch.children == null) {
          reason = 'if without a block';
          break;
        }
        if (isElse && tokens.length == 1) {
          if (index != end - 1) {
            reason = 'else before else if';
            break;
          }
          otherwise = branch;
          continue;
        }
        if (isElse && tokens[1].toLowerCase() != 'if') {
          reason = 'unknown else form';
          break;
        }
        final _Result<_Cond> condition = expressions.condition(tokens.sublist(isElse ? 2 : 1), scope, pending);
        if (condition.failed) {
          reason = condition.reason;
          break;
        }
        conditions.add(condition.value!);
        bodies.add(branch);
      }
    }
    if (reason != null || conditions.isEmpty) {
      final String why = reason ?? 'nothing to choose between';
      for (int index = start; index < end; index++) {
        preserveTree(scope, items[index], why);
      }
      return null;
    }
    for (int index = start; index < end; index++) {
      converter.outcome(scope, items[index], 'command', denizenCommand(items[index].text).name, true, '');
    }
    if (command.name == 'choose') {
      for (final DenizenItem option in head.children!.items) {
        converter.outcome(scope, option, 'command', denizenCommand(option.text).name, true, '');
      }
    }
    final List<JObject> blocks = <JObject>[];
    for (final DenizenItem body in bodies) {
      blocks.add(_sequence(block(body.children!.items, 0, scope)));
    }
    JObject? tail = otherwise == null ? null : _sequence(block(otherwise.children!.items, 0, scope));
    for (int index = conditions.length - 1; index >= 0; index--) {
      tail = _build(conditions[index], blocks[index], tail);
    }
    return <JObject>[...pending.steps, tail!];
  }

  /// A `random` block: one of its lines, each with any block it opens, picked evenly as the block runs, by a number
  /// drawn into a temporary and a condition chain on it.
  List<JObject> random(DenizenItem item, _Scope scope) {
    final List<DenizenItem> options = item.children!.items;
    converter.outcome(scope, item, 'command', 'random', true, '');
    final String drawn = converter.temporary(scope);
    final JObject set = _plain('set')
      ..addString('variable', drawn)
      ..add('value', JObject()..addString('expression', 'random(1, ${options.length})'));
    JObject? chain;
    final List<JObject> bodies = <JObject>[];
    for (final DenizenItem option in options) {
      bodies.add(_sequence(block(<DenizenItem>[option], 0, scope)));
    }
    for (int index = options.length - 1; index >= 0; index--) {
      chain = _build(_Atom('($drawn == ${index + 1})'), bodies[index], chain);
    }
    return <JObject>[set, chain!];
  }

  /// The value a choose compares: a variable as it is, anything else read once into a temporary.
  _Result<String> choice(String raw, _Scope scope, _Pending pending) {
    final _Result<_Expr> subject = expressions.value(raw, scope, pending);
    if (subject.failed) return _Result<String>.fail(subject.reason!);
    if (_full('[a-z][a-z0-9_]*', subject.value!.text)) return _Result<String>.ok(subject.value!.text);
    final String temporary = converter.temporary(scope);
    pending.steps.add(_plain('set')
      ..addString('variable', temporary)
      ..add('value', JObject()..addString('expression', subject.value!.text)));
    return _Result<String>.ok(temporary);
  }

  // ---- Loops ----

  List<JObject>? loop(DenizenItem item, DenizenCommand command, _Scope scope) {
    final _Pending pending = _Pending();
    final String kind = command.name;
    final SplayTreeMap<String, String> definitions = SplayTreeMap<String, String>.of(scope.definitions);
    final JObject node = _plain(kind);
    String? reason;
    switch (kind) {
      case 'foreach':
        String as = 'value';
        String key = 'key';
        String? list;
        bool keyed = false;
        for (final DenizenArg arg in command.args) {
          if (arg.prefix == 'as') {
            as = arg.value.toLowerCase();
          } else if (arg.prefix == 'key') {
            key = arg.value.toLowerCase();
            keyed = true;
          } else if (list == null) {
            list = _raw(arg);
          } else {
            reason = 'foreach argument ${_raw(arg)} has no Animus equivalent';
            break;
          }
        }
        if (reason != null) break;
        if (list == null) {
          reason = 'foreach without a list';
          break;
        }
        final _Result<_Expr> source =
            list.contains('<') && denizenSegments(list).length == 1 ? expressions.value(list, scope, pending) : literalList(list, scope, pending);
        if (source.failed) {
          reason = source.reason;
          break;
        }
        node.add('list', JObject()..addString('expression', source.value!.text));
        final String variable = _definitionVariable(as);
        converter.declare(scope, variable, 'any');
        node.addString('as', variable);
        definitions
          ..remove(as)
          ..remove(key);
        // Each item of a list of NPCs is an NPC, so its attributes read NPC facts and flags.
        if (source.value!.kind == 'N') {
          definitions[as] = '@npc:$variable';
          node.addInt('maximum', 1024);
        }
        // Each item of an inventory is an item, whose attributes read its material, amount and name.
        if (source.value!.kind == 'I') definitions[as] = '@item:$variable';
        if (_mentionsBody(item, '[loop_index]')) {
          final String index = converter.loopIndex(scope);
          node.addString('index', index);
          definitions['loop_index'] = '($index + 1)';
        }
        if (keyed || _mentionsBody(item, '[$key]') || _mentionsBody(item, '[$key.')) {
          final String keyVariable = _definitionVariable(key);
          converter.declare(scope, keyVariable, 'any');
          node.addString('key', keyVariable);
        }
      case 'repeat':
        String as = 'value';
        String? count;
        for (final DenizenArg arg in command.args) {
          if (arg.prefix == 'as') {
            as = arg.value.toLowerCase();
          } else if (arg.prefix.isEmpty && count == null) {
            count = arg.value;
          } else {
            reason = 'repeat argument ${_raw(arg)} has no Animus equivalent';
            break;
          }
        }
        if (reason != null) break;
        if (count == null) {
          reason = 'repeat without a count';
          break;
        }
        if (_full('[0-9]{1,4}', count)) {
          final int literal = int.parse(count);
          if (literal > 1024) {
            reason = 'repeat more than 1024 times';
            break;
          }
          if (literal <= 128) {
            node.addInt('count', literal);
          } else {
            node
              ..add('count', JObject()..addString('expression', literal.toString()))
              ..addInt('maximum', literal);
          }
        } else {
          final _Result<_Expr> expr = expressions.value(count, scope, pending);
          if (expr.failed) {
            reason = expr.reason;
            break;
          }
          node
            ..add('count', JObject()..addString('expression', 'int(${expr.value!.text})'))
            ..addInt('maximum', 1024);
        }
        definitions.remove(as);
        if (_mentionsBody(item, '[$as]') || _mentionsBody(item, '[loop_index]')) {
          final String index = converter.loopIndex(scope);
          node.addString('index', index);
          definitions[as] = '($index + 1)';
          definitions['loop_index'] = '($index + 1)';
        }
      default:
        if (_mentionsBody(item, '[loop_index]')) {
          reason = 'while gives no pass number for <[loop_index]>';
          break;
        }
        final List<String> tokens = <String>[];
        denizenSplit(item.text, tokens, <bool>[]);
        final _Result<_Cond> condition = expressions.condition(tokens.sublist(1), scope, pending);
        if (condition.failed) {
          reason = condition.reason;
          break;
        }
        if (_capabilities(condition.value!)) {
          reason = 'a while condition cannot check permissions; it must be one expression';
          break;
        }
        if (pending.steps.isNotEmpty) {
          reason = 'a while condition with procedure tags or map constants would be read only once';
          break;
        }
        node
          ..addString('expression', _render(condition.value!))
          ..addInt('maximum', 1024);
    }
    if (reason != null) {
      preserveTree(scope, item, reason);
      return null;
    }
    converter.outcome(scope, item, 'command', kind, true, '');
    final List<String> loops = <String>[...scope.loops, kind];
    final _Scope inner = scope.loop(definitions, loops);
    node.add('body', _sequence(block(item.children!.items, 0, inner)));
    return <JObject>[...pending.steps, node];
  }

  /// A literal list such as `a|b|c`, items with tags allowed.
  _Result<_Expr> literalList(String raw, _Scope scope, _Pending pending) {
    final List<String> items = <String>[];
    for (final String piece in _pipes(raw)) {
      if (piece.isEmpty) continue;
      final _Result<_Expr> item = expressions.value(piece, scope, pending);
      if (item.failed) return item;
      items.add(item.value!.text);
    }
    return _Result<_Expr>.ok(_Expr('[${items.join(', ')}]', 'l'));
  }

  /// `foreach stop`, `repeat next` and so on: break or continue the innermost loop of that kind.
  List<JObject>? control(DenizenItem item, DenizenCommand command, _Scope scope) {
    String? reason;
    final String word = command.args.length == 1 ? command.args.first.value.toLowerCase() : '';
    if (word != 'stop' && word != 'next') {
      reason = '${command.name} without a block or stop/next';
    } else if (scope.loops.isEmpty) {
      reason = '${command.name} $word outside a converted loop';
    } else if (scope.loops.last != command.name) {
      reason = '${command.name} $word would end an outer loop; Animus breaks only the innermost';
    }
    if (reason != null) {
      preserveTree(scope, item, reason);
      return null;
    }
    converter.outcome(scope, item, 'command', command.name, true, '');
    return <JObject>[_plain(word == 'stop' ? 'break' : 'continue')];
  }

  // ---- Commands ----

  _Converted simple(DenizenCommand command, _Scope scope, _Pending pending) {
    final _Converted? fanned = fanout(command, scope, pending);
    if (fanned != null) return fanned;
    return switch (command.name) {
        'note' => _noteOf(command) != null
            ? _Converted.of(<JObject>[])
            : const _Converted.kept('only a literal cuboid or ellipsoid noted as:name has an Animus equivalent, as the bounds of area triggers'),
        'narrate' => narrate(command, scope, pending),
        // An interaction trigger already drops a player's clicks while their run of it is going, which is what engaging guards against.
        'engage' || 'disengage' => scope.server ? _Converted.kept('${command.name} needs an NPC') : _Converted.of(<JObject>[]),
        'cooldown' => _cooldown(command, scope),
        'announce' => announce(command, scope, pending),
        'chat' => chat(command, scope, pending),
        'wait' => waitFor(command, scope, pending),
        'flag' => flag(command, scope, pending),
        'define' => define(command, scope, pending),
        'zap' => zap(command, scope),
        'run' || 'inject' => call(command, scope, pending),
        'execute' => execute(command, scope, pending),
        'give' => give(command, scope, pending),
        'take' => take(command, scope, pending),
        'look' => look(command, scope, pending),
        'walk' => scope.server ? const _Converted.kept(_noNpc) : _walk(command),
        'equip' => scope.server ? const _Converted.kept(_noNpc) : equip(command),
        'trait' => scope.server ? const _Converted.kept(_noNpc) : _trait(command),
        'lookclose' => lookclose(command, scope, pending),
        'explode' => explode(command, scope, pending),
        'playsound' => sound(command, scope, pending, false),
        'animate' => animate(command, scope, pending),
        'playeffect' => _particle(command, scope, false),
        'actionbar' => actionbar(command, scope, pending),
        'title' => title(command, scope, pending),
        'teleport' => teleport(command, scope, pending),
        'adjust' => adjust(command, scope, pending),
        'bossbar' => bossbar(command, scope, pending),
        'sidebar' => sidebar(command, scope, pending),
        'inventory' => inventory(command),
        'debug' => _Converted.of(<JObject>[]),
        'trigger' => const _Converted.kept("trigger settings change only in on assignment; the NPC's saved triggers are used"),
        '' => const _Converted.kept('empty command line'),
        _ => _Converted.kept('no Animus equivalent for ${command.name}'),
      };
  }
}
