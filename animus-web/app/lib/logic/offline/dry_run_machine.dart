/// The plugin's engine with a pretended server around it.
part of 'dry_run.dart';

final class _Machine extends BehaviorHost {
  _Machine(this.behavior, this.inputs, {required this.plain, required this.names, required this.around});

  final JsonMap behavior;
  final DryRunInputs inputs;

  /// Simple's words (see [dryRun]).
  final bool plain;
  final DocumentNames names;
  final DryRunAround around;

  final BehaviorMemory memory = BehaviorMemory(now: sampleNow);
  late final math.Random _random = math.Random(inputs.seed);
  late final BehaviorEngine _engine = BehaviorEngine(this, memory: memory, random: _random);
  late final _SampleWorld _world = _SampleWorld(this);
  late final BuiltinSteps _steps = BuiltinSteps(memory: memory, random: _random, world: _world);

  /// The lines of each branch of the present run: a [DryRunStep], or a
  /// [_Split] where branches of their own begin.
  final Map<int, List<Object>> _lines = <int, List<Object>>{};
  List<StageEvent> _events = <StageEvent>[];
  int? _root;
  int _total = 0;

  /// A line did not fit any more.
  bool _over = false;

  bool get _server => behavior['server'] == true;

  DryRunRun run(DryRunStart start) {
    final int started = _engine.now;
    _lines.clear();
    _events = <StageEvent>[];
    _root = null;
    if (_over) return DryRunRun(start.label, const <DryRunStep>[], started: started, ended: started);
    final BehaviorRun run = _engine.start(
      behavior,
      (npc: _server ? '' : _sampleNpc, player: start.carriesPlayer ? _samplePlayer : null),
      routine: start.routine,
      context: start.context,
    );
    if (run.state == BehaviorState.failed) {
      final bool missing = run.reason == 'program-invalid';
      _add(0, DryRunStep(path: missing ? r'$.routines' : r'$.variables', tick: started, outcome: DryRunOutcome.problem, text: missing ? run.message : '${run.message} The server does not start the run.'));
    }
    while (run.state == BehaviorState.running && !_over) {
      memory.now = _millis(_engine.now + 1);
      _engine.tick();
    }
    _engine.cancel(run, 'dry-run-stopped');
    final List<DryRunStep> steps = _flat(_root);
    if (_over) steps.add(DryRunStep(path: steps.last.path, tick: _engine.now, outcome: DryRunOutcome.problem, text: 'Stopped after $dryRunStepLimit steps.'));
    return DryRunRun(start.label, steps, started: started, ended: _engine.now, events: _events);
  }

  static double _millis(int tick) => sampleNow + tick * 50;

  void _add(int fiber, Object line, {int count = 1}) {
    if (_over || _total + count > dryRunStepLimit) {
      _over = true;
      return;
    }
    _total += count;
    _root ??= fiber;
    (_lines[fiber] ??= <Object>[]).add(line);
  }

  List<DryRunStep> _flat(int? fiber) => <DryRunStep>[
    for (final Object line in _lines[fiber] ?? const <Object>[])
      if (line is DryRunStep)
        line
      else if (line is _Split)
        for (final (int at, int branch) in line.fibers.indexed) ...<DryRunStep>[line.head(at), ..._flat(branch)],
  ];

  // --- the host ----------------------------------------------------------------

  @override
  bool get assumes => true;

  @override
  BehaviorHoles holes(String capability) => BuiltinSteps.holes(capability);

  @override
  FactBook facts(BehaviorSubject subject, String behavior) => FactBook(
    player: subject.player,
    npc: subject.npc.isEmpty ? null : subject.npc,
    players: sampleBook.players,
    npcs: sampleBook.npcs,
    server: <String, Object?>{...sampleBook.server, 'tick': _engine.now.toDouble(), 'time_millis': memory.now},
    worlds: sampleBook.worlds,
    now: memory.now,
    anyName: sampleBook.anyName,
    playerFlags: memory.flagsOf('player', behavior),
    npcFlags: memory.flagsOf('npc', behavior),
    expiries: memory.flagExpiries(behavior, subject),
    playerExpiries: memory.playerExpiries(behavior),
  );

  /// What only a server knows is assumed as the sample facts have it, until
  /// the user says otherwise.
  @override
  bool settle(BehaviorRun run, String path, bool result, BehaviorEvalScope scope) => scope.factsRead.isEmpty ? result : inputs.assumptions[path] ?? result;

  @override
  void told(BehaviorMoment moment) {
    if (moment.event == BehaviorEvent.parallelStart) {
      final List<int> fibers = moment.values['fibers']! as List<int>;
      _add(moment.fiber, _Split(moment, fibers), count: fibers.length);
    } else if (_words(moment) case final DryRunStep step) {
      _add(moment.fiber, step);
    }
  }

  @override
  void ended(BehaviorRun run) {
    if (run.state == BehaviorState.completed || run.state == BehaviorState.cancelled) return;
    final String fails = run.reason.startsWith('arguments-invalid')
        ? 'The server fails the run here, unless rawTextBehaviors in its settings lists this behavior.'
        : 'The server fails the run here.';
    _add(
      run.fiber ?? _root ?? 0,
      DryRunStep(path: run.path, tick: run.ended!, outcome: DryRunOutcome.problem, depth: run.depth, text: '${run.message.isEmpty ? '${run.reason}.' : run.message} $fails'),
    );
  }

