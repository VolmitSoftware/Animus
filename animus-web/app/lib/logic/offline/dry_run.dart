/// A behavior dry run in the browser: runs a routine on the plugin's own rules
/// (`BehaviorEngine`, `BuiltinSteps`) and tells what the NPC would say, ask,
/// walk to and change, without a server. Flags, quest stages and variables
/// live in the run's own memory. Conditions only a server can answer
/// (permissions, health, who is near, facts read by an expression) use an
/// assumption the user can flip, and actions that reach the server (commands,
/// combat, building, items, shop trades and money) are listed as not run.
/// Answers to a prompt start the `dialogue_choice` trigger that matches them,
/// as a new run.
///
/// The run is a pure function of the behavior and the inputs (the start
/// trigger, each answer picked, each assumption), so changing an input
/// replays the whole session from the start.
library;

import 'dart:math' as math;

import '../../model/animus_document.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart' show plainName;
import '../gui/gui_json.dart';
import '../inspect/behavior_eval.dart';
import '../inspect/behavior_facts.dart';
import '../inspect/behavior_summary.dart';
import '../inspect/behavior_words.dart' show damageClause, soundName;
import '../inspect/goods_words.dart';
import '../inspect/named_ids.dart' show particleName;
import '../inspect/server_behaviors.dart';
import '../item_ids.dart';
import '../minecraft_ids.dart';
import '../plural.dart';
import '../words.dart';
import 'behavior_engine.dart';
import 'behavior_memory.dart';
import 'behavior_run.dart';
import 'builtin_steps.dart';
import 'stage_event.dart';

part 'dry_run_machine.dart';
part 'dry_run_starts.dart';
part 'dry_run_steps.dart';

enum DryRunOutcome {
  /// Shown in the dry run: speech, prompts, movement, waits, state changes.
  previewed,

  /// A condition decided by an assumption, not by a server.
  assumed,

  /// Needs the server; nothing happened.
  serverOnly,

  /// Stopped the run (an unknown routine, a loop limit, a refused step).
  problem,
}

class DryRunOption {
  const DryRunOption(this.id, this.text);

  final String id;
  final String text;
}

class DryRunStep {
  const DryRunStep({
    required this.path,
    required this.outcome,
    required this.text,
    this.tick = 0,
    this.depth = 0,
    this.speech,
    this.prompt,
    this.options = const <DryRunOption>[],
    this.dialogue,
    this.assumption,
    this.animation,
    this.target,
    this.sample,
  });

  /// Where the node is in the behavior, as `$.routines.main.steps[1]`.
  final String path;
  final DryRunOutcome outcome;

  /// One plain line about what happens.
  final String text;

  /// When it happens, counted from the start of the session.
  final int tick;
  final int depth;

  /// For `animus:say` and player messages: the line, with its colour codes.
  final String? speech;

  /// For `animus:choices`: the prompt, its options and its dialogue id.
  final String? prompt;
  final List<DryRunOption> options;
  final String? dialogue;

  /// For an assumed condition: the value used.
  final bool? assumption;

  /// For `animus:play-animation`: the animation id.
  final String? animation;

  /// For `animus:navigate`: the point walked to, when it names one.
  final (double, double, double)? target;

  /// For a server read whose result a variable keeps (ray trace, read
  /// block, ...): the sample result the run used, which the user can change.
  final JsonMap? sample;
}

/// One run: what started it, every step it took and what players see of it.
class DryRunRun {
  const DryRunRun(this.title, this.steps, {this.started = 0, this.ended = 0, this.events = const <StageEvent>[]});

  final String title;

  /// In order, except that the branches of a parallel step stand one after
  /// another.
  final List<DryRunStep> steps;
  final int started, ended;

  /// By tick.
  final List<StageEvent> events;

  /// The prompts this run left open, in order.
  List<DryRunStep> get prompts => <DryRunStep>[for (final DryRunStep step in steps) if (step.dialogue != null) step];
}

/// A trigger a dry run can start from.
class DryRunStart {
  const DryRunStart(this.id, this.label, this.routine, {this.carriesPlayer = true, this.context = const <String, Object?>{}});

  /// The trigger id, or null for the entry routine itself.
  final String? id;
  final String label;
  final String routine;
  final bool carriesPlayer;

  /// Sample values of the event, read as `context.<key>`.
  final Map<String, Object?> context;
}

/// One thing the user did in a dry run: started a trigger, or answered the
/// open prompt.
sealed class DryRunEvent {
  const DryRunEvent();
}

class DryRunTrigger extends DryRunEvent {
  const DryRunTrigger(this.id);

  /// A trigger id, or null for the entry routine.
  final String? id;
}

class DryRunAnswer extends DryRunEvent {
  const DryRunAnswer(this.dialogue, this.option);

  final String dialogue;
  final String option;
}

/// What the user decided: the triggers and answers in order, and each
/// assumption by node path. State carries from one run to the next, so a
/// second click sees the flags the first one set.
class DryRunInputs {
  const DryRunInputs({this.events = const <DryRunEvent>[], this.assumptions = const <String, bool>{}, this.samples = const <String, JsonMap>{}, this.seed = 7});

  /// Starts with one trigger (null: the entry routine).
  DryRunInputs.start(String? trigger) : this(events: <DryRunEvent>[DryRunTrigger(trigger)]);

  final List<DryRunEvent> events;
  final Map<String, bool> assumptions;

  /// Results the user wrote for server reads, by node path.
  final Map<String, JsonMap> samples;

