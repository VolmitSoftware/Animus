/// The files, the counts and the report.
part of 'denizen_converter.dart';

extension _Output on _Converter {
  // ---- Documents ----

  /// Writes the document when it fits the compiler's limits; otherwise records why the container is kept.
  bool document(String id, _Doc doc, DenizenContainer container, JArray triggers, SplayTreeMap<String, String> documents) {
    final JObject document = JObject()
      ..addInt('schemaVersion', 1)
      ..addInt('revision', 1)
      ..addString('id', id);
    if (doc.server) document.addBool('server', true);
    document.addString('entry', doc.routines.keys.first);
    if (doc.variables.isNotEmpty) {
      final JObject variables = JObject();
      for (final MapEntry<String, String> variable in doc.variables.entries) {
        final JObject declaration = JObject()..addString('type', variable.value);
        if (variable.value == 'integer') {
          declaration.addInt('initial', 0);
        } else {
          declaration.addString('initial', '');
        }
        variables.add(variable.key, declaration);
      }
      document.add('variables', variables);
    }
    final JObject body = JObject();
    for (final MapEntry<String, JObject> routine in doc.routines.entries) {
      body.add(routine.key, routine.value);
    }
    document.add('routines', body);
    if (triggers.isNotEmpty) document.add('triggers', triggers);
    final String text = writeJson(document);
    final String? problem = behaviorLimitProblem(document, text);
    if (problem != null) {
      issues.add('${container.name}: the converted behavior $problem; it is not generated');
      record(container, container.line, 'container', container.type, container.name, false, 'the converted behavior $problem');
      return false;
    }
    documents[id] = text;
    if (doc.held.isNotEmpty) {
      heldBehaviors[id] = doc;
    } else if (doc.server) {
      serverBehaviors.add(id);
    }
    return true;
  }

  // ---- Flag data ----

  /// Writes one subject's flags into staged state documents with their typed values and expiry, and returns how many
  /// were kept instead.
  int importFlags(String source, DenizenFlagValues values, String scope, String? npc, String? player,
      SplayTreeMap<String, SplayTreeMap<String, JObject>> state, SplayTreeMap<String, int> imported) {
    int kept = 0;
    for (final String problem in values.problems) {
      issues.add('$source: $problem');
    }
    for (final DenizenFlag flag in values.flags.values) {
      if (flag.name.startsWith('__interact_step.') && player != null) {
        kept += interactStep(source, flag, player, state, imported);
        continue;
      }
      String? reason;
      final String? name = _flagName(flag.name);
      DenizenTyped? typed;
      if (flag.name.startsWith('__')) {
        reason = "Denizen's own bookkeeping flag";
      } else if (name == null) {
        reason = 'the name cannot be an Animus flag name';
      } else if (flag.expires && flag.expiresAt == 0) {
        reason = 'the expiration time cannot be read';
      } else {
        typed = denizenTyped(flag.value);
        if (typed.reason.isNotEmpty) reason = typed.reason;
      }
      if (reason == null) {
        final SplayTreeMap<String, JObject> document = state.putIfAbsent(_statePath(scope, npc, player), () => SplayTreeMap<String, JObject>());
        if (document.length >= _maximumStateKeys && !document.containsKey(name)) {
          reason = 'more than 128 flags for one subject';
        } else {
          final JObject value = JObject()
            ..addString('type', typed!.type)
            ..add('value', typed.value);
          if (flag.expires) value.addInt('expires', flag.expiresAt);
          document[name!] = value;
        }
      }
      if (reason != null) {
        kept++;
        preserve(source, 0, '', 'flag', flag.name, '', reason);
      } else {
        imported[scope] = imported[scope]! + 1;
      }
    }
    return kept;
  }

  int interactStep(String source, DenizenFlag flag, String player, SplayTreeMap<String, SplayTreeMap<String, JObject>> state, SplayTreeMap<String, int> imported) {
    final String script = flag.name.substring('__interact_step.'.length);
    final _Interact? interact = interacts[script];
    String? reason;
    int? stage;
    if (interact == null) {
      reason = 'no interact script $script';
    } else if (flag.expires) {
      reason = 'a step with a duration has no Animus equivalent';
    } else {
      stage = interact.stage(flag.value);
      if (stage == null) reason = 'no step ${flag.value} in $script';
    }
    final List<_Npc> bound = interact == null ? <_Npc>[] : boundNpcs(interact.container);
    if (reason == null && bound.isEmpty) reason = 'no NPC is assigned $script';
    if (reason != null) {
      preserve(source, 0, '', 'flag', flag.name, '', reason);
      return 1;
    }
    for (final _Npc npc in bound) {
      final String path = '${_stateRoot}relationship/${npc.uuid}/$player/animus/quests/$_namespace.json';
      final SplayTreeMap<String, JObject> document = state.putIfAbsent(path, () => SplayTreeMap<String, JObject>());
      document[interact!.quest] = JObject()
        ..addString('type', 'integer')
        ..addInt('value', stage!);
      imported['relationship'] = imported['relationship']! + 1;
    }
    return 0;
  }

  // ---- Report counts ----

  JObject containerCounts() {
    final SplayTreeMap<String, List<int>> counts = SplayTreeMap<String, List<int>>();
    for (final DenizenContainer container in containers.values) {
      final List<int> count = counts.putIfAbsent(container.type, () => <int>[0, 0, 0, 0]);
      count[0]++;
      bool any = false;
      bool all = true;
      for (final _Outcome outcome in outcomesOf(container)) {
        if (outcome.converted) {
          any = true;
        } else {
          all = false;
        }
      }
      if (any && all) {
        count[1]++;
      } else if (any) {
        count[2]++;
      } else {
        count[3]++;
      }
    }
    final JObject result = JObject();
    for (final MapEntry<String, List<int>> count in counts.entries) {
      result.add(
          count.key,
          JObject()
            ..addInt('total', count.value[0])
            ..addInt('converted', count.value[1])
            ..addInt('partial', count.value[2])
            ..addInt('preserved', count.value[3]));
    }
    return result;
  }

  JObject counts(String kind, String yes, String no) {
    final SplayTreeMap<String, List<int>> counts = SplayTreeMap<String, List<int>>();
    for (final _Outcome outcome in outcomes.values) {
      if (outcome.kind != kind) continue;
      counts.putIfAbsent(outcome.name.isEmpty ? '(empty)' : outcome.name, () => <int>[0, 0])[outcome.converted ? 0 : 1]++;
    }
    final JObject result = JObject();
    for (final MapEntry<String, List<int>> count in counts.entries) {
      result.add(
          count.key,
          JObject()
            ..addInt(yes, count.value[0])
            ..addInt(no, count.value[1]));
    }
    return result;
  }

  JObject tagCounts() {
    final SplayTreeMap<String, List<int>> counts = SplayTreeMap<String, List<int>>();
    for (final _Outcome outcome in outcomes.values) {
      if (outcome.kind != 'command') continue;
      for (final DenizenTag tag in denizenTags(outcome.text)) {
        counts.putIfAbsent(tag.label, () => <int>[0, 0])[outcome.converted ? 0 : 1]++;
      }
    }
    final JObject result = JObject();
    for (final MapEntry<String, List<int>> count in counts.entries) {
      result.add(
          count.key,
          JObject()
            ..addInt('mapped', count.value[0])
            ..addInt('unmapped', count.value[1]));
    }
    return result;
  }
}
