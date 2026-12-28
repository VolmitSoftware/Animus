/// What the converter knows of an NPC, a script and a run.
part of 'denizen_converter.dart';

class _Npc {
  const _Npc(this.key, this.id, this.uuid, this.name, this.assignments, this.triggers, this.flags, this.problems);

  final String key;
  final String id;
  final String uuid;
  final String name;
  final List<String> assignments;
  final JObject triggers;
  final SplayTreeMap<String, String> flags;
  final List<String> problems;
}

class _Outcome {
  const _Outcome(this.file, this.line, this.container, this.kind, this.name, this.text, this.converted, this.reason);

  final String file;
  final int line;
  final String container;
  final String kind;
  final String name;
  final String text;
  final bool converted;
  final String reason;
}

class _Interact {
  const _Interact(this.container, this.slug, this.quest, this.steps, this.order, this.defaultIndex);

  final DenizenContainer container;
  final String slug;
  final String quest;
  final List<String> steps;
  final List<String> order;
  final int defaultIndex;

  /// Stage of a step by its name, ignoring case and the default marker.
  int? stage(String name) {
    final String wanted = _stepName(name);
    for (int index = 0; index < steps.length; index++) {
      if (_stepName(steps[index]) == wanted) return index;
    }
    return null;
  }
}

String _stepName(String name) => javaTrim(name.toLowerCase().replaceAll('*', ''));

/// One behavior document under construction: its routines, declared variables and counters for generated names.
class _Doc {
  _Doc(this.server);

  final bool server;
  final LinkedHashMap<String, JObject> routines = LinkedHashMap<String, JObject>();
  final SplayTreeMap<String, String> variables = SplayTreeMap<String, String>();
  int temporaries = 0;
  int loops = 0;

  /// The longest `cooldown` an interact script's steps set, in ticks: per player, and `global` for everyone.
  int playerCooldown = -1;
  int globalCooldown = -1;

  /// Sources (`file:line`) of guards and stops that did not convert; any one holds the behavior back from binding.
  final Set<String> held = <String>{};

  /// Definitions last given an NPC (`e`) or a list of NPCs (`N`), by lowercase name.
  final SplayTreeMap<String, String> kinds = SplayTreeMap<String, String>();
}

/// Where the commands being converted come from and what they may read.
class _Scope {
  _Scope(this.doc, this.calling, this.record, this.container, this.interact, this.step, this.definitions, this.loops, this.saves, this.context)
      : server = doc.server;

  _Scope._server(this.doc, this.calling, this.record, this.server, this.container, this.interact, this.step, this.definitions, this.loops, this.saves,
      this.context);

  _Scope.of(_Doc doc, bool record, DenizenContainer container, _Interact? interact, int step, Map<String, String> context)
      : this(doc, <String>{}, record, container, interact, step, SplayTreeMap<String, String>(), const <String>[], SplayTreeMap<String, String>(), context);

  final _Doc doc;
  final Set<String> calling;
  final bool record;
  final bool server;
  final DenizenContainer container;
  final _Interact? interact;
  final int step;

  /// Definitions a loop gives another meaning, such as `loop_index`, by lowercase name.
  final Map<String, String> definitions;

  /// The kinds of the enclosing loops, innermost last.
  final List<String> loops;

  /// `save:` names of converted runs and the variables holding their results.
  final Map<String, String> saves;

  /// Denizen context keys the trigger passes, and their Animus names.
  final Map<String, String> context;

  /// The `determine cancelled` line an event's `consume` or `cancel` condition was made from; set on that event's scope
  /// only.
  DenizenItem? cancel;

  /// Whether this scope is a world event the platform can cancel.
  bool cancellable = false;

  /// The scope of another script run from this one: same document, its own definitions, no loops and no event context.
  _Scope inContainer(DenizenContainer other) => _Scope._server(doc, calling, false, server, other, null, -1, SplayTreeMap<String, String>(), const <String>[],
      SplayTreeMap<String, String>(), const <String, String>{});

  _Scope loop(Map<String, String> inner, List<String> kinds) => _Scope._server(doc, calling, record, server, container, interact, step, inner, kinds, saves, context);

  /// The lines of an injected task, run in this scope's place with its definitions, loops and saves.
  _Scope injected(DenizenContainer task) => _Scope._server(doc, calling, record, server, task, interact, step, definitions, loops, saves, context);

  /// This scope as the routine of a task run for an NPC: it has an NPC, though its document is a server behavior.
  _Scope withNpc() => _Scope._server(doc, calling, record, false, container, interact, step, definitions, loops, saves, context);
}

/// The Animus flag or quest name for a Denizen flag: lowercase, sub-flag dots as dashes. Null when it cannot be one.
String? _flagName(String name) {
  final String lowered = name.toLowerCase();
  if (!_full('[a-z0-9_.]+', lowered)) return null;
  final String mapped = lowered.replaceAll('.', '-');
  return _name.hasMatch(mapped) ? mapped : null;
}

/// The area a literal `note` command names, if it is one.
_Note? _noteOf(DenizenCommand command) {
  if (command.name != 'note' || command.args.length != 2) return null;
  final DenizenArg area = command.args[0];
  final DenizenArg name = command.args[1];
  if (area.prefix.isNotEmpty || name.prefix != 'as') return null;
  final String lowered = name.value.toLowerCase();
  if (!_full('[a-z0-9][a-z0-9_-]{0,63}', lowered)) return null;
  return _note(lowered, area.value);
}

