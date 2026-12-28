/// The plugin's `BehaviorEngine`: every branch of every run takes one step a
/// tick, and an answer reaches its run at the start of the tick after it
/// came.
library;

import 'dart:collection';
import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../inspect/behavior_eval.dart';
import '../inspect/behavior_operands.dart';
import 'behavior_memory.dart';
import 'behavior_run.dart';

part 'behavior_engine_steps.dart';

const int _maxWaitTicks = 72000, _maxPasses = 128;

final class BehaviorEngine {
  BehaviorEngine(this.host, {required this.memory, required this.random, this.limits = const BehaviorLimits()});

  final BehaviorHost host;
  final BehaviorMemory memory;
  final math.Random random;
  final BehaviorLimits limits;

  int _tick = 0, _nextRun = 0, _nextFiber = 0;
  final Map<int, _Execution> _runs = <int, _Execution>{};
  final Set<_Fiber> _fibers = LinkedHashSet<_Fiber>.identity();
  final Queue<_Fiber> _order = ListQueue<_Fiber>();
  final List<_Pending> _calls = <_Pending>[];

  int get now => _tick;
  bool get busy => _runs.isNotEmpty;
  Iterable<BehaviorRun> get runs => _runs.values.map((_Execution execution) => execution.run);

  /// Starts [routine] of [behavior], or its entry. Returns the run, or a run
  /// that has already failed with the plugin's code when it is not admitted.
  BehaviorRun start(JsonMap behavior, BehaviorSubject subject, {String? routine, Map<String, Object?> context = const <String, Object?>{}}) {
    final BehaviorRun run = BehaviorRun(
      id: ++_nextRun,
      behavior: behavior,
      routine: routine ?? asString(behavior['entry']) ?? 'main',
      subject: subject,
      context: context,
      started: _tick,
      limits: limits,
    );
    BehaviorRun refused(String code, String message) => run
      ..state = BehaviorState.failed
      ..reason = code
      ..message = message
      ..ended = _tick;
    final Object? root = asMap(behavior['routines'])[run.routine];
    if (root == null) return refused('program-invalid', 'There is no routine named ${run.routine}.');
    if (_runs.length >= limits.executions || _fibers.length >= limits.fibers) return refused('behavior-capacity', 'Too many behaviors run at once.');
    final _Execution execution = _Execution(run);
    final Map<String, Object?> initial = <String, Object?>{};
    for (final MapEntry<String, Object?> entry in execution.declared.entries) {
      initial[entry.key] = asMap(entry.value)['initial'];
      final String? scope = execution.scopeOf(entry.key);
      if (scope == null) continue;
      if (BehaviorMemory.needsPlayer(scope) && subject.player == null) {
        return refused('behavior-state-player-required', '${entry.key} belongs to a player, and nothing here brings one.');
      }
      final Object? stored = memory.read(execution.keyOf(entry.key));
      if (stored == null) continue;
      if (!_holds(execution.typeOf(entry.key), stored)) return refused('behavior-state-type-mismatch', 'The stored ${entry.key} is of another type.');
      initial[entry.key] = stored;
    }
    final _Fiber fiber = _Fiber(++_nextFiber, execution, initial, null, 0)..push(root, childPath(r'$.routines', run.routine), 0);
    execution.root = fiber;
    _runs[run.id] = execution;
    _add(fiber);
    return run;
  }

  /// Ends [run] from outside, as when its NPC goes.
  void cancel(BehaviorRun run, String reason) {
    final _Execution? execution = _runs[run.id];
    if (execution != null) _end(execution, BehaviorState.cancelled, reason);
  }

  void tick() {
    _tick++;
    for (final _Execution execution in _runs.values.toList()) {
      if (_tick - execution.run.started >= execution.run.limits.lifetimeTicks) {
        _end(execution, BehaviorState.budgetExhausted, 'execution-lifetime', message: 'The run takes longer than ${execution.run.limits.lifetimeTicks} ticks.');
      }
    }
    _resolve();
    final int visits = math.min(_order.length, limits.workPerTick);
    for (int visit = 0; visit < visits && _order.isNotEmpty; visit++) {
      final _Fiber fiber = _order.removeFirst();
      if (_ready(fiber)) _advance(fiber);
      if (_fibers.contains(fiber)) _order.addLast(fiber);
    }
  }

  void _advance(_Fiber fiber) {
    final BehaviorRun run = fiber.execution.run;
    if (run.steps >= run.limits.totalSteps) {
      _end(
        fiber.execution,
        BehaviorState.budgetExhausted,
        'execution-step-budget',
        fiber: fiber,
        message: 'The run takes more than ${run.limits.totalSteps} steps.',
      );
      return;
    }
    run.steps++;
    try {
      _step(fiber);
    } on _Failure catch (failure) {
      _fail(fiber, failure);
    }
    if (_fibers.contains(fiber) && fiber.stack.isEmpty && fiber.awaiting == null && fiber.wakeTick <= _tick) _finish(fiber);
  }

