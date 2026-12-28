/// Flags and definitions.
part of 'denizen_converter.dart';

extension _Flags on _Commands {
  /// The new value of a Denizen data action (`++`, `+:n`, `->:v`, ...) on the current value. A null value when it is
  /// a plain value.
  _Result<String> dataAction(String action, String current, String currentNumber, _Scope scope, _Pending pending) {
    if (action == '++') return _Result<String>.ok('($currentNumber + 1)');
    if (action == '--') return _Result<String>.ok('($currentNumber - 1)');
    for (final String operator in <String>['+:', '-:', '*:', '/:']) {
      if (!action.startsWith(operator)) continue;
      final _Result<_Expr> amount = expressions.value(action.substring(2), scope, pending);
      if (amount.failed) return _Result<String>.fail(amount.reason!);
      return _Result<String>.ok('($currentNumber ${operator[0]} ${_numeric(amount.value!)})');
    }
    if (action.startsWith('->:')) {
      final _Result<_Expr> item = expressions.value(action.substring(3), scope, pending);
      if (item.failed) return _Result<String>.fail(item.reason!);
      return _Result<String>.ok('append($current, ${item.value!.text})');
    }
    if (action.startsWith('<-:')) {
      final _Result<_Expr> item = expressions.value(action.substring(3), scope, pending);
      if (item.failed) return _Result<String>.fail(item.reason!);
      final String found = 'index_of($current, ${item.value!.text})';
      return _Result<String>.ok('($found >= 0 ? remove($current, $found) : $current)');
    }
    if (action.startsWith('|:')) {
      String list = current;
      for (final String piece in _pipes(action.substring(2))) {
        if (piece.isEmpty) continue;
        if (piece.contains('<')) return const _Result<String>.fail('adding a computed list with |: has no Animus expression; list items must be written out');
        list = 'append($list, ${_literal(piece).text})';
      }
      return _Result<String>.ok(list);
    }
    return const _Result<String>.ok(null);
  }

  /// `flag player|npc|server name:value`, and a flag on players held in a definition or listed online
  /// (`flag <[target]> ...`, `flag <server.online_players> ...`): the same flag set for each player in a `foreach` over
  /// `players(...)`, which holds one player or a list and skips anything that is no player.
  _Converted flag(DenizenCommand command, _Scope scope, _Pending pending) {
    if (command.args.length < 2) return const _Converted.kept('flag needs a target and a name');
    final DenizenArg first = command.args.first;
    final String target = first.value.toLowerCase().replaceAll('<', '').replaceAll('>', '');
    if (first.prefix.isNotEmpty) return const _Converted.kept('flags on other objects have no Animus equivalent');
    if (<String>['player', 'npc', 'server'].contains(target)) {
      if (target == 'npc' && scope.server) return const _Converted.kept('flag npc needs an NPC; $_noNpc');
      return flagOf(command, _scopeOf(target), null, scope, pending);
    }
    if (!_full(r'\[[a-z0-9_]+]|server\.online_players', target)) return const _Converted.kept('flags on other objects have no Animus equivalent');
    if (target.startsWith('[') && (scope.doc.kinds[target.substring(1, target.length - 1)] ?? 'a') == _unconverted) {
      return _Converted.kept('flag on definition ${target.substring(1, target.length - 1)}, whose value did not convert');
    }
    final _Result<_Expr> who = expressions.value(first.value, scope, pending);
    if (who.failed) return _Converted.kept(who.reason!);
    if (who.value!.kind == 'L') return locationFlag(command, who.value!.text, scope, pending);
    if (who.value!.kind == 'e') return flagOf(command, 'npc', who.value!.text, scope, pending);
    final String each = converter.temporary(scope);
    final bool npcs = who.value!.kind == 'N';
    final _Converted single = flagOf(command, npcs ? 'npc' : 'player', each, scope, pending);
    if (single.reason.isNotEmpty) return single;
    final JObject loop = _plain('foreach')
      ..add('list', JObject()..addString('expression', npcs ? who.value!.text : 'players(${who.value!.text})'))
      ..addString('as', each)
      ..addInt('maximum', npcs ? 1024 : 100)
      ..add('body', _sequence(single.steps));
    return _Converted.of(<JObject>[loop]);
  }

