/// What an expression comes to.
part of 'gui_expr.dart';

/// The most nodes one evaluation visits and the longest text it may build.
class PExprLimits {
  PExprLimits({required this.steps, required this.text});

  final int steps, text;
  int _visited = 0;

  void _visit() {
    if (++_visited > steps) {
      throw PExprException(
        'exceeds {steps} evaluation steps',
        previewNoPosition,
        <String, Object?>{'steps': steps},
      );
    }
  }

  void _built(Object value) {
    if (value is String && value.length > text) {
      throw PExprException(
        'text exceeds {length} characters',
        previewNoPosition,
        <String, Object?>{'length': text},
      );
    }
  }
}

Object evalPreviewExpr(PExpr expr, PExprScope scope, {PExprLimits? limits}) =>
    _eval(expr, scope, limits);

Object _eval(PExpr expr, PExprScope scope, PExprLimits? limits) {
  limits?._visit();
  final Object value = _evalNode(expr, scope, limits);
  limits?._built(value);
  return value;
}

Object _evalNode(PExpr expr, PExprScope scope, PExprLimits? limits) {
  switch (expr) {
    case PNum(value: final double value):
      return value;
    case PStr(value: final String value):
      return value;
    case PBool(value: final bool value):
      return value;
    case PList(items: final List<PExpr> items):
      return <Object?>[
        for (final PExpr item in items) _eval(item, scope, limits),
      ];
    case PVar(name: final String name):
      final Object? value = scope.variable(name);
      if (value == null) {
        throw PExprException(
          'unknown variable: {name}',
          previewNoPosition,
          <String, Object?>{'name': name},
        );
      }
      return value is num ? value.toDouble() : value;
    case PUnary():
      return _evalUnary(expr, scope, limits);
    case PBinary():
      return _evalBinary(expr, scope, limits);
    case PTernary():
      return previewRequireBool(_eval(expr.condition, scope, limits))
          ? _eval(expr.ifTrue, scope, limits)
          : _eval(expr.ifFalse, scope, limits);
    case PCall(name: final String name, args: final List<PExpr> args):
      final List<Object?> values = <Object?>[
        for (final PExpr arg in args) _eval(arg, scope, limits),
      ];
      final Object? result = scope.call(name, values);
      if (result == null) {
        throw PExprException(
          'unknown function: {name}',
          previewNoPosition,
          <String, Object?>{'name': name},
        );
      }
      return result;
  }
}

/// True when [expr] contains no [PVar] or [PCall] node anywhere: a field the
/// document loader can fold once at build instead of re-evaluating.
bool isConstantExpr(PExpr expr) {
  switch (expr) {
    case PNum():
    case PStr():
    case PBool():
      return true;
    case PList(items: final List<PExpr> items):
      return items.every(isConstantExpr);
    case PVar():
    case PCall():
      return false;
    case PUnary():
      return isConstantExpr(expr.operand);
    case PBinary():
      return isConstantExpr(expr.left) && isConstantExpr(expr.right);
    case PTernary():
      return isConstantExpr(expr.condition) &&
          isConstantExpr(expr.ifTrue) &&
          isConstantExpr(expr.ifFalse);
  }
}

Object _evalUnary(PUnary u, PExprScope scope, PExprLimits? limits) {
  final Object value = _eval(u.operand, scope, limits);
  switch (u.op) {
    case '-':
      return -previewRequireNumber(value);
    case '!':
      return !previewRequireBool(value);
    default:
      throw PExprException(
        'unknown unary operator: {operator}',
        previewNoPosition,
        <String, Object?>{'operator': u.op},
      );
  }
}

Object _evalBinary(PBinary b, PExprScope scope, PExprLimits? limits) {
  final String op = b.op;
  // && and || short-circuit: the right operand is only evaluated (and its
  // variables/calls only looked up) when the left does not decide the result.
  if (op == '&&') {
    final bool left = previewRequireBool(_eval(b.left, scope, limits));
    return left && previewRequireBool(_eval(b.right, scope, limits));
  }
  if (op == '||') {
    final bool left = previewRequireBool(_eval(b.left, scope, limits));
    return left || previewRequireBool(_eval(b.right, scope, limits));
  }

  final Object left = _eval(b.left, scope, limits);
  final Object right = _eval(b.right, scope, limits);
  switch (op) {
    case '+':
      // Numeric addition unless either side is a string, then concatenation.
      if (left is String || right is String) {
        return previewStringify(left) + previewStringify(right);
      }
      return previewRequireNumber(left) + previewRequireNumber(right);
    case '-':
      return previewRequireNumber(left) - previewRequireNumber(right);
    case '*':
      return previewRequireNumber(left) * previewRequireNumber(right);
    case '/':
      return previewRequireNumber(left) / _requireNonZero(right);
    case '%':
      // Java's truncating remainder keeps the sign of the left operand, which
      // is Dart's remainder(); Dart's own % is the floor variant `mod()` uses.
      return previewRequireNumber(left).remainder(_requireNonZero(right));
    case '==':
      return _valuesEqual(left, right);
    case '!=':
      return !_valuesEqual(left, right);
    case '<':
      return previewRequireNumber(left) < previewRequireNumber(right);
    case '<=':
      return previewRequireNumber(left) <= previewRequireNumber(right);
    case '>':
      return previewRequireNumber(left) > previewRequireNumber(right);
    case '>=':
      return previewRequireNumber(left) >= previewRequireNumber(right);
    default:
      throw PExprException(
        'unknown binary operator: {operator}',
        previewNoPosition,
        <String, Object?>{'operator': op},
      );
  }
}