  bool _ready(_Fiber fiber) {
    if (!_fibers.contains(fiber) || fiber.awaiting != null || fiber.wakeTick > _tick) return false;
    if (fiber.stack.isEmpty) {
      _finish(fiber);
      return false;
    }
    final _Frame frame = fiber.stack.last;
    if ((frame.join?.remaining ?? 0) > 0) return false;
    final String? type = asString(frame.node['type']);
    final bool asks = type == 'action' || type == 'condition' && frame.node['expression'] is! String && frame.branch == null;
    return !asks || _calls.length < limits.inFlight;
  }

  void _resolve() {
    for (final _Pending pending in _calls.toList()) {
      final BehaviorAnswer? answer = pending.call.answer;
      if (answer == null || pending.due > _tick) continue;
      final _Fiber fiber = pending.fiber;
      if (_fibers.contains(fiber) && fiber.awaiting == pending) {
        fiber.awaiting = null;
        try {
          _answered(fiber, answer);
        } on _Failure catch (failure) {
          _fail(fiber, failure);
        }
      }
      _calls.remove(pending);
    }
  }

  void _add(_Fiber fiber) {
    _fibers.add(fiber);
    _order.addLast(fiber);
  }

  void _finish(_Fiber fiber) {
    _fibers.remove(fiber);
    _order.remove(fiber);
    final _Join? parent = fiber.parent;
    if (parent == null) {
      _end(fiber.execution, BehaviorState.completed, 'complete');
    } else {
      parent.results[fiber.branch] = fiber;
      parent.remaining--;
    }
  }

  void _end(_Execution execution, BehaviorState state, String reason, {String message = '', _Fiber? fiber}) {
    if (_runs.remove(execution.run.id) == null) return;
    _fibers.removeWhere((_Fiber each) => each.execution == execution);
    _order.removeWhere((_Fiber each) => each.execution == execution);
    for (final _Pending pending in _calls.toList()) {
      if (pending.fiber.execution != execution || state == BehaviorState.completed) continue;
      pending.call.onDrop?.call();
      if (pending.call.answer == null) _calls.remove(pending);
    }
    _refresh(execution.root);
    execution.run
      ..state = state
      ..reason = reason
      ..message = message
      ..path = fiber == null || fiber.stack.isEmpty ? r'$' : fiber.stack.last.path
      ..depth = fiber == null || fiber.stack.isEmpty ? 0 : fiber.stack.last.depth
      ..fiber = fiber?.id
      ..ended = _tick
      ..variables = execution.root.variables;
    host.ended(execution.run);
  }

  void _fail(_Fiber fiber, _Failure failure) {
    if (failure.code case final String code) _tell(fiber, BehaviorEvent.diagnostic, detail: code);
    _end(fiber.execution, failure.state, failure.reason, message: failure.message, fiber: fiber);
  }

  void _tell(
    _Fiber fiber,
    BehaviorEvent event, {
    _Frame? frame,
    Object? detail,
    Map<String, Object?> values = const <String, Object?>{},
    BehaviorEvalScope? scope,
  }) {
    final _Frame? at = frame ?? (fiber.stack.isEmpty ? null : fiber.stack.last);
    host.told(
      BehaviorMoment(
        run: fiber.execution.run,
        tick: _tick,
        fiber: fiber.id,
        path: at?.path ?? r'$',
        depth: at?.depth ?? 0,
        event: event,
        node: at?.node ?? const <String, Object?>{},
        detail: detail,
        values: values,
        scope: scope,
      ),
    );
  }

  // --- values --------------------------------------------------------------

  /// Only the run's own branch shares scoped variables; the branches of a
  /// parallel step work on copies until they join.
  static bool _shares(_Fiber fiber, String name) => fiber.parent == null && fiber.execution.scopeOf(name) != null;

  Object? _current(_Fiber fiber, String name) {
    if (_shares(fiber, name)) {
      fiber.variables[name] = memory.read(fiber.execution.keyOf(name)) ?? asMap(fiber.execution.declared[name])['initial'];
    }
    return fiber.variables[name];
  }

  void _refresh(_Fiber fiber) {
    for (final String name in fiber.execution.declared.keys) {
      _current(fiber, name);
    }
  }

  void _assign(_Fiber fiber, String name, Object? value) {
    if (_shares(fiber, name)) memory.write(fiber.execution.keyOf(name), value);
    fiber.variables[name] = value;
    fiber.writes.add(name);
  }