  /// A flag on a location held in a definition: Denizen keeps it on the block there, and Animus in a global flag named
  /// `locations-<name>` that maps each block, written `x,y,z,world`, to its value. Expiry has no per-block form.
  _Converted locationFlag(DenizenCommand command, String location, _Scope scope, _Pending pending) {
    if (command.args.length > 2) return const _Converted.kept('a flag on a location takes no expire');
    final String rawName = _raw(command.args[1]);
    final int colon = rawName.indexOf(':');
    final String denizen = (colon < 0 ? rawName : rawName.substring(0, colon)).toLowerCase();
    final String value = colon < 0 ? '' : rawName.substring(colon + 1);
    final _Result<String> name = expressions.locationFlagName(denizen, scope, pending);
    if (name.failed) return _Converted.kept(name.reason!);
    final String key = _blockKey(location);
    final String blocks = expressions.locationBlocks(name.value!, scope, pending);
    final String written;
    if (colon >= 0 && value == '!') {
      written = 'remove($blocks, $key)';
    } else {
      final String held = 'get($blocks, $key, ';
      final _Result<String> computed = colon < 0 ? const _Result<String>.ok(null) : dataAction(value, '$held[])', 'num(${held}0))', scope, pending);
      if (computed.failed) return _Converted.kept(computed.reason!);
      String? stored = computed.value;
      if (stored == null && colon < 0) stored = 'true';
      if (stored == null) {
        final _Result<_Expr> operand = expressions.value(value, scope, pending);
        if (operand.failed) return _Converted.kept(operand.reason!);
        stored = operand.value!.text;
      }
      written = 'put($blocks, $key, $stored)';
    }
    if (written.length > _maximumExpression) return const _Converted.kept('expression longer than 4096 characters');
    final _Action action = _Action();
    action.expression('name', name.value!);
    action.put('scope', const JString('global'));
    action.expression('value', written);
    return _Converted.of(<JObject>[action.node('animus:set-flag')]);
  }

  /// One flag write of [scopeName]; [other] holds another player, or NPC for an NPC flag, whose flag it is.
  _Converted flagOf(DenizenCommand command, String scopeName, String? other, _Scope scope, _Pending pending) {
    final String argument = scopeName == 'npc' ? 'npc' : 'player';
    int? expire;
    String? computedExpire;
    for (int index = 2; index < command.args.length; index++) {
      final DenizenArg arg = command.args[index];
      if (arg.prefix != 'expire' && arg.prefix != 'duration') return _Converted.kept('flag argument ${_raw(arg)} has no Animus equivalent');
      int? ticks = denizenTicks(arg.value);
      final _Result<String> computed = ticks == null ? this.ticks(arg.value, scope, pending) : const _Result<String>.ok('');
      if (computed.failed) return _Converted.kept('flag expire ${computed.reason}');
      if (_full('[0-9]{1,8}', computed.value!)) ticks = int.parse(computed.value!);
      if (ticks == null) {
        computedExpire = 'clamp(ceil(${computed.value} / 20), 1, 31536000)';
        continue;
      }
      final int seconds = (ticks + 19) ~/ 20 > 1 ? (ticks + 19) ~/ 20 : 1;
      if (seconds > 31536000) return const _Converted.kept('flag expire longer than a year');
      expire = seconds;
    }
    final String rawName = _raw(command.args[1]);
    final int colon = rawName.indexOf(':');
    final String denizen = (colon < 0 ? rawName : rawName.substring(0, colon)).toLowerCase();
    final String value = colon < 0 ? '' : rawName.substring(colon + 1);
    // A name joined with tags, such as npc_done_<npc.id>, is computed as the run writes it, like the reads of it.
    final _Result<String> named = denizenSegments(denizen).any((DenizenSegment segment) => segment.tag)
        ? expressions.flagNameExpression(denizen, scope, pending)
        : const _Result<String>.fail('');
    final String? name = _flagName(denizen);
    if (named.failed && (denizen.contains('<') || denizen.contains('[') || name == null)) {
      return _Converted.kept('flag name $denizen cannot be an Animus flag name');
    }
    final String nameExpression = named.failed ? _quote(name!) : named.value!;
    final _Action action = _Action();
    if (named.failed) {
      action.put('name', JString(name!));
    } else {
      action.expression('name', nameExpression);
    }
    action.put('scope', JString(scopeName));
    if (colon >= 0 && value == '!') {
      if (expire != null || computedExpire != null) return const _Converted.kept('clearing a flag takes no expire');
      action.put('clear', const JBool(true));
      if (other != null) action.expression(argument, other);
      return _Converted.of(<JObject>[action.node('animus:set-flag')]);
    }
    if (colon >= 0) {
      final String read = other != null ? '${argument}_flag($other, $nameExpression, ' : 'flag(${_quote(scopeName)}, $nameExpression, ';
      final _Result<String> computed = dataAction(value, '$read[])', 'num(${read}0))', scope, pending);
      if (computed.failed) return _Converted.kept(computed.reason!);
      if (computed.value != null) {
        if (computed.value!.length > _maximumExpression) return const _Converted.kept('expression longer than 4096 characters');
        action.expression('value', computed.value!);
      } else {
        final _Result<JElement> operand = expressions.operand(value, scope, pending);
        if (operand.failed) return _Converted.kept(operand.reason!);
        final JElement result = operand.value!;
        if (result is JObject && result.has('expression')) {
          action.expression('value', result.get('expression')!.asPrimitive.asString);
        } else if (result is JObject) {
          action.put('value', JNull.instance);
          action.templates.addString('/value', result.get('template')!.asPrimitive.asString);
        } else {
          action.put('value', result);
        }
      }
    }
    if (expire != null) action.put('expireSeconds', JInt.of(expire));
    if (computedExpire != null) action.expression('expireSeconds', computedExpire);
    if (other != null) action.expression(argument, other);
    return _Converted.of(<JObject>[action.node('animus:set-flag')]);
  }