/// A variable name from a prefix and a Denizen name: lowercase, other characters as `_`, at most 64 characters.
String _variable(String prefix, String name) {
  final String text = prefix + name.toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), '_');
  return text.length > 64 ? text.substring(0, 64) : text;
}

/// The execution variable holding a Denizen definition.
String _definitionVariable(String name) => _variable('d_', name);

/// The definition names a task or procedure declares, in order: `definitions: a|b` or `a[description]|b`.
List<String> _definitionNames(DenizenContainer container) {
  final List<String> names = <String>[];
  final String? text = container.body.text('definitions');
  if (text == null || javaIsBlank(text)) return names;
  for (final String piece in text.split('|')) {
    final String name = piece.contains('[') ? piece.substring(0, piece.indexOf('[')) : piece;
    if (javaTrim(name).isNotEmpty) names.add(javaTrim(name).toLowerCase());
  }
  return names;
}

String _scopeOf(String target) => switch (target) { 'npc' => 'npc', 'server' => 'global', _ => 'player' };

DenizenSequence? _scriptOf(DenizenNode node) {
  if (node is DenizenSequence) return node;
  if (node is DenizenMapping) {
    final DenizenNode? script = node.get('script');
    if (script is DenizenSequence) return script;
  }
  return null;
}

bool _reserve(LinkedHashMap<String, JObject> routines, String routine) {
  if (routines.containsKey(routine)) return true;
  if (routines.length >= behaviorMaximumRoutines) return false;
  routines[routine] = JObject();
  return true;
}

/// One step, or a sequence; more than 128 steps nest in sequences of at most 128.
JObject _sequence(List<JObject> steps) {
  if (steps.length == 1) return steps.first;
  List<JObject> current = steps;
  while (current.length > 128) {
    final List<JObject> grouped = <JObject>[];
    for (int index = 0; index < current.length; index += 128) {
      grouped.add(_plainSequence(current.sublist(index, index + 128 < current.length ? index + 128 : current.length)));
    }
    current = grouped;
  }
  return _plainSequence(current);
}

JObject _plainSequence(List<JObject> steps) {
  if (steps.length == 1) return steps.first;
  return JObject()
    ..addString('type', 'sequence')
    ..add('steps', JArray(<JElement>[...steps]));
}

/// A Bukkit sound name such as `ENTITY_VILLAGER_YES` becomes `minecraft:entity.villager.yes`: the first and last
/// underscores become dots and the middle words keep theirs. Names written as keys keep their key.
String? denizenSoundKey(String name, bool custom) {
  final String lowered = name.toLowerCase();
  final String key;
  if (lowered.contains(':')) {
    key = lowered;
  } else if (lowered.contains('.') || custom) {
    key = 'minecraft:$lowered';
  } else {
    final int first = lowered.indexOf('_');
    final int last = lowered.lastIndexOf('_');
    if (first < 0 || first == last) return null;
    key = 'minecraft:${lowered.substring(0, first)}.${lowered.substring(first + 1, last)}.${lowered.substring(last + 1)}';
  }
  return _full(r'[a-z0-9_.-]+:[a-z0-9_./-]+', key) ? key : null;
}

/// The staged flag document of one subject.
String _statePath(String scope, String? npc, String? player) {
  final StringBuffer path = StringBuffer(_stateRoot)
    ..write(scope)
    ..write('/');
  if (npc != null) path.write('$npc/');
  if (player != null) path.write('$player/');
  path.write('animus/flags/$_namespace.json');
  return path.toString();
}

/// The same document `BehaviorStateStore` writes for these values.
String _stateDocument(String path, SplayTreeMap<String, JObject> values) {
  final List<String> parts = path.substring(_stateRoot.length).split('/');
  final String scope = parts[0];
  final JObject root = JObject()
    ..addInt('schemaVersion', 1)
    ..addString('behavior', 'animus:${parts[parts.length - 2]}/$_namespace')
    ..addString('scope', scope);
  if (scope == 'npc' || scope == 'relationship') root.addString('npc', parts[1]);
  if (scope == 'player') root.addString('player', parts[1]);
  if (scope == 'relationship') root.addString('player', parts[2]);
  final JObject stored = JObject();
  for (final MapEntry<String, JObject> value in values.entries) {
    stored.add(value.key, value.value);
  }
  root.add('values', stored);
  return writeJson(root);
}

/// The `[item]` cells of a slot row; `[]` is an empty cell.
List<String>? _cells(String line) {
  final List<String> cells = <String>[];
  int depth = 0;
  final StringBuffer current = StringBuffer();
  final String trimmed = javaTrim(line);
  for (int index = 0; index < trimmed.length; index++) {
    final String at = trimmed[index];
    if (at == '[') {
      if (depth++ > 0) current.write(at);
      continue;
    }
    if (at == ']') {
      if (depth == 0) return null;
      if (--depth == 0) {
        cells.add(current.toString());
        current.clear();
      } else {
        current.write(at);
      }
      continue;
    }
    if (depth > 0) {
      current.write(at);
    } else if (at != ' ') {
      return null;
    }
  }
  return depth == 0 ? cells : null;
}
