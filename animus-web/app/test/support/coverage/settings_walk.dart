/// Finds the settings of a schema that change nothing a person can see or try.
library;

import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/json_schema.dart';

/// One kind of document with all that shows its settings.
final class SeenKind {
  const SeenKind(
    this.name, {
    required this.schema,
    required this.schemas,
    required this.examples,
    required this.print,
    this.samples = const <String, List<Object?>>{},
    this.unseen = const <String, String>{},
    this.same = const <String, String>{},
    this.refuses,
    this.within = const <JsonMap, Set<String>>{},
  });

  final String name;

  /// The file of the schema in [schemas].
  final String schema;
  final Map<String, JsonMap> schemas;

  /// Valid documents that have each block of the schema at least once.
  final List<JsonMap> examples;

  /// What a person sees of a document, and what happens when they try it.
  final String Function(JsonMap document) print;

  /// Values for settings whose schema does not tell which ones there are. `*`
  /// stands for any characters.
  final Map<String, List<Object?>> samples;

  /// The settings that nothing shows, each with the reason. `*` stands for any
  /// characters.
  final Map<String, String> unseen;

  /// Settings that many blocks have alike, with the one name they count under.
  /// The first that fits is taken; `*` stands for any characters.
  final Map<String, String> same;

  /// Why the server does not take what the schema lets through.
  final List<String> Function(JsonMap document)? refuses;

  /// The settings to change of an example that is there for these only.
  final Map<JsonMap, Set<String>> within;
}

/// What became of the settings of a [SeenKind].
typedef SettingsSeen = ({Set<String> seen, Map<String, String> missing, Set<String> stale});

/// Changes every setting of [kind] and compares the prints. `missing` says why
/// a setting is not seen, `stale` are entries of the short list that nothing
/// needs.
SettingsSeen walkSettings(SeenKind kind) {
  final _Walk walk = _Walk(kind)..run();
  final Map<String, RegExp> listed = <String, RegExp>{for (final String each in kind.unseen.keys) each: _glob(each)};
  final Set<String> used = <String>{};
  final Map<String, String> missing = <String, String>{};
  for (final MapEntry<String, String> each in walk.open.entries) {
    final Iterable<String> by = listed.entries
        .where((MapEntry<String, RegExp> entry) => entry.value.hasMatch(each.key))
        .map((MapEntry<String, RegExp> entry) => entry.key);
    by.isEmpty ? missing[each.key] = each.value : used.addAll(by);
  }
  return (seen: walk.seen, missing: missing, stale: kind.unseen.keys.toSet().difference(used));
}

RegExp _glob(String pattern) => RegExp('^${pattern.split('*').map(RegExp.escape).join('.*')}\$');

typedef _Owned = ({String owner, JsonMap schema});

final class _Walk {
  _Walk(this.kind) {
    kind.schemas.forEach(_registry.register);
  }

  final SeenKind kind;
  final SchemaRegistry _registry = SchemaRegistry();
  final Set<String> seen = <String>{};

  /// Settings that nothing has shown yet, with the last reason.
  final Map<String, String> open = <String, String>{};

  late JsonMap _document;
  Set<String>? _within;
  late String _print;
  String _file = '';

  void run() {
    final List<String> wrong = <String>[
      for (final (int at, JsonMap example) in kind.examples.indexed)
        for (final String problem in _problems(example).take(3)) '$at: $problem',
    ];
    if (wrong.isNotEmpty) throw StateError('Examples of ${kind.name} are not valid:\n${wrong.join('\n')}');
    for (final JsonMap example in kind.examples) {
      _document = example;
      _within = kind.within[example];
      _print = kind.print(example);
      _file = kind.schema;
      _visit(kind.schemas[kind.schema], kind.name, example, const <JsonStep>[]);
    }
  }

  // --- the schema ----------------------------------------------------------------

  /// Follows references, and names the block after the last one.
  ({String owner, Object? schema, String file}) _resolve(Object? schema, String owner) {
    String file = _file;
    Object? now = schema;
    String name = owner;
    while (now is JsonMap && now[r'$ref'] is String) {
      final String ref = now[r'$ref']! as String;
      final int hash = ref.indexOf('#');
      if (hash > 0) file = kind.schemas.entries.firstWhere((MapEntry<String, JsonMap> each) => each.value[r'$id'] == ref.substring(0, hash)).key;
      final List<String> steps = ref.substring(hash + 1).split('/').skip(1).toList();
      now = steps.fold<Object?>(kind.schemas[file], (Object? at, String step) => asMap(at)[step]);
      name = steps.last;
    }
    return (owner: name, schema: now, file: file);
  }

