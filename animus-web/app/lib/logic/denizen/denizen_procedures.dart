/// Tasks and procedures as routines.
part of 'denizen_converter.dart';

extension _Procedures on _Converter {
  bool partial(String document) {
    for (final _Outcome outcome in outcomes.values) {
      if (!outcome.converted && documentsOf(outcome).contains(document)) return true;
    }
    return false;
  }

  /// The behaviors an outcome's container makes; a world script makes one for server events and one for NPC events.
  List<String> documentsOf(_Outcome outcome) {
    final DenizenContainer? container = containers[outcome.container.toLowerCase()];
    if (container == null) return const <String>[];
    return switch (container.type) {
      'world' => <String>[behaviorId('world', container), behaviorId('world-npc', container)],
      'task' || 'assignment' || 'interact' || 'command' || 'book' => <String>[behaviorId(container.type, container)],
      _ => const <String>[],
    };
  }

  List<_Outcome> outcomesOf(DenizenContainer container) => <_Outcome>[
        for (final _Outcome outcome in outcomes.values)
          if (outcome.container.toLowerCase() == container.name.toLowerCase() && outcome.file == container.file) outcome,
      ];

  /// Records every key of a container outside [allowed] as kept, with a reason naming it.
  void otherKeys(DenizenContainer container, List<String> allowed, String what) {
    for (final DenizenEntry entry in container.body.entries) {
      final String key = entry.key.toLowerCase();
      if (allowed.contains(key)) continue;
      record(container, entry.line, 'event', key, entry.key, false, '$what setting $key has no Animus equivalent');
    }
  }

  // ---- Tasks and procedures ----

  void task(DenizenContainer container, SplayTreeMap<String, String> documents) {
    final DenizenNode? script = container.body.get('script');
    if (script is! DenizenSequence) {
      preserveContainer(container, 'task script without a script list');
      return;
    }
    final _Doc doc = _Doc(false);
    final _Scope scope = _Scope.of(doc, true, container, null, -1, const <String, String>{});
    scope.calling.add(routineFor(container, null));
    doc.routines['main'] = JObject();
    // Other lists in a task are paths that run with path:; each becomes a routine of the task's own behavior.
    for (final DenizenEntry entry in container.body.entries) {
      final String key = entry.key.toLowerCase();
      final DenizenNode path = entry.value;
      if (key == 'script' || path is! DenizenSequence) continue;
      final String routine = routineFor(container, key);
      if (!_reserve(doc.routines, routine)) {
        record(container, entry.line, 'event', 'task path', entry.key, false, 'more than 32 routines in one behavior');
        commands.preserveItems(scope, path.items, 0, 'inside a task path past the routine limit');
        continue;
      }
      scope.calling.add(routine);
      doc.routines[routine] = _sequence(commands.block(path.items, 0, scope));
      scope.calling.remove(routine);
    }
    doc.routines['main'] = _sequence(commands.block(script.items, 0, scope));
    final String empty = _sequence(<JObject>[]).toString();
    bool allEmpty = true;
    for (final JObject routine in doc.routines.values) {
      if (routine.toString() != empty) allEmpty = false;
    }
    if (allEmpty) return;
    document(behaviorId('task', container), doc, container, JArray(), documents);
  }

  String routineFor(DenizenContainer task, String? path) {
    final String routine = 'task-${slug(task.name)}${path == null ? '' : '-${path.toLowerCase().replaceAll(RegExp('[^a-z0-9_-]+'), '-')}'}';
    return routine.length > 64 ? routine.substring(0, 64) : routine;
  }

  /// A procedure's own lines are converted once to record what converts; its routine is made in each document that reads it.
  void procedureContainer(DenizenContainer container) {
    final DenizenNode? script = container.body.get('script');
    if (script is! DenizenSequence) {
      preserveContainer(container, 'procedure script without a script list');
      return;
    }
    final _Doc doc = _Doc(false);
    final _Scope scope = _Scope.of(doc, true, container, null, -1, const <String, String>{});
    scope.calling.add(procedureName(container));
    commands.block(script.items, 0, scope);
    otherKeys(container, <String>['type', 'script', 'definitions', 'debug'], 'procedure');
    if (outcomesOf(container).isEmpty) record(container, container.line, 'container', 'procedure', container.name, true, '');
  }

  /// Records the kind a procedure's determine returns; procedures that return different kinds return anything.
  void returned(DenizenContainer procedure, String kind) {
    final String routine = procedureName(procedure);
    final String? known = _returnKinds[routine];
    _returnKinds[routine] = known == null || known == kind ? kind : 'a';
  }

  String returnKind(String routine) {
    final String? kind = _returnKinds[routine];
    return kind == null || kind != 'e' && kind != 'N' ? 'a' : kind;
  }

  /// The behaviors an assignment's NPCs have: the assignment's own and its interact scripts'. Null when there is no such
  /// assignment.
  List<String>? assignmentBehaviors(String name) {
    final DenizenContainer? container = containers[name.toLowerCase()];
    if (container == null || container.type != 'assignment') return null;
    return <String>[behaviorId('assignment', container), for (final DenizenContainer listed in interactList(container)) behaviorId('interact', listed)];
  }

  String procedureName(DenizenContainer procedure) {
    final String routine = 'proc-${slug(procedure.name)}';
    return routine.length > 64 ? routine.substring(0, 64) : routine;
  }

  /// The routine of a procedure in the scope's document, made on first use. Its value comes back with `return`.
  _Result<String> procedureRoutine(DenizenContainer procedure, _Scope scope) {
    final String routine = procedureName(procedure);
    if (scope.calling.contains(routine)) return const _Result<String>.fail('recursive procedure calls have no Animus equivalent');
    if (scope.doc.routines.containsKey(routine)) return _Result<String>.ok(routine);
    final DenizenNode? script = procedure.body.get('script');
    if (script is! DenizenSequence) return _Result<String>.fail('procedure ${procedure.name} has no script list');
    if (!_reserve(scope.doc.routines, routine)) return const _Result<String>.fail('more than 32 routines in one behavior');
    scope.calling.add(routine);
    final List<JObject> steps = commands.block(script.items, 0, scope.inContainer(procedure));
    scope.calling.remove(routine);
    scope.doc.routines[routine] = _sequence(steps);
    return _Result<String>.ok(routine);
  }
}
