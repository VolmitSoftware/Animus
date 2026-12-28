import 'dart:math' as math;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_facts.dart';
import 'package:animus_editor/logic/offline/behavior_engine.dart';
import 'package:animus_editor/logic/offline/behavior_memory.dart';
import 'package:animus_editor/logic/offline/behavior_run.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

const String _guide = '00000000-0000-4000-9000-000000000001';
const int _traced = 48;

final class _Host extends BehaviorHost {
  _Host(this.settings);

  final JsonMap settings;
  late final BehaviorEngine engine;
  final List<JsonMap> calls = <JsonMap>[];
  final Map<int, List<String>> traces = <int, List<String>>{};
  final Map<String, int> _asked = <String, int>{};

  @override
  bool knows(String capability, {required bool condition}) => !asList(settings['missing']).contains(capability);

  @override
  BehaviorHoles holes(String capability) => BehaviorHoles.values.byName(asString(asMap(settings['holes'])[capability]) ?? 'raw');

  @override
  FactBook facts(BehaviorSubject subject, String behavior) => FactBook(npc: subject.npc, player: subject.player);

  @override
  BehaviorCall call(BehaviorAsk ask) {
    calls.add(<String, Object?>{
      'tick': ask.tick,
      'capability': ask.capability,
      if (ask.arguments.isNotEmpty) 'arguments': ask.arguments,
      'player': ?ask.subject.player,
      if (ask.subject.npc != _guide) 'npc': ask.subject.npc,
    });
    final JsonList list = asList(asMap(settings['answers'])[ask.capability]);
    final int turn = _asked.update(ask.capability, (int before) => before + 1, ifAbsent: () => 0);
    final JsonMap answer = list.isEmpty ? const <String, Object?>{} : asMap(list[math.min(turn, list.length - 1)]);
    return BehaviorCall(
      onDrop: () => calls.add(<String, Object?>{'tick': engine.now, 'capability': ask.capability, 'dropped': true}),
      ticks: asInt(answer['ticks']) ?? 0,
      answer: switch (answer['refused']) {
        final String status => BehaviorAnswer.refused(status, asString(answer['code'])!, 'refused'),
        _ when ask.condition => BehaviorAnswer.decided(answer['result'] as bool? ?? true),
        _ => BehaviorAnswer.done(asMap(answer['result'])),
      },
    );
  }

  @override
  void told(BehaviorMoment moment) {
    final String? line = moment.trace;
    if (line != null) (traces[moment.run.id] ??= <String>[]).add('${moment.tick} ${moment.path.replaceAll(r'$.routines.', '')} $line');
  }
}

JsonMap _run(PreviewCase entry) {
  final _Host host = _Host(entry.input);
  final JsonMap limits = asMap(entry.input['limits']), stored = asMap(entry.input['stored']), stop = asMap(entry.input['stop']);
  const BehaviorLimits usual = BehaviorLimits();
  int limit(String name, int otherwise) => asInt(limits[name]) ?? otherwise;
  final BehaviorMemory memory = BehaviorMemory()..values.addAll(stored);
  final BehaviorEngine engine = BehaviorEngine(
    host,
    memory: memory,
    random: entry.draws,
    limits: BehaviorLimits(
      executions: limit('executions', usual.executions),
      fibers: limit('fibers', usual.fibers),
      inFlight: limit('inFlight', usual.inFlight),
      workPerTick: limit('workPerTick', usual.workPerTick),
      totalSteps: limit('totalSteps', usual.totalSteps),
      lifetimeTicks: limit('lifetimeTicks', usual.lifetimeTicks),
      callDepth: limit('callDepth', usual.callDepth),
    ),
  );
  host.engine = engine;
  final List<Object?> starts = entry.input['starts'] as List<Object?>? ?? const <Object?>[0];
  final List<BehaviorRun> runs = <BehaviorRun>[];
  final Set<int> refused = <int>{};
  while (engine.now <= 80000 && (runs.length < starts.length || engine.busy)) {
    while (runs.length < starts.length && asInt(starts[runs.length])! <= engine.now) {
      final BehaviorRun run = engine.start(asMap(entry.input['behavior']), (
        npc: _guide,
        player: asString(entry.input['player']),
      ), context: asMap(entry.input['context']));
      if (run.state != BehaviorState.running) refused.add(run.id);
      runs.add(run);
    }
    if (stop['tick'] == engine.now) engine.cancel(runs[asInt(stop['run'])!], asString(stop['reason'])!);
    engine.tick();
  }
  return <String, Object?>{
    'calls': host.calls,
    'ends': <Object?>[
      for (final BehaviorRun run in runs)
        if (refused.contains(run.id)) <String, Object?>{'refused': run.reason} else _end(run, host.traces[run.id] ?? const <String>[]),
    ],
    if (memory.values.isNotEmpty) 'stored': memory.values,
  };
}

JsonMap _end(BehaviorRun run, List<String> trace) => <String, Object?>{
  'tick': run.ended,
  'state': javaConstant(run.state.name),
  'reason': run.reason,
  'steps': run.steps,
  if (run.variables.isNotEmpty) 'variables': run.variables,
  'trace': trace.sublist(math.max(0, trace.length - _traced)),
};

void main() {
  test('should run every step at the tick the plugin does', () => comparePreview('behavior-run', _run));
}
