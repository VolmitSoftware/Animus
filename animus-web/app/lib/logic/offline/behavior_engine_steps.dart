part of 'behavior_engine.dart';

extension _Steps on BehaviorEngine {
  void _step(_Fiber fiber) {
    final _Frame frame = fiber.stack.last;
    final JsonMap node = frame.node;
    switch (asString(node['type'])) {
      case 'sequence':
        final JsonList steps = asList(node['steps']);
        if (frame.index < steps.length) {
          final int at = frame.index++;
          fiber.push(steps[at], indexPath('${frame.path}.steps', at), frame.depth);
        } else {
          fiber.stack.removeLast();
        }
      case 'wait':
        _wait(fiber, frame);
      case 'set':
        _set(fiber, frame);
      case 'condition':
        _condition(fiber, frame);
      case 'action':
        _invoke(fiber, frame, condition: false);
      case 'repeat':
        _repeat(fiber, frame);
      case 'foreach':
        _foreach(fiber, frame);
      case 'while':
        _while(fiber, frame);
      case 'break':
        _tell(fiber, BehaviorEvent.breaks, frame: frame);
        _unwind(fiber);
        if (fiber.stack.isNotEmpty) fiber.stack.removeLast();
      case 'continue':
        _tell(fiber, BehaviorEvent.continues, frame: frame);
        _unwind(fiber);
      case 'return':
        _return(fiber, frame);
      case 'call':
        _call(fiber, frame);
      case 'parallel':
        _parallel(fiber, frame);
      default:
        throw _Failure.unknown(frame.path, 'Unknown node type ${node['type']}.');
    }
  }

  void _wait(_Fiber fiber, _Frame frame) {
    final Object? given = frame.node['ticks'];
    final BehaviorEvalScope scope = _scope(fiber);
    final int ticks = given is Map ? asInt(_operand(fiber, given, 'integer', '${frame.path}.ticks', scope))!.clamp(0, _maxWaitTicks) : asInt(given) ?? 0;
    fiber.stack.removeLast();
    _tell(fiber, BehaviorEvent.waitUntil, frame: frame, detail: _tick + ticks, values: <String, Object?>{'ticks': ticks}, scope: scope);
    if (ticks > 0) fiber.wakeTick = _tick + ticks;
  }

  void _set(_Fiber fiber, _Frame frame) {
    final String name = asString(frame.node['variable']) ?? '?';
    if (!fiber.execution.declared.containsKey(name)) throw _Failure.unknown(frame.path, 'Sets $name, which is not declared.');
    final BehaviorEvalScope scope = _scope(fiber);
    final Object? value = _operand(fiber, frame.node['value'], fiber.execution.typeOf(name), '${frame.path}.value', scope);
    _assign(fiber, name, value);
    fiber.stack.removeLast();
    _tell(fiber, BehaviorEvent.set, frame: frame, detail: name, values: <String, Object?>{'value': value}, scope: scope);
  }

  void _condition(_Fiber fiber, _Frame frame) {
    final Object? expression = frame.node['expression'];
    if (expression is! String) {
      if (frame.branch == null) {
        _invoke(fiber, frame, condition: true);
      } else {
        fiber.stack.removeLast();
        _branch(fiber, frame, taken: frame.branch!);
      }
      return;
    }
    final BehaviorEvalScope scope = _scope(fiber);
    final bool told = _boolean(expression, '${frame.path}.expression', scope);
    final bool taken = host.settle(fiber.execution.run, frame.path, told, scope);
    fiber.stack.removeLast();
    _tell(fiber, BehaviorEvent.conditionResult, frame: frame, detail: taken, scope: scope);
    _branch(fiber, frame, taken: taken);
  }

  static bool _boolean(String expression, String field, BehaviorEvalScope scope) {
    final Object? value = BehaviorEngine._evaluated(field, () => evaluateBehaviorExpression(expression, scope));
    if (value is bool) return value;
    throw _Failure.expression(field, '$expression gave ${displayValue(value)}, not true or false.');
  }

  /// A missing `else` is an empty sequence, which costs a step.
  void _branch(_Fiber fiber, _Frame frame, {required bool taken}) {
    final String side = taken ? 'then' : 'else';
    fiber.push(frame.node[side] ?? const <String, Object?>{'type': 'sequence'}, '${frame.path}.$side', frame.depth + 1);
  }