  BehaviorEvalScope _scope(_Fiber fiber) {
    final BehaviorRun run = fiber.execution.run;
    final String behavior = run.behaviorId;
    String stored(String owner, String scope, String name) {
      if (BehaviorMemory.needsPlayer(scope) && fiber.subject.player == null) {
        throw _Failure.expression(r'$', 'The expression failed: a $scope flag needs a player, and this run has none.', code: 'behavior-expression-failed');
      }
      return BehaviorMemory.key(owner, scope, name, fiber.subject);
    }

    return BehaviorEvalScope(
      read: (String name) => _current(fiber, name),
      flag: (String scope, String name) => memory.read(stored(BehaviorMemory.flags(behavior), scope, name)),
      quest: (String scope, String name) => asInt(memory.read(stored(BehaviorMemory.quests(behavior), scope, name))) ?? 0,
      random: random,
      context: run.context,
      server: run.behavior['server'] == true,
      assumes: host.assumes,
      facts: host.facts(fiber.subject, behavior),
    );
  }

  /// The value of an operand for a variable of [type]; null keeps the
  /// value's own type.
  Object? _operand(_Fiber fiber, Object? value, String? type, String field, BehaviorEvalScope scope) {
    final (Object? result, String at) = switch (operandMode(value, type: type)) {
      OperandMode.literal => (value, field),
      OperandMode.variable => (_declared(fiber, operandText(value), field), '$field.variable'),
      OperandMode.expression => (_evaluated('$field.expression', () => evaluateBehaviorExpression(operandText(value), scope)), '$field.expression'),
      OperandMode.template => (_evaluated('$field.template', () => renderBehaviorTemplate(operandText(value), scope)), '$field.template'),
    };
    return _converted(result, type, at, (String problem) => 'The result does not fit: $problem.');
  }

  Object? _declared(_Fiber fiber, String name, String field) =>
      fiber.execution.declared.containsKey(name) ? _current(fiber, name) : throw _Failure.unknown(field, 'Reads $name, which is not declared.');

  static Object? _converted(Object? value, String? type, String field, String Function(String problem) words) {
    final (Object? converted, String? problem) = convertForType(value, type);
    return problem == null ? converted : throw _Failure.expression(field, words(problem));
  }

  static Object? _evaluated(String field, Object? Function() evaluate) {
    try {
      return evaluate();
    } on BehaviorEvalFailure catch (failure) {
      throw _Failure.expression(field, 'The expression failed: ${failure.message}.', code: 'behavior-expression-failed');
    }
  }

  static bool _holds(String? type, Object value) => switch (type) {
    'boolean' => value is bool,
    'integer' => value is num && value == value.roundToDouble(),
    'decimal' => value is num,
    'string' => value is String,
    'list' => value is List<Object?>,
    'map' => value is Map<String, Object?>,
    _ => true,
  };
}

final class _Execution {
  _Execution(this.run);

  final BehaviorRun run;
  late final _Fiber root;
  late final JsonMap declared = asMap(run.behavior['variables']);
  late final JsonMap routines = asMap(run.behavior['routines']);

  String? typeOf(String name) => asString(asMap(declared[name])['type']);

  /// The scope of a variable kept beyond the run, else null.
  String? scopeOf(String name) => switch (asString(asMap(declared[name])['scope'])) {
    null || 'execution' => null,
    final String scope => scope,
  };

  /// Scoped variables are always the run's own, also inside a call that runs
  /// for somebody else.
  String keyOf(String name) => BehaviorMemory.key(run.behaviorId, scopeOf(name) ?? 'global', name, run.subject);
}

final class _Fiber {
  _Fiber(this.id, this.execution, Map<String, Object?> variables, this.parent, this.branch)
    : variables = <String, Object?>{...variables},
      subject = execution.run.subject;

  final int id, branch;
  final _Execution execution;
  final _Join? parent;
  final Map<String, Object?> variables;
  final Set<String> writes = <String>{};
  final List<_Frame> stack = <_Frame>[];
  int callDepth = 0, wakeTick = 0;
  _Pending? awaiting;

  /// Who the current routine runs for.
  BehaviorSubject subject;

  void push(Object? node, String path, int depth) => stack.add(_Frame(asMap(node), path, depth));
}

final class _Frame {
  _Frame(this.node, this.path, this.depth);

  final JsonMap node;
  final String path;
  final int depth;

  /// Loop passes, sequence steps, or 1 once a call has begun.
  int index = 0;
  bool started = false;
  int limit = 0;
  List<Object?> items = const <Object?>[];
  List<String>? keys;
  bool? branch;
  _Join? join;
  BehaviorSubject? caller;
}

final class _Join {
  _Join(int count) : results = List<_Fiber?>.filled(count, null), remaining = count;

  final List<_Fiber?> results;
  int remaining;
}

final class _Pending {
  _Pending(this.fiber, this.call, this.due);

  final _Fiber fiber;
  final BehaviorCall call;
  final int due;
}

/// Ends the run a step belongs to.
final class _Failure implements Exception {
  const _Failure(this.state, this.reason, this.message, {this.code});
  _Failure.expression(String field, String message, {String code = 'behavior-expression-type'})
    : this(BehaviorState.failed, 'expression-failed:$field', message, code: code);

  /// A document the plugin does not load.
  const _Failure.unknown(String field, String message) : this(BehaviorState.failed, 'program-invalid', message);

  final BehaviorState state;
  final String reason, message;
  final String? code;
}