/// `==`/`!=` compare numbers, strings or booleans; mixed types are an error.
bool _valuesEqual(Object? left, Object? right) {
  if (left is double && right is double) {
    return left == right;
  }
  if (left is String && right is String) {
    return left == right;
  }
  if (left is bool && right is bool) {
    return left == right;
  }
  throw PExprException(
    'cannot compare {leftType} and {rightType}',
    previewNoPosition,
    <String, Object?>{
      'leftType': previewTypeName(left),
      'rightType': previewTypeName(right),
    },
  );
}

// ---------------------------------------------------------------------------
// Coercion helpers, shared with the function library
// ---------------------------------------------------------------------------

double previewRequireNumber(Object? value) {
  if (value is double) {
    return value;
  }
  throw PExprException(
    'expected number, got {type}',
    previewNoPosition,
    <String, Object?>{'type': previewTypeName(value)},
  );
}

bool previewRequireBool(Object? value) {
  if (value is bool) {
    return value;
  }
  throw PExprException(
    'expected boolean, got {type}',
    previewNoPosition,
    <String, Object?>{'type': previewTypeName(value)},
  );
}

double _requireNonZero(Object? value) {
  final double d = previewRequireNumber(value);
  if (d == 0.0) {
    throw const PExprException('division by zero', previewNoPosition);
  }
  return d;
}

String previewTypeName(Object? value) {
  if (value == null) {
    return 'null';
  }
  if (value is double) {
    return 'number';
  }
  if (value is String) {
    return 'string';
  }
  if (value is bool) {
    return 'boolean';
  }
  if (value is List) {
    return 'list';
  }
  if (value is Map) {
    return 'map';
  }
  return value.runtimeType.toString();
}

/// Text form of a value, as `GuiExpression.text` writes it: whole numbers
/// below a million billion without a point, other numbers as Java's
/// `Double.toString`, lists and maps with their entries.
String previewStringify(Object? value) => switch (value) {
  final String text => text,
  final double number => _numberToString(number),
  final List<Object?> items => '[${items.map(previewStringify).join(', ')}]',
  final Map<String, Object?> entries =>
    '{${entries.entries.map((MapEntry<String, Object?> entry) => '${entry.key}: ${previewStringify(entry.value)}').join(', ')}}',
  _ => '$value',
};

String _numberToString(double value) =>
    value == value.roundToDouble() && value.abs() < 1e15
    ? value.toInt().toString()
    : _javaDoubleToString(value);

/// Java `Double.toString`: plain decimal in `[1e-3, 1e7)`, scientific notation
/// outside it, always with at least one fraction digit. Dart prints plain
/// decimals over a much wider range and writes exponents as `e+7`.
String _javaDoubleToString(double value) {
  if (value.isNaN) {
    return 'NaN';
  }
  if (value.isInfinite) {
    return value.isNegative ? '-Infinity' : 'Infinity';
  }
  final double magnitude = value.abs();
  if (magnitude >= 1e-3 && magnitude < 1e7) {
    return value.toString();
  }
  if (magnitude == 0.0) {
    return value.isNegative ? '-0.0' : '0.0';
  }
  final String exponential = value.toStringAsExponential();
  final int marker = exponential.indexOf('e');
  String mantissa = exponential.substring(0, marker);
  if (!mantissa.contains('.')) {
    mantissa = '$mantissa.0';
  }
  String exponent = exponential.substring(marker + 1);
  if (exponent.startsWith('+')) {
    exponent = exponent.substring(1);
  }
  return '${mantissa}E$exponent';
}

/// Java `Math.round` as a double: ties go toward positive infinity, so
/// `round(2.5)` is `3` and `round(-2.5)` is `-2`. Dart's [num.round] rounds
/// ties away from zero, which disagrees on every negative half.
double previewRound(double value) {
  if (value.isNaN) {
    return 0.0;
  }
  if (value >= _longMaxAsDouble) {
    return _longMaxAsDouble;
  }
  if (value <= _longMinAsDouble) {
    return _longMinAsDouble;
  }
  final double floor = value.floorToDouble();
  // `value - floor` is exact here, so 0.49999999999999994 stays below the tie
  // instead of being lifted over it by a `floor(value + 0.5)` shortcut.
  final double rounded = value - floor >= 0.5 ? floor + 1.0 : floor;
  // Java's result comes back through a long, which has no negative zero.
  return rounded == 0.0 ? 0.0 : rounded;
}

/// The unsigned low 32 bits of Java's `(long) value` cast, the narrowing every
/// colour goes through before its channels are read.
int previewNarrowArgb(double value) {
  if (value.isNaN) {
    return 0;
  }
  final double truncated = value.truncateToDouble();
  if (truncated >= _longMaxAsDouble) {
    return 0xFFFFFFFF;
  }
  if (truncated <= _longMinAsDouble) {
    return 0;
  }
  // Dart's % is the floor variant, so a negative value lands on its
  // two's-complement image without a sign fixup.
  return (truncated % 4294967296.0).toInt();
}

/// `(double) Long.MAX_VALUE` and `(double) Long.MIN_VALUE`, the two saturation
/// points of Java's double-to-long cast.
const double _longMaxAsDouble = 9223372036854775807.0;
const double _longMinAsDouble = -9223372036854775808.0;

/// Fills `{name}` placeholders in an engine message.
String guiExprText(String message, Map<String, Object?> arguments) =>
    message.replaceAllMapped(
      RegExp(r'\{([a-zA-Z]+)\}'),
      (Match match) => arguments.containsKey(match.group(1))
          ? '${arguments[match.group(1)]}'
          : match.group(0)!,
    );