  void _repeat(_Fiber fiber, _Frame frame) {
    final Object? given = frame.node['count'];
    BehaviorEvalScope? scope;
    if (!frame.started) {
      frame.started = true;
      frame.limit = asInt(given) ?? 0;
      if (given is Map) {
        scope = _scope(fiber);
        final int count = asInt(_operand(fiber, given, 'integer', '${frame.path}.count', scope))!;
        final int most = asInt(frame.node['maximum']) ?? _maxPasses;
        if (count > most) throw _tooMany(frame, 'The loop would pass $count times, and $most is the most.');
        frame.limit = math.max(0, count);
      }
    }
    if (frame.index >= frame.limit) return _leave(fiber, frame, scope);
    final int round = frame.index++;
    _number(fiber, asString(frame.node['index']), round);
    _tell(fiber, BehaviorEvent.pass, values: <String, Object?>{'round': round, 'count': frame.limit}, scope: scope);
    _body(fiber, frame);
  }

  void _foreach(_Fiber fiber, _Frame frame) {
    BehaviorEvalScope? scope;
    if (!frame.started) {
      frame.started = true;
      scope = _scope(fiber);
      final Object? list = _operand(fiber, frame.node['list'], null, '${frame.path}.list', scope);
      switch (list) {
        case final List<Object?> items:
          frame.items = <Object?>[...items];
        case final Map<String, Object?> entries:
          frame
            ..items = entries.values.toList()
            ..keys = entries.keys.toList();
        default:
          throw _Failure.expression('${frame.path}.list', 'foreach needs a list or map, and the value is ${displayValue(list)}.');
      }
      final int most = asInt(frame.node['maximum']) ?? _maxPasses;
      if (frame.items.length > most) throw _tooMany(frame, 'The loop would pass ${frame.items.length} times, and $most is the most.');
    }
    if (frame.index >= frame.items.length) return _leave(fiber, frame, scope);
    final int round = frame.index++;
    final String item = asString(frame.node['as']) ?? '';
    final Object? value = BehaviorEngine._converted(
      frame.items[round],
      fiber.execution.typeOf(item),
      '${frame.path}.as',
      (String problem) => '$item cannot hold ${displayValue(frame.items[round])}: $problem.',
    );
    _assign(fiber, item, value);
    _number(fiber, asString(frame.node['index']), round);
    final String? key = asString(frame.node['key']), at = frame.keys?[round];
    if (key != null && at != null) _assign(fiber, key, at);
    _tell(fiber, BehaviorEvent.pass, values: <String, Object?>{'round': round, 'count': frame.items.length, 'item': value, 'key': ?at}, scope: scope);
    _body(fiber, frame);
  }

  void _while(_Fiber fiber, _Frame frame) {
    final String expression = asString(frame.node['expression']) ?? 'false';
    final BehaviorEvalScope scope = _scope(fiber);
    if (!_boolean(expression, '${frame.path}.expression', scope)) return _leave(fiber, frame, scope);
    final int most = asInt(frame.node['maximum']) ?? _maxPasses;
    if (frame.index >= most) throw _tooMany(frame, 'The loop would pass more than $most times.');
    final int round = frame.index++;
    _tell(fiber, BehaviorEvent.pass, values: <String, Object?>{'round': round}, scope: scope);
    _body(fiber, frame);
  }

  static _Failure _tooMany(_Frame frame, String message) =>
      _Failure(BehaviorState.failed, 'behavior-loop-bound:${frame.path}', message, code: 'behavior-loop-bound');

  void _leave(_Fiber fiber, _Frame frame, BehaviorEvalScope? scope) {
    if (frame.index == 0) _tell(fiber, BehaviorEvent.noPass, scope: scope);
    fiber.stack.removeLast();
  }

  void _number(_Fiber fiber, String? name, int round) {
    if (name != null) _assign(fiber, name, round);
  }

  static void _body(_Fiber fiber, _Frame frame) => fiber.push(frame.node['body'], '${frame.path}.body', frame.depth + 1);

  static void _unwind(_Fiber fiber) {
    while (fiber.stack.isNotEmpty && !const <String>{'repeat', 'foreach', 'while'}.contains(fiber.stack.last.node['type'])) {
      fiber.stack.removeLast();
    }
  }

  void _return(_Fiber fiber, _Frame frame) {
    final BehaviorEvalScope scope = _scope(fiber);
    final bool gives = frame.node.containsKey('value');
    final Object? value = gives ? _operand(fiber, frame.node['value'], null, '${frame.path}.value', scope) : null;
    fiber.stack.removeLast();
    while (fiber.stack.isNotEmpty && !(fiber.stack.last.node['type'] == 'call' && fiber.stack.last.index == 1)) {
      fiber.stack.removeLast();
    }
    _tell(fiber, BehaviorEvent.returns, frame: frame, values: <String, Object?>{if (gives) 'value': value}, scope: scope);
    if (fiber.stack.isEmpty) return;
    final _Frame call = fiber.stack.last;
    final String? into = asString(call.node['result']);
    if (gives && into != null) {
      final Object? kept = BehaviorEngine._converted(
        value,
        fiber.execution.typeOf(into),
        '${call.path}.result',
        (String problem) => '${call.node['routine']} returned ${displayValue(value)}, which $into cannot hold: $problem.',
      );
      _assign(fiber, into, kept);
      _tell(fiber, BehaviorEvent.result, values: <String, Object?>{'variable': into, 'value': kept});
    }
    _back(fiber, call);
  }