  /// The parts of [schema] that count for [node].
  List<_Owned> _parts(Object? schema, String owner, Object? node) {
    final ({String owner, Object? schema, String file}) at = _resolve(schema, owner);
    if (at.schema is! JsonMap) return const <_Owned>[];
    final String before = _file;
    _file = at.file;
    final JsonMap here = at.schema! as JsonMap;
    final List<_Owned> parts = <_Owned>[(owner: at.owner, schema: here)];
    for (final Object? each in asList(here['allOf'])) {
      parts.addAll(_parts(each, at.owner, node));
    }
    if (here['if'] case final JsonMap condition) {
      final Object? then = here[_holds(condition, node) ? 'then' : 'else'];
      if (then != null) parts.addAll(_parts(then, _partOf(condition, at.owner), node));
    }
    for (final Object? each in <Object?>[...asList(here['oneOf']), ...asList(here['anyOf'])]) {
      if (_holds(each, node)) parts.addAll(_parts(each, at.owner, node));
    }
    _file = before;
    return parts;
  }

  /// What the part of [owner] behind [condition] is called: by the one value
  /// that it asks for.
  static String _partOf(JsonMap condition, String owner) {
    final JsonMap asked = asMap(condition['properties']);
    String? value(String key) => asString(asMap(asked[key])['const']);
    if (value('type') ?? value('event') case final String type) return '$owner $type';
    return switch (value('capability')) {
      final String capability => capability.split(':').last,
      null => owner,
    };
  }

  /// Whether [node] fits a condition that only asks for one value, which most
  /// do; null for another condition.
  static bool? _asksOne(JsonMap schema, Object? node) {
    if (node is! JsonMap || !schema.keys.every(const <String>{'properties', 'required'}.contains)) return null;
    final JsonMap asked = asMap(schema['properties']);
    if (asked.length != 1 || asMap(asked.values.first).length != 1 || asMap(asked.values.first)['const'] is! String) return null;
    final bool there = node.containsKey(asked.keys.first);
    return there ? node[asked.keys.first] == asMap(asked.values.first)['const'] : !asList(schema['required']).contains(asked.keys.first);
  }

  bool _holds(Object? schema, Object? node) {
    final ({String owner, Object? schema, String file}) at = _resolve(schema, '');
    if (at.schema is! JsonMap) return at.schema != false;
    if (_asksOne(at.schema! as JsonMap, node) case final bool fits) return fits;
    final SchemaRegistry registry = SchemaRegistry();
    kind.schemas.forEach(registry.register);
    registry.register('part', <String, Object?>{...at.schema! as JsonMap, r'$defs': kind.schemas[at.file]![r'$defs'] ?? const <String, Object?>{}});
    return registry.validate('part', node).isEmpty;
  }

  // --- the document --------------------------------------------------------------

  void _visit(Object? schema, String owner, Object? node, List<JsonStep> path) {
    final List<_Owned> parts = _parts(schema, owner, node);
    if (node is JsonMap) {
      _object(parts, node, path);
    } else if (node is List<Object?>) {
      for (final _Owned part in parts) {
        final Object? items = part.schema['items'];
        if (items == null) continue;
        for (final (int at, Object? each) in node.indexed) {
          _visit(items, '${part.owner}[]', each, <JsonStep>[...path, at]);
        }
      }
    }
  }

  void _object(List<_Owned> parts, JsonMap node, List<JsonStep> path) {
    final Map<String, _Owned> properties = <String, _Owned>{};
    final Map<String, String> owners = <String, String>{};
    final Set<String> required = <String>{};
    Set<String>? allowed;
    void only(Iterable<String> names) => allowed = allowed == null ? names.toSet() : allowed!.intersection(names.toSet());
    for (final _Owned part in parts) {
      required.addAll(asList(part.schema['required']).whereType<String>());
      if (asMap(part.schema['propertyNames'])['enum'] case final List<Object?> names) {
        only(names.whereType<String>());
        for (final String name in names.whereType<String>()) {
          properties[name] ??= (owner: part.owner, schema: const <String, Object?>{});
        }
      }
      final JsonMap own = asMap(part.schema['properties']);
      if (part.schema['additionalProperties'] == false) only(own.keys);
      own.forEach((String name, Object? each) {
        if (each == false) return;
        final bool typed = each is JsonMap && each.keys.any((String key) => key != 'description');
        final bool bare = _saysLittle(properties[name]?.schema);
        if (bare) properties[name] = (owner: part.owner, schema: typed ? each : const <String, Object?>{});
        owners[name] ??= part.owner;
      });
    }
    for (final MapEntry<String, _Owned> each in properties.entries) {
      if (allowed != null && !allowed!.contains(each.key)) continue;
      if (path.isEmpty && !(_within?.contains(each.key) ?? true)) continue;
      final List<JsonStep> at = <JsonStep>[...path, each.key];
      final String setting = _nameOf('${each.value.owner}.${each.key}');
      _try(setting, each.value.schema, node[each.key], at, required: required.contains(each.key), has: node.containsKey(each.key));
      if (node.containsKey(each.key)) _visit(each.value.schema, setting, node[each.key], at);
    }
    for (final _Owned part in parts) {
      if (part.schema['additionalProperties'] case final JsonMap more) {
        for (final MapEntry<String, Object?> each in node.entries) {
          if (!properties.containsKey(each.key)) _visit(more, '${part.owner}.*', each.value, <JsonStep>[...path, each.key]);
        }
      }
    }
  }