  _Converted define(DenizenCommand command, _Scope scope, _Pending pending) {
    if (command.args.isEmpty) return const _Converted.kept('define without a name');
    final DenizenArg first = command.args.length == 1 ? denizenPrefixed(command.args.first) : command.args.first;
    final String name;
    final String value;
    bool isAction = false;
    if (first.prefix.isNotEmpty && command.args.length == 1) {
      name = first.prefix;
      value = first.value;
      isAction = true;
    } else {
      if (first.prefix.isNotEmpty || command.args.length != 2) return const _Converted.kept('define takes a name and one value');
      name = first.value.toLowerCase();
      value = _raw(command.args[1]);
    }
    if (name.contains('<') || name.contains('.') || name.contains('[')) return const _Converted.kept('defining a computed name or a map key has no Animus equivalent');
    final String variable = _definitionVariable(name);
    converter.declare(scope, variable, 'any');
    final JObject set = _plain('set')..addString('variable', variable);
    if (isAction) {
      if (value == '!') {
        set.addString('value', '');
        return _Converted.of(<JObject>[set]);
      }
      // An unset definition is empty text: a list action starts from an empty list and a number from zero, as in Denizen.
      final String unset = "same(text($variable), '')";
      final _Result<String> computed = dataAction(value, '($unset ? [] : $variable)', 'num(($unset ? 0 : $variable))', scope, pending);
      if (computed.failed) return _Converted.kept(computed.reason!);
      if (computed.value != null) {
        set.add('value', JObject()..addString('expression', computed.value!));
        return _Converted.of(<JObject>[set]);
      }
    }
    final _Result<JElement> operand = typedOperand(value, scope, pending, (String kind) {
      if (kind == 'e' || kind == 'N' || kind == 'L' || kind == 'i' || kind == 'I') {
        scope.doc.kinds[name] = kind;
      } else {
        scope.doc.kinds.remove(name);
      }
    });
    // A definition whose value did not convert holds nothing, so a flag on it is kept rather than set on nobody.
    if (operand.failed) {
      scope.doc.kinds[name] = _unconverted;
      return _Converted.kept(operand.reason!);
    }
    set.add('value', operand.value);
    return _Converted.of(<JObject>[set]);
  }

  _Converted zap(DenizenCommand command, _Scope scope) {
    if (scope.server) return const _Converted.kept('zap moves an interact step with an NPC; $_noNpc');
    _Interact? target = scope.interact;
    String? step;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix == 'script') {
        target = converter.interacts[arg.value.toLowerCase()];
        continue;
      }
      if (arg.prefix == 'step') {
        step = arg.value;
        continue;
      }
      if (arg.prefix.isNotEmpty) return _Converted.kept('zap argument ${arg.prefix}: has no Animus equivalent');
      if (converter.interacts.containsKey(arg.value.toLowerCase()) && step == null && identical(target, scope.interact)) {
        target = converter.interacts[arg.value.toLowerCase()];
        continue;
      }
      if (step != null) return const _Converted.kept('zap with a duration has no Animus equivalent');
      step = arg.value;
    }
    if (target == null) return const _Converted.kept("zap outside an interact script needs the script's name");
    final _Interact interact = target;
    final int stage;
    if (step == null) {
      if (scope.interact == null || !identical(scope.interact, interact) || scope.step < 0 || scope.step + 1 >= interact.order.length) {
        return const _Converted.kept('zap to the next step needs a following step');
      }
      stage = interact.stage(interact.order[scope.step + 1])!;
    } else {
      if (step.contains('<')) return const _Converted.kept('zap to a computed step has no Animus equivalent');
      final int? found = interact.stage(step);
      if (found == null) return _Converted.kept('no step $step in ${interact.container.name}');
      stage = found;
    }
    return _Converted.of(<JObject>[
      actionNode(
          'animus:set-quest-state',
          JObject()
            ..addString('name', interact.quest)
            ..addString('scope', 'relationship')
            ..addInt('value', stage)),
    ]);
  }
}
