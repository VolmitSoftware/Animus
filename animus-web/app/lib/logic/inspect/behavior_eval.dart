/// Evaluates behavior expressions and templates in the browser for the dry
/// run, with the behavior functions of the Java `BehaviorExpression` library
/// on top of the Gloss standard functions. What only a server knows comes
/// from a [FactBook], and every fact read is recorded so the dry run can say
/// it assumed it. Randomness is seeded, so a replayed session takes the same
/// branches.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../gui/gui_expr.dart';
import '../gui/gui_expr_functions.dart';
import '../gui/gui_json.dart';
import 'behavior_facts.dart';
import 'behavior_language.dart';

part 'behavior_functions.dart';

/// An evaluation that could not produce a value; the run fails there.
class BehaviorEvalFailure implements Exception {
  const BehaviorEvalFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The most steps one expression takes and the longest text it may build.
const int behaviorMaxSteps = 4096, behaviorMaxText = 65536;

/// The largest whole number a double carries exactly.
const double _safeWhole = 9007199254740992;

/// The most items of a list or map, characters of a map key, lists and maps
/// inside each other, and bytes of a value.
const int behaviorMaxItems = 256, behaviorMaxKeyLength = 256, behaviorMaxNesting = 8, behaviorMaxValueBytes = 4096;

/// What one evaluation reads: variables, flags, quest stages and the
/// starting event's context.
class BehaviorEvalScope implements PExprScope {
  BehaviorEvalScope({
    required this.read,
    required this.flag,
    required this.quest,
    required this.random,
    this.context = const <String, Object?>{},
    this.server = false,
    this.assumes = false,
    FactBook? facts,
  }) : facts = facts ?? sampleBook;

  /// The JSON value of a declared variable, or null when it is not declared.
  final Object? Function(String name) read;

  /// A flag's JSON value, or null when unset.
  final Object? Function(String scope, String name) flag;
  final int Function(String scope, String name) quest;
  final math.Random random;
  final Map<String, Object?> context;
  final bool server;

  /// Whether a context key the event does not carry reads as '' instead of
  /// failing the run.
  final bool assumes;
  final FactBook facts;

  /// Facts read with their values, in order.
  final Map<String, Object?> factsRead = <String, Object?>{};

  /// Context keys read that the event did not carry; the dry run used ''.
  final Set<String> contextMissing = <String>{};

  int _work = 0;

  void _charge(int amount) {
    _work += math.max(1, amount);
    if (_work > behaviorMaxSteps) throw const BehaviorEvalFailure('exceeds $behaviorMaxSteps evaluation steps');
  }

  @override
  Object? variable(String dottedName) {
    final List<String> parts = dottedName.split('.');
    _charge(parts.length);
    Object? current;
    int start = 1;
    switch (parts.first) {
      case 'player' || 'npc' || 'server':
        if (parts.first == 'npc' && server) throw BehaviorEvalFailure('a server behavior has no NPC, so $dottedName is unavailable');
        current = _fact(parts[0], parts.length > 1 ? parts[1] : '');
        start = 2;
      case 'context':
        if (parts.length < 2) throw const BehaviorEvalFailure('context needs a key, as in context.message');
        if (!context.containsKey(parts[1])) {
          if (!assumes) throw BehaviorEvalFailure('the event has no $dottedName');
          contextMissing.add(parts[1]);
        }
        current = expressionValue(context[parts[1]] ?? '');
        start = 2;
      default:
        final Object? value = read(parts.first);
        if (value == null) throw BehaviorEvalFailure("unknown variable '${parts.first}'");
        current = expressionValue(value);
    }
    for (int index = start; index < parts.length; index++) {
      if (current is! Map<String, Object?>) throw BehaviorEvalFailure("'${parts.take(index).join('.')}' is ${previewTypeName(current)}, not a map");
      final Object? next = current[parts[index]];
      if (next == null) throw BehaviorEvalFailure("no key '${parts[index]}' in '${parts.take(index).join('.')}'");
      current = next;
    }
    return current;
  }

  Object? _fact(String root, String key) {
    final JsonMap? known = switch (root) {
      'player' => facts.players[facts.player],
      'npc' => facts.npcs[facts.npc],
      _ => facts.server,
    };
    final Object? value = known?[key];
    if (value == null) throw BehaviorEvalFailure('$root.$key is unavailable');
    return factsRead['$root.$key'] = expressionValue(value);
  }