  /// A part may say more about a block that another only calls an object.
  static bool _saysLittle(JsonMap? schema) =>
      schema == null || schema.entries.every((MapEntry<String, Object?> each) => each.key == 'description' || each.key == 'type' && each.value == 'object');

  late final List<(RegExp, String)> _same = <(RegExp, String)>[for (final MapEntry<String, String> each in kind.same.entries) (_glob(each.key), each.value)];

  late final List<(RegExp, List<Object?>)> _samples = <(RegExp, List<Object?>)>[
    for (final MapEntry<String, List<Object?>> each in kind.samples.entries) (_glob(each.key), each.value),
  ];

  Iterable<Object?> _samplesOf(String setting) =>
      _samples.where(((RegExp, List<Object?>) each) => each.$1.hasMatch(setting)).expand(((RegExp, List<Object?>) each) => each.$2);

  String _nameOf(String own) => _same.where(((RegExp, String) each) => each.$1.hasMatch(own)).firstOrNull?.$2 ?? own;

  // --- the changes ---------------------------------------------------------------

  static Object? _copy(Object? json) => jsonDecode(jsonEncode(json));

  /// The print of the document with [value] at [path], or null when it is not
  /// a valid one. Without [has] the setting goes away.
  String? _with(List<JsonStep> path, Object? value, {bool has = true}) {
    final JsonMap changed = _copy(_document)! as JsonMap;
    Object? at = changed;
    for (final JsonStep step in path.take(path.length - 1)) {
      at = step is int ? (at! as List<Object?>)[step] : (at! as JsonMap)[step];
    }
    final JsonMap holder = at! as JsonMap;
    final String name = path.last as String;
    has ? holder[name] = value : holder.remove(name);
    return _printOf(changed);
  }

  List<String> _problems(JsonMap json) => <String>[
    for (final SchemaError error in _registry.validate(kind.schema, json)) '$error',
    ...?kind.refuses?.call(json),
  ];

  String? _printOf(JsonMap changed) => _problems(changed).isNotEmpty ? null : kind.print(changed);

  void _found(String setting) {
    seen.add(setting);
    open.remove(setting);
  }

  void _missed(String setting, String why) {
    if (!seen.contains(setting)) open[setting] = why;
  }

  void _try(String setting, JsonMap schema, Object? value, List<JsonStep> path, {required bool required, required bool has}) {
    final ({String owner, Object? schema, String file}) at = _resolve(schema, setting);
    final JsonMap own = asMap(at.schema);
    if (own.containsKey('const')) return;
    if (_choices(own) case final List<Object?> values when values.length > 1) return _values(setting, values, path);
    if (seen.contains(setting)) return;
    bool tried = false;
    for (final Object? other in <Object?>[..._samplesOf(setting), ..._others(own, value)]) {
      if (jsonEncode(other) == jsonEncode(value)) continue;
      final String? print = _with(path, other);
      if (print == null) continue;
      tried = true;
      if (print != _print) return _found(setting);
    }
    if (has && !required) {
      final String? print = _with(path, null, has: false);
      if (print != null) {
        tried = true;
        if (print != _print) return _found(setting);
      }
    }
    // A block is judged by what is in it, and a switch that cannot be turned by
    // what holds it.
    if (value is JsonMap && value.isNotEmpty && _named(own) || !tried && (value is JsonMap || value is List<Object?>)) return _found(setting);
    if (!tried && value is bool && _holderSeen(path)) return _found(setting);
    _missed(setting, tried ? 'changes nothing' : 'no valid value to try');
  }

  /// Whether [schema] says what is in a block.
  static bool _named(JsonMap schema) =>
      schema.keys.any(const <String>{'properties', 'allOf', 'anyOf', 'oneOf'}.contains) || schema['additionalProperties'] is JsonMap;