  /// The caller goes on, for the player and NPC it ran for.
  static void _back(_Fiber fiber, _Frame call) {
    fiber.callDepth--;
    if (call.caller case final BehaviorSubject caller) fiber.subject = caller;
    fiber.stack.removeLast();
  }

  void _call(_Fiber fiber, _Frame frame) {
    if (frame.index == 1) return _back(fiber, frame);
    final JsonMap node = frame.node;
    final String routine = asString(node['routine']) ?? '';
    if (!fiber.execution.routines.containsKey(routine)) throw _Failure.unknown(frame.path, 'Calls $routine, which does not exist.');
    final BehaviorEvalScope scope = _scope(fiber);
    final Map<String, Object?> assigned = <String, Object?>{};
    for (final MapEntry<String, Object?> argument in asMap(node['arguments']).entries) {
      final Object? value = _operand(fiber, argument.value, fiber.execution.typeOf(argument.key), '${frame.path}.arguments.${argument.key}', scope);
      _assign(fiber, argument.key, value);
      assigned[argument.key] = value;
    }
    final String? player = _subject(fiber, frame, 'player', 'p@', scope), npc = _subject(fiber, frame, 'npc', 'n@', scope);
    final int most = fiber.execution.run.limits.callDepth;
    if (++fiber.callDepth > most) throw _Failure(BehaviorState.budgetExhausted, 'routine-depth', 'Routines call each other more than $most deep.');
    frame.index = 1;
    if (player != null || npc != null) {
      frame.caller = fiber.subject;
      fiber.subject = (npc: npc ?? fiber.subject.npc, player: player ?? fiber.subject.player);
    }
    _tell(fiber, BehaviorEvent.call, detail: routine, values: <String, Object?>{'assigned': assigned});
    fiber.push(fiber.execution.routines[routine], '\$.routines.$routine', frame.depth + 1);
  }

  static final RegExp _uuid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

  String? _subject(_Fiber fiber, _Frame frame, String key, String prefix, BehaviorEvalScope scope) {
    if (!frame.node.containsKey(key)) return null;
    final String field = '${frame.path}.$key', text = '${_operand(fiber, frame.node[key], 'string', field, scope)}'.trim();
    final String id = text.startsWith(prefix) ? text.substring(prefix.length) : text;
    return _uuid.hasMatch(id) ? id.toLowerCase() : throw _Failure.expression(field, 'Expected a UUID, got $id.', code: 'behavior-expression-failed');
  }

  void _parallel(_Fiber fiber, _Frame frame) {
    final JsonList branches = asList(frame.node['branches']);
    if (frame.join case final _Join join) return _joined(fiber, frame, join);
    if (_fibers.length + branches.length > limits.fibers) {
      throw _Failure(BehaviorState.budgetExhausted, 'parallel-fiber-budget', 'More than ${limits.fibers} branches would run at once.');
    }
    _refresh(fiber);
    final _Join join = frame.join = _Join(branches.length);
    final List<int> ids = <int>[];
    for (int index = 0; index < branches.length; index++) {
      final _Fiber child = _Fiber(++_nextFiber, fiber.execution, fiber.variables, join, index)
        ..callDepth = fiber.callDepth
        ..subject = fiber.subject
        ..push(branches[index], indexPath('${frame.path}.branches', index), frame.depth + 1);
      ids.add(child.id);
      _add(child);
    }
    _tell(fiber, BehaviorEvent.parallelStart, values: <String, Object?>{'fibers': ids});
  }

  void _joined(_Fiber fiber, _Frame frame, _Join join) {
    final Map<String, Object?> written = <String, Object?>{};
    for (final _Fiber? branch in join.results) {
      for (final String name in branch!.writes) {
        if (written.containsKey(name)) throw _Failure(BehaviorState.failed, 'parallel-write-conflict:$name', 'Two branches change $name.');
        written[name] = branch.variables[name];
      }
    }
    written.forEach((String name, Object? value) => _assign(fiber, name, value));
    fiber.stack.removeLast();
    _tell(fiber, BehaviorEvent.parallelJoined, frame: frame);
  }

  // --- capabilities ----------------------------------------------------------