  /// Decides every random choice, so a replay makes the same ones.
  final int seed;

  DryRunInputs _with({List<DryRunEvent>? events, Map<String, bool>? assumptions, Map<String, JsonMap>? samples, int? seed}) =>
      DryRunInputs(events: events ?? this.events, assumptions: assumptions ?? this.assumptions, samples: samples ?? this.samples, seed: seed ?? this.seed);

  DryRunInputs withTrigger(String? id) => _with(events: <DryRunEvent>[...events, DryRunTrigger(id)]);
  DryRunInputs withAnswer(String dialogue, String option) => _with(events: <DryRunEvent>[...events, DryRunAnswer(dialogue, option)]);
  DryRunInputs withAssumption(String path, bool value) => _with(assumptions: <String, bool>{...assumptions, path: value});
  DryRunInputs withSample(String path, JsonMap result) => _with(samples: <String, JsonMap>{...samples, path: result});
  DryRunInputs withSeed(int seed) => _with(seed: seed);

  /// The inputs without the last event, for stepping back.
  DryRunInputs withoutLast() => _with(events: events.isEmpty ? events : events.sublist(0, events.length - 1));
}

/// What the editor knows of the place a behavior runs in. Without it a walk
/// takes [unknownWalk] ticks.
class DryRunAround {
  const DryRunAround({this.npc, this.anchors, this.lasts});

  static const int unknownWalk = 40;

  /// Where the NPC stands, `[x, y, z]`.
  final List<double>? npc;

  /// Its anchors; null when they are not known, and then every name counts.
  final Map<String, ({List<double> at, double? yaw})>? anchors;

  /// How many ticks a route or a recording takes from start to end; null when
  /// it cannot be told.
  final int? Function(DocumentKind kind, String id)? lasts;
}

class DryRunSession {
  const DryRunSession(this.runs, this.state, this.unanswered);

  final List<DryRunRun> runs;

  /// Flags, quest stages and variables after the last run, as display lines.
  final Map<String, Object?> state;

  /// The last prompt nobody has answered yet, or null.
  final DryRunStep? unanswered;

  /// What players see of all runs, by tick.
  List<StageEvent> get events => <StageEvent>[for (final DryRunRun run in runs) ...run.events];

  List<DryRunStep> get serverOnly => <DryRunStep>[
        for (final DryRunRun run in runs)
          for (final DryRunStep step in run.steps)
            if (step.outcome == DryRunOutcome.serverOnly) step,
      ];
}

/// The most steps one session records, so a long repeat cannot fill the page.
const int dryRunStepLimit = 400;

/// The one note the Test of [behavior] needs: a server behavior runs only
/// once the server list names it. Null otherwise.
String? testPaneNote(AnimusDocument behavior, List<AnimusDocument> workspace) =>
    asMap(behavior.json)['server'] == true && !listedServerBehaviors(workspace).contains(behavior.id) ? 'Not running on the server yet' : null;

/// Runs [inputs] against [behavior] from the start. An answer that does not
/// match the open prompt is ignored. [plain] words the steps for Simple:
/// flags by whose they are, items and documents by name ([names]), branches as
/// Yes and No; otherwise the engine's own words.
DryRunSession dryRun(JsonMap behavior, DryRunInputs inputs, {bool plain = false, DocumentNames names = idDocumentName, DryRunAround around = const DryRunAround()}) {
  final _Machine machine = _Machine(behavior, inputs, plain: plain, names: names, around: around);
  final List<DryRunStart> starts = dryRunStarts(behavior);
  final List<DryRunRun> runs = <DryRunRun>[];
  DryRunStep? open;
  for (final DryRunEvent event in inputs.events) {
    switch (event) {
      case DryRunTrigger(:final String? id):
        runs.add(machine.run(starts.firstWhere((DryRunStart candidate) => candidate.id == id, orElse: () => starts.last)));
      case DryRunAnswer(:final String dialogue, :final String option):
        final DryRunStep? prompt = open;
        if (prompt == null || prompt.dialogue != dialogue) continue;
        final JsonMap? trigger = _answerTrigger(behavior, dialogue, option);
        final String answer = prompt.options.firstWhere((DryRunOption candidate) => candidate.id == option, orElse: () => DryRunOption(option, option)).text;
        final int now = runs.last.ended;
        runs.add(
          trigger == null
              ? DryRunRun(
                  'Answer "$answer"',
                  <DryRunStep>[DryRunStep(path: r'$.triggers', tick: now, outcome: DryRunOutcome.problem, text: 'No trigger answers "$answer", so nothing runs.')],
                  started: now,
                  ended: now,
                )
              : machine.run(
                  DryRunStart(asString(trigger['id']), 'Answer "$answer" (${asString(trigger['id']) ?? 'trigger'})', asString(trigger['routine']) ?? asString(behavior['entry']) ?? 'main'),
                ),
        );
    }
    open = runs.isEmpty || runs.last.prompts.isEmpty ? null : runs.last.prompts.last;
  }
  return DryRunSession(runs, machine.stateLines(), open);
}

JsonMap? _answerTrigger(JsonMap behavior, String dialogue, String option) {
  for (final Object? raw in asList(behavior['triggers'])) {
    final JsonMap trigger = asMap(raw);
    if (trigger['event'] == 'dialogue_choice' && trigger['dialogue'] == dialogue && trigger['choice'] == option) return trigger;
  }
  return null;
}