  @override
  Object? call(String name, List<Object?> args) => _behaviorFunction(this, name, args) ?? previewStdFunction(name, args);
}

/// A JSON value as expressions see it: every number a double.
Object? expressionValue(Object? json) => switch (json) {
      final num number => number.toDouble(),
      final List<Object?> items => <Object?>[for (final Object? item in items) expressionValue(item)],
      final Map<String, Object?> entries => <String, Object?>{for (final MapEntry<String, Object?> entry in entries.entries) entry.key: expressionValue(entry.value)},
      _ => json,
    };

/// An expression result as JSON: whole numbers become integers.
Object? naturalValue(Object? value) => switch (value) {
      final double number when _isWhole(number) => number.toInt(),
      final List<Object?> items => <Object?>[for (final Object? item in items) naturalValue(item)],
      final Map<String, Object?> entries => <String, Object?>{for (final MapEntry<String, Object?> entry in entries.entries) entry.key: naturalValue(entry.value)},
      _ => value,
    };

bool _isWhole(double number) => number.isFinite && number == number.roundToDouble() && number.abs() <= _safeWhole;

/// Text the way the server writes a value into a template.
String expressionText(Object? value) => previewStringify(expressionValue(value));

/// Evaluates [source]; throws [BehaviorEvalFailure].
Object? evaluateBehaviorExpression(String source, BehaviorEvalScope scope) {
  scope._work = 0;
  try {
    return evalPreviewExpr(parsePreviewExpr(source), scope, limits: PExprLimits(steps: behaviorMaxSteps, text: behaviorMaxText));
  } on PExprException catch (problem) {
    throw BehaviorEvalFailure(problem.message);
  }
}

/// [text] with every hole evaluated. [write] changes the text of a hole.
String renderBehaviorTemplate(String text, BehaviorEvalScope scope, {String Function(String text)? write}) {
  final (List<BehaviorHole> holes, int? unclosed) = behaviorHoles(text);
  if (unclosed != null) throw BehaviorEvalFailure('unclosed {{ at column ${unclosed + 1}');
  final StringBuffer out = StringBuffer();
  void add(String part) {
    out.write(part);
    if (out.length > behaviorMaxText) throw const BehaviorEvalFailure('text exceeds $behaviorMaxText characters');
  }

  int at = 0;
  for (final BehaviorHole hole in holes) {
    final String value = expressionText(evaluateBehaviorExpression(hole.source, scope));
    add(text.substring(at, hole.start));
    add(write == null ? value : write(value));
    at = hole.end;
  }
  add(text.substring(at));
  return out.toString();
}

/// [value] converted to a variable of [type], as the server writes it; null
/// with a reason when it cannot be.
(Object?, String?) convertForType(Object? value, String? type) {
  final Object? natural = naturalValue(expressionValue(value));
  String wanted(String what) => 'expected $what, got ${expressionText(value)}';
  final (Object?, String?) converted = switch (type) {
    'boolean' => natural is bool ? (natural, null) : (null, wanted('true or false')),
    'integer' => natural is int ? (natural, null) : (null, wanted('a whole number')),
    'decimal' => value is num && value.isFinite ? (value.toDouble(), null) : (null, wanted('a number')),
    'string' => (expressionText(value), null),
    'list' => natural is List<Object?> ? (natural, null) : (null, wanted('a list')),
    'map' => natural is Map<String, Object?> ? (natural, null) : (null, wanted('a map')),
    _ => (natural, null),
  };
  return converted.$2 == null && !_fits(converted.$1) ? (null, 'the value is larger than a variable holds') : converted;
}

/// Whether [value] is within what the server keeps in one variable.
bool _fits(Object? value) {
  bool shape(Object? part, int depth) => switch (part) {
    final List<Object?> items => depth < behaviorMaxNesting && items.length <= behaviorMaxItems && items.every((Object? item) => shape(item, depth + 1)),
    final Map<String, Object?> entries =>
      depth < behaviorMaxNesting &&
          entries.length <= behaviorMaxItems &&
          entries.entries.every((MapEntry<String, Object?> entry) => entry.key.isNotEmpty && entry.key.length <= behaviorMaxKeyLength && shape(entry.value, depth + 1)),
    final double number => number.isFinite,
    _ => true,
  };
  return shape(value, 0) && utf8.encode(value is String ? value : _canonical(value)).length <= behaviorMaxValueBytes;
}

/// The form the server stores: JSON without spaces, decimals as Java writes
/// them.
String _canonical(Object? value) => switch (value) {
  final List<Object?> items => '[${items.map(_canonical).join(',')}]',
  final Map<String, Object?> entries => '{${entries.entries.map((MapEntry<String, Object?> entry) => '${jsonEncode(entry.key)}:${_canonical(entry.value)}').join(',')}}',
  final String text => jsonEncode(text),
  _ => expressionText(value),
};

/// A short display form of a JSON value.
String displayValue(Object? value) => value is String ? jsonEncode(value) : expressionText(value);