  @override
  BehaviorCall call(BehaviorAsk ask) {
    _world.assumed = null;
    _world.sample = null;
    if (!BuiltinSteps.knows(ask.capability, condition: ask.condition)) {
      final bool holds = !ask.condition || _world.holds(ask);
      _add(ask.fiber, ask.condition ? _checked(ask, result: holds) : _foreign(ask));
      return BehaviorCall(answer: ask.condition ? BehaviorAnswer.decided(holds) : const BehaviorAnswer.done());
    }
    final BuiltinOutcome done = _steps.run(ask);
    if (done.answer.value case final bool result) {
      _add(ask.fiber, _checked(ask, result: result));
    } else if (done.event != null || done.answer.code == null) {
      _add(ask.fiber, _done(ask, done.event));
    }
    if (done.event case final StageEvent event when !_over) {
      _events.add(event);
      _world.moved(event);
    }
    return BehaviorCall(answer: done.answer, ticks: done.ticks);
  }

  // --- what is left --------------------------------------------------------------

  /// Flags, quest stages and variables as they stand, as display lines.
  Map<String, Object?> stateLines() {
    final String id = asString(behavior['id']) ?? '';
    final Map<String, Object?> lines = <String, Object?>{};
    void owned(String kind, String owner) {
      for (final String key in memory.values.keys) {
        if (!key.startsWith('$owner/') || memory.read(key) == null) continue;
        final List<String> parts = key.substring(owner.length + 1).split('/');
        lines['$kind ${parts.last} (${_whose(parts.first)})'] = memory.read(key);
      }
    }

    owned('flag', BehaviorMemory.flags(id));
    owned('quest', BehaviorMemory.quests(id));
    for (final MapEntry<String, Object?> variable in asMap(behavior['variables']).entries) {
      final String? scope = asString(asMap(variable.value)['scope']);
      if (scope == null || scope == 'execution') continue;
      lines['variable ${variable.key} ($scope)'] = memory.read(BehaviorMemory.key(id, scope, variable.key, (npc: _server ? '' : _sampleNpc, player: _samplePlayer))) ?? asMap(variable.value)['initial'];
    }
    return lines;
  }

  /// `relationship`, or `npc` with the id of another one than the sample.
  static String _whose(String subject) {
    if (subject == 'global') return subject;
    if (subject.contains('+')) return 'relationship';
    final (String kind, String id) = (subject.substring(0, subject.indexOf(':')), subject.substring(subject.indexOf(':') + 1));
    return id.isEmpty || id == _samplePlayer || id == _sampleNpc ? kind : '$kind $id';
  }
}

/// Where a run goes on in several branches at once.
final class _Split {
  const _Split(this.at, this.fibers);

  final BehaviorMoment at;
  final List<int> fibers;

  DryRunStep head(int index) =>
      DryRunStep(path: at.path, tick: at.tick, outcome: DryRunOutcome.previewed, depth: at.depth, text: 'Branch ${index + 1} of ${fibers.length}, at the same time as the others.');
}

/// Answers for a server as the user assumes them, else as the sample player
/// and NPC have it.
final class _SampleWorld extends BuiltinWorld {
  _SampleWorld(this.machine) : _at = machine.around.npc;

  final _Machine machine;

  /// Where the NPC is, or null after a walk whose end is not known.
  List<double>? _at;

  /// What the present step assumed, and the result it was given.
  bool? assumed;
  JsonMap? sample;

  @override
  String playerName(String player) => samplePlayerName;

  @override
  ({List<double> at, double? yaw})? anchor(String npc, String name) {
    final Map<String, ({List<double> at, double? yaw})>? anchors = machine.around.anchors;
    return anchors == null ? (at: _at ?? const <double>[0, 64, 0], yaw: null) : anchors[name];
  }

  @override
  bool holds(BehaviorAsk ask) {
    if (!ask.condition) return true;
    return assumed = machine.inputs.assumptions[ask.path] ??
        (ask.capability != 'animus:npc-state' || npcStateHolds(ask.arguments, spawned: sampleFacts['npc.spawned']! as bool, health: sampleFacts['npc.health']! as double));
  }

  @override
  JsonMap result(BehaviorAsk ask, JsonMap usual) {
    if (ask.node['result'] is! String || !serverOnlyCapabilities.containsKey(ask.capability)) return usual;
    return sample = machine.inputs.samples[ask.path] ?? <String, Object?>{...usual, ...?_reads[ask.capability]};
  }

  /// What the sample player looks at.
  static const Map<String, JsonMap> _reads = <String, JsonMap>{
    'animus:ray-trace': <String, Object?>{'location': '2.00,64.00,5.00,world', 'block': 'minecraft:stone'},
    'animus:read-block': <String, Object?>{'block': 'minecraft:stone'},
  };

  @override
  ({int ticks, BehaviorAnswer? refused}) walk(BehaviorAsk ask, StageEvent event) {
    final JsonMap values = event.values;
    final Object? to = values['at'], route = values['route'], recording = values['recording'];
    final int? lasts = switch ((_at, to)) {
      (final List<double> from, final List<double> to) => (_distance(from, to) / (asDouble(values['speed']) ?? 2) * 20).ceil(),
      _ when route is String => machine.around.lasts?.call(DocumentKind.route, route),
      _ when recording is String => machine.around.lasts?.call(DocumentKind.recording, recording),
      _ => null,
    };
    return (ticks: lasts ?? DryRunAround.unknownWalk, refused: null);
  }

  static double _distance(List<double> from, List<double> to) => math.sqrt(<double>[for (int axis = 0; axis < 3; axis++) math.pow(to[axis] - from[axis], 2).toDouble()].reduce((double sum, double part) => sum + part));

  void moved(StageEvent event) {
    final bool moves = event.kind == 'navigate' || event.kind == 'play-recording' || event.kind == 'resume-patrol' || event.kind == 'teleport' && event.values['target'] == 'npc';
    if (moves) _at = event.values['at'] as List<double>?;
  }
}
