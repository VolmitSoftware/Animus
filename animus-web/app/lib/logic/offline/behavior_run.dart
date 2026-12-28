/// A behavior as it runs: who it runs for, what it asks its host, and what it
/// tells while it goes on.
library;

import '../gui/gui_json.dart';
import '../inspect/behavior_eval.dart';
import '../inspect/behavior_facts.dart';
import 'behavior_memory.dart';

/// What one run may take, as `BehaviorEngine.Limits`.
final class BehaviorLimits {
  const BehaviorLimits({
    this.executions = 64,
    this.fibers = 128,
    this.inFlight = 16,
    this.workPerTick = 256,
    this.totalSteps = 4096,
    this.lifetimeTicks = 20000,
    this.callDepth = 8,
  });

  /// For the whole engine: runs, their branches, unanswered calls and steps
  /// of one tick.
  final int executions, fibers, inFlight, workPerTick;

  /// For one run.
  final int totalSteps, lifetimeTicks, callDepth;
}

enum BehaviorState { running, completed, cancelled, failed, unavailable, budgetExhausted }

/// How text that a run fills into a capability's arguments is written.
enum BehaviorHoles {
  raw,

  /// For server commands: letters, digits and `_ . : + -` only.
  safe,

  /// For text players read: `%` becomes its full width form, so no
  /// placeholder comes of it.
  plain;

  static final RegExp _safe = RegExp(r'^[\p{L}\p{N}_.:+-]*$', unicode: true);

  /// [text] as it is written, or null when it may not be.
  String? write(String text) => switch (this) {
    BehaviorHoles.raw => text,
    BehaviorHoles.safe => _safe.hasMatch(text) ? text : null,
    BehaviorHoles.plain => text.replaceAll('%', '\uFF05'),
  };
}

/// One capability a run asks for.
final class BehaviorAsk {
  const BehaviorAsk({
    required this.run,
    required this.tick,
    required this.capability,
    required this.condition,
    required this.arguments,
    required this.subject,
    required this.path,
    required this.depth,
    required this.fiber,
    required this.node,
  });

  final BehaviorRun run;
  final int tick;
  final String capability;
  final bool condition;

  /// The arguments with every placeholder filled.
  final JsonMap arguments;
  final BehaviorSubject subject;
  final String path;

  /// How far in the step is shown, and the branch it belongs to.
  final int depth, fiber;
  final JsonMap node;
}

/// How a capability ended: a result map, yes or no, or a refusal, which ends
/// the run.
final class BehaviorAnswer {
  const BehaviorAnswer.done([JsonMap this.value = const <String, Object?>{}]) : status = null, code = null, message = '';
  const BehaviorAnswer.decided(bool this.value) : status = null, code = null, message = '';
  const BehaviorAnswer.refused(String this.status, String this.code, this.message) : value = null;

  final Object? value;

  /// `invalid`, `unavailable`, `conflict` and so on, as the plugin's outcomes.
  final String? status, code;
  final String message;
}

/// The host's side of an ask. Without an answer the run waits until the host
/// sets one.
final class BehaviorCall {
  BehaviorCall({this.answer, this.ticks = 0, this.onDrop});

  BehaviorAnswer? answer;

  /// How long a ready answer takes beyond the tick every answer takes.
  final int ticks;

  /// Called when the run ends before the answer came.
  final void Function()? onDrop;
}

/// What a run went through, in the words of the plugin's trace.
enum BehaviorEvent {
  waitUntil('wait-until'),
  set('set'),
  conditionResult('condition-result'),
  breaks('break'),
  continues('continue'),
  returns('return'),
  call('call'),
  parallelStart('parallel-start'),
  parallelJoined('parallel-joined'),
  invoking('invoking'),
  actionComplete('action-complete'),
  diagnostic('diagnostic'),

  /// Told by the editor only.
  pass(null),
  noPass(null),
  result(null);

  const BehaviorEvent(this.word);

  final String? word;
}

final class BehaviorMoment {
  const BehaviorMoment({
    required this.run,
    required this.tick,
    required this.fiber,
    required this.path,
    required this.depth,
    required this.event,
    required this.node,
    this.detail,
    this.values = const <String, Object?>{},
    this.scope,
  });

  final BehaviorRun run;
  final int tick, fiber, depth;
  final String path;
  final BehaviorEvent event;
  final JsonMap node;
  final Object? detail;

  /// What the event is about, by name: `value`, `round`, `count`, `item`,
  /// `key`, `fibers`, `assigned`, `variable`.
  final Map<String, Object?> values;

  /// What an expression of the step read.
  final BehaviorEvalScope? scope;

  /// The line in the plugin's trace, or null when it has none.
  String? get trace => event.word == null ? null : '${event.word}${detail == null ? '' : ':$detail'}';
}

/// One run of a behavior's routine.
final class BehaviorRun {
  BehaviorRun({
    required this.id,
    required this.behavior,
    required this.routine,
    required this.subject,
    required this.context,
    required this.started,
    required this.limits,
  });

  final int id;
  final JsonMap behavior;
  final String routine;
  final BehaviorSubject subject;

  /// The starting event's values, read as `context.<key>`.
  final Map<String, Object?> context;
  final int started;

  /// The limits the run started with.
  final BehaviorLimits limits;

  BehaviorState state = BehaviorState.running;

  /// Why it ended, as the plugin's report says; [message] in words.
  String reason = 'running', message = '';

  /// The step that failed, how far in it is shown and its branch.
  String path = r'$';
  int depth = 0;
  int? fiber;
  int steps = 0;
  int? ended;

  /// The variables as the run left them.
  Map<String, Object?> variables = const <String, Object?>{};

  String get behaviorId => asString(behavior['id']) ?? '';
}

/// What a run needs from around it.
abstract base class BehaviorHost {
  const BehaviorHost();

  bool knows(String capability, {required bool condition}) => true;
  BehaviorHoles holes(String capability) => BehaviorHoles.raw;
  BehaviorCall call(BehaviorAsk ask);
  FactBook facts(BehaviorSubject subject, String behavior);

  /// Whether a key the event does not carry reads as '' instead of ending
  /// the run.
  bool get assumes => false;

  /// The last word on a condition written as an expression.
  bool settle(BehaviorRun run, String path, bool result, BehaviorEvalScope scope) => result;
  void told(BehaviorMoment moment) {}
  void ended(BehaviorRun run) {}
}