  void _invoke(_Fiber fiber, _Frame frame, {required bool condition}) {
    final String capability = asString(frame.node['capability']) ?? '?';
    if (!host.knows(capability, condition: condition)) {
      throw _Failure(BehaviorState.unavailable, 'capability-unavailable:$capability', 'The server does not know $capability.');
    }
    _refresh(fiber);
    final JsonMap arguments = _arguments(fiber, frame, host.holes(capability));
    _tell(fiber, BehaviorEvent.invoking, detail: capability);
    final BehaviorCall call = host.call(
      BehaviorAsk(
        run: fiber.execution.run,
        tick: _tick,
        capability: capability,
        condition: condition,
        arguments: arguments,
        subject: fiber.subject,
        path: frame.path,
        depth: frame.depth,
        fiber: fiber.id,
        node: frame.node,
      ),
    );
    final _Pending pending = _Pending(fiber, call, _tick + 1 + call.ticks);
    _calls.add(pending);
    fiber.awaiting = pending;
  }

  void _answered(_Fiber fiber, BehaviorAnswer answer) {
    final _Frame frame = fiber.stack.last;
    if (answer.status case final String status) {
      throw _Failure(
        switch (status) {
          'unavailable' => BehaviorState.unavailable,
          'cancelled' => BehaviorState.cancelled,
          _ => BehaviorState.failed,
        },
        'invocation-$status',
        answer.message,
        code: answer.code,
      );
    }
    if (answer.value case final bool taken) {
      frame.branch = taken;
      _tell(fiber, BehaviorEvent.conditionResult, detail: taken);
      return;
    }
    if (asString(frame.node['result']) case final String into) {
      final Object? kept = BehaviorEngine._converted(
        answer.value,
        fiber.execution.typeOf(into),
        '${frame.path}.result',
        (String problem) => '$into cannot hold the result: $problem.',
      );
      _assign(fiber, into, kept);
      _tell(fiber, BehaviorEvent.result, values: <String, Object?>{'variable': into, 'value': kept});
    }
    _tell(fiber, BehaviorEvent.actionComplete);
    fiber.stack.removeLast();
    if (fiber.stack.isEmpty) _finish(fiber);
  }

  /// The arguments with their null placeholders filled, in the order they
  /// stand in the document.
  JsonMap _arguments(_Fiber fiber, _Frame frame, BehaviorHoles holes) {
    final JsonMap node = frame.node;
    if (!slotFields.any(node.containsKey)) return asMap(deepCopy(asMap(node['arguments'])));
    final BehaviorEvalScope scope = _scope(fiber);
    String written(String text, String field) =>
        holes.write(text) ??
        (throw _Failure(
          BehaviorState.failed,
          'arguments-invalid:$field',
          'Text filled into a command may hold only letters, digits and _ . : + -, and this is ${displayValue(text)}.',
        ));
    Object? fill(String pointer) {
      for (final String field in slotFields) {
        final JsonMap slots = asMap(node[field]);
        if (!slots.containsKey(pointer)) continue;
        final String at = '${frame.path}.$field[$pointer]';
        if (field == 'templates') {
          return BehaviorEngine._evaluated(at, () => renderBehaviorTemplate(asString(slots[pointer]) ?? '', scope, write: (String text) => written(text, at)));
        }
        final Object? value = field == 'bindings'
            ? _declared(fiber, asString(asMap(slots[pointer])['variable']) ?? '', at)
            : BehaviorEngine._converted(
                BehaviorEngine._evaluated(at, () => evaluateBehaviorExpression(asString(slots[pointer]) ?? '', scope)),
                null,
                at,
                (String problem) => 'The result does not fit: $problem.',
              );
        return switch (value) {
          final String text => written(text, at),
          List<Object?>() || Map<String, Object?>() when holes == BehaviorHoles.plain => _plain(value),
          _ => value,
        };
      }
      return null;
    }

    Object? visit(Object? part, String pointer) => switch (part) {
      null => fill(pointer),
      final Map<String, Object?> entries => <String, Object?>{
        for (final MapEntry<String, Object?> entry in entries.entries) entry.key: visit(entry.value, '$pointer${argumentPointer(entry.key)}'),
      },
      final List<Object?> items => <Object?>[for (final (int index, Object? item) in items.indexed) visit(item, '$pointer/$index')],
      _ => part,
    };
    return asMap(visit(asMap(node['arguments']), ''));
  }

  static Object? _plain(Object? value) => switch (value) {
    final String text => BehaviorHoles.plain.write(text),
    final List<Object?> items => <Object?>[for (final Object? item in items) _plain(item)],
    final Map<String, Object?> entries => <String, Object?>{
      for (final MapEntry<String, Object?> entry in entries.entries) BehaviorHoles.plain.write(entry.key)!: _plain(entry.value),
    },
    _ => value,
  };
}