  /// The values that [schema] lets one pick from.
  List<Object?> _choices(JsonMap schema) {
    if (schema['enum'] case final List<Object?> values) return values;
    return <Object?>[
      for (final Object? each in asList(schema['anyOf']))
        if (asMap(_resolve(each, '').schema) case final JsonMap one) one.containsKey('const') ? one['const'] : _choices(one),
    ].expand((Object? each) => each is List<Object?> ? each : <Object?>[each]).toList();
  }

  /// The print without the block at [path], for one that stands in a list or
  /// under a name of its own.
  String? _without(List<JsonStep> path) {
    if (path.isEmpty) return null;
    final JsonMap changed = _copy(_document)! as JsonMap;
    Object? at = changed;
    for (final JsonStep step in path.take(path.length - 1)) {
      at = step is int ? (at! as List<Object?>)[step] : (at! as JsonMap)[step];
    }
    at is List<Object?> ? at.removeAt(path.last as int) : (at! as JsonMap).remove(path.last);
    return _printOf(changed);
  }

  /// Whether the smallest block around [path] that can go away shows something.
  bool _holderSeen(List<JsonStep> path) {
    for (int length = path.length - 1; length > 0; length--) {
      if (_without(path.sublist(0, length)) case final String print) return print != _print;
    }
    return false;
  }

  /// Each value of a choice has to show something of its own. Where only one of
  /// them fits, the block has to show something.
  void _values(String setting, List<Object?> values, List<JsonStep> path) {
    if (values.every((Object? value) => seen.contains('$setting=$value'))) return;
    final Map<Object?, String?> prints = <Object?, String?>{for (final Object? value in values) value: _with(path, value)};
    if (prints.values.nonNulls.length == 1) {
      final Object? only = values.firstWhere((Object? value) => prints[value] != null);
      final String? without = _without(path.sublist(0, path.length - 1));
      for (final Object? value in values) {
        if (value != only) _missed('$setting=$value', 'not valid here');
      }
      without == null || without != prints[only] ? _found('$setting=$only') : _missed('$setting=$only', 'changes nothing');
      return;
    }
    for (final Object? value in values) {
      final String name = '$setting=$value';
      final String? own = prints[value];
      if (own == null) {
        _missed(name, 'not valid here');
        continue;
      }
      final Object? same = values.where((Object? other) => other != value && prints[other] == own).firstOrNull;
      same == null && prints.values.whereType<String>().toSet().length > 1 ? _found(name) : _missed(name, 'looks like $same');
    }
  }

  List<Object?> _others(JsonMap schema, Object? value) {
    final Set<String> types = <String>{
      for (final JsonMap each in <JsonMap>[
        schema,
        ...<Object?>[...asList(schema['oneOf']), ...asList(schema['anyOf'])].map((Object? each) => asMap(_resolve(each, '').schema)),
      ])
        ...switch (each['type']) {
          final String one => <String>[one],
          final List<Object?> more => more.whereType<String>(),
          _ => const <String>[],
        },
    };
    // What the schema does not say, the example does.
    if (types.isEmpty) {
      types.addAll(switch (value) {
        final bool _ => const <String>['boolean'],
        final int _ => const <String>['integer'],
        final num _ => const <String>['number'],
        final String _ => const <String>['string'],
        _ => const <String>[],
      });
    }
    final List<Object?> others = <Object?>[];
    if (types.contains('boolean')) others.addAll(const <bool>[true, false]);
    if (types.contains('integer') || types.contains('number')) {
      final double low = asDouble(schema['minimum']) ?? asDouble(schema['exclusiveMinimum']) ?? -1e9,
          high = asDouble(schema['maximum']) ?? asDouble(schema['exclusiveMaximum']) ?? 1e9;
      final bool whole = !types.contains('number');
      final num? now = value is num ? value : null;
      for (final num each in <num>[
        if (now != null) ...<num>[now + 1, now * 2, now - 1, now / 2],
        1,
        3,
        .5,
        12,
        40,
        400,
      ]) {
        final bool fits = each >= low && each <= high && (!whole || each == each.roundToDouble());
        if (!fits) continue;
        others.add(whole ? each.round() : each);
      }
    }
    if (types.contains('string')) {
      others.addAll(<String>[
        if (value is String) ...<String>['${value}x', '$value 2'],
        'Something',
        'something',
      ]);
    }
    if (types.contains('object') && value == null) others.add(const <String, Object?>{'note': 'something'});
    if (value case final List<Object?> list when list.isNotEmpty) {
      others.add(list.sublist(0, list.length - 1));
      if (list.first is String) others.add(<Object?>['${list.first}x', ...list.skip(1)]);
      if (list.first is num) {
        for (int at = 0; at < list.length; at++) {
          others.add(<Object?>[for (final (int index, Object? each) in list.indexed) index == at ? (each! as num) + 1 : each]);
        }
      }
    }
    return others;
  }
}
