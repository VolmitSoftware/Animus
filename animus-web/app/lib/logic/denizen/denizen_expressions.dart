// A line-for-line copy of core's `DenizenExpressions`: Denizen tags, text and `if` conditions as behavior
// expressions, templates and condition nodes. A tag becomes an expression over the run's variables (`d_<name>` for
// definitions), facts (`player.*`, `npc.*`, `server.*`), the event's `context.*` and the behavior functions; text
// becomes a template with `{{ expression }}` holes, and colour and escape tags become formatting codes. A procedure tag
// or a map constant cannot be written inline, so it is hoisted into steps that run before the command.
part of 'denizen_converter.dart';

const int _maximumExpression = 4096;

/// An expression and what it gives: `b` boolean, `n` number, `s` text, `l` list, `a` anything, `e` one NPC's UUID and
/// `N` a list of NPC UUIDs, whose attributes read NPC facts and flags, and `L` a location as the facts write it,
/// `x,y,z,world`, `t` a time in epoch milliseconds, `d` a duration in seconds, `i` an item, a map with item, amount and
/// optionally name, lore and enchantments, as `animus:give-item` takes it as stack, and `I` a list of items. [flag] is the call
/// prefix of a plain flag read, which takes its default last. A read that can be unset, such as a flag, a definition or
/// a list item, gives its `||` fallback as `before + fallback + after`.
class _Expr {
  const _Expr(this.text, this.kind)
      : flag = null,
        before = null,
        after = null,
        guard = null;

  const _Expr._unset(this.text, this.kind, this.flag, this.before, this.after) : guard = null;

  const _Expr._all(this.text, this.kind, this.flag, this.before, this.after, this.guard);

  /// A value that is set exactly when [guard] holds, which attributes read from it keep.
  const _Expr.guarded(this.text, this.kind, String this.guard)
      : flag = null,
        before = null,
        after = null;

  const _Expr.flagRead(String prefix) : this._unset("$prefix'')", 'a', prefix, prefix, ')');

  const _Expr.orElse(String text, String kind, String before, String after) : this._unset(text, kind, null, before, after);

  final String text;
  final String kind;
  final String? flag;
  final String? before;
  final String? after;
  final String? guard;

  _Expr withGuard(String? held) => guard != null || held == null ? this : _Expr._all(text, kind, flag, before, after, held);
}

JObject _setNode(String variable, JElement value) => JObject()
  ..addString('type', 'set')
  ..addString('variable', variable)
  ..add('value', value);

JObject _operandNode(String expression) => JObject()..addString('expression', expression);

/// A loop over every item of a list, up to the behavior limit of 1024.
JObject _each(_Expr list, String item, List<JObject> steps) => JObject()
  ..addString('type', 'foreach')
  ..add('list', _operandNode(list.text))
  ..addString('as', item)
  ..addInt('maximum', 1024)
  ..add('body', _sequence(steps));

/// A value or the reason there is none.
class _Result<T> {
  const _Result.ok(this.value) : reason = null;

  const _Result.fail(String this.reason) : value = null;

  final T? value;
  final String? reason;

  bool get failed => reason != null;
}

/// Steps a command needs before it runs: hoisted procedure calls and map constants.
class _Pending {
  final List<JObject> steps = <JObject>[];
}

/// Text as written, with no holes, or as a template with holes.
class _Text {
  const _Text(this.literal, this.template, this.isDynamic);

  final String? literal;
  final String template;
  final bool isDynamic;
}

sealed class _Cond {
  const _Cond();
}

final class _Atom extends _Cond {
  const _Atom(this.expression);

  final String expression;
}

/// A capability condition; [expressions] fill its null arguments as the condition runs.
final class _Capability extends _Cond {
  _Capability(this.capability, this.arguments, [JObject? expressions]) : expressions = expressions ?? JObject();

  final String capability;
  final JObject arguments;
  final JObject expressions;
}

final class _And extends _Cond {
  const _And(this.left, this.right);

  final _Cond left;
  final _Cond right;
}

final class _Or extends _Cond {
  const _Or(this.left, this.right);

  final _Cond left;
  final _Cond right;
}

final class _Not extends _Cond {
  const _Not(this.inner);

  final _Cond inner;
}

class _Step {
  const _Step(this.expr, this.next);

  final _Expr expr;
  final int next;
}

const Map<String, String> _escapes = <String, String>{
  '&nl': '\n', 'n': '\n', '&sp': ' ', '&co': ':', '&sc': ';', '&pipe': '|',
  '&lt': '<', '&gt': '>', '&amp': '&', '&lb': '[', '&rb': ']', '&dq': '"',
  '&quo': '"', '&sq': "'", '&pc': '%', '&ns': '#', '&hash': '#', '&at': '@',
  '&dot': '.', '&cm': ',', '&exc': '!', '&ss': '§', '&bs': r'\', '&fs': '/',
  '&lc': '{', '&rc': '}', '&eq': '=', '&nbsp': ' ', '&hrt': '❤',
};
const Map<String, String> _colors = <String, String>{
  'black': '0', 'dark_blue': '1', 'dark_green': '2', 'dark_aqua': '3', 'dark_red': '4',
  'dark_purple': '5', 'gold': '6', 'gray': '7', 'dark_gray': '8', 'blue': '9',
  'green': 'a', 'aqua': 'b', 'red': 'c', 'light_purple': 'd', 'yellow': 'e',
  'white': 'f', 'magic': 'k', 'bold': 'l', 'strikethrough': 'm', 'underline': 'n',
  'italic': 'o', 'reset': 'r',
};
const Map<String, String> _contextKinds = <String, String>{'args': 'l', 'first': 'b', 'damage': 'n', 'force': 'n'};
const List<String> _operators = <String>['==', '!=', '<', '<=', '>', '>=', 'contains', 'in', 'matches'];

// ---- Literals ----

String _quote(String text) => "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

/// A literal Denizen word: true and false as booleans, numbers as numbers, anything else as text.
_Expr _literal(String text) {
  if (text == 'true' || text == 'false') return _Expr(text, 'b');
  if (_full(r'-?(?:0|[1-9][0-9]{0,14})(?:\.[0-9]{1,15})?', text)) return _Expr(text, 'n');
  return _Expr(_quote(text), 's');
}

String _numeric(_Expr expr) {
  if (expr.kind == 'n' || expr.kind == 't' || expr.kind == 'd') return expr.text;
  if (expr.flag != null) return 'num(${expr.flag}0))';
  return 'num(${expr.text})';
}

String _textual(_Expr expr) => expr.kind == 's' || expr.kind == 'L' ? expr.text : 'text(${expr.text})';

String _truth(_Expr expr) => expr.kind == 'b' ? expr.text : 'truthy(${expr.text})';

/// Splits Denizen list text on `|` outside tags.
List<String> _pipes(String text) {
  final List<String> items = <String>[];
  final StringBuffer current = StringBuffer();
  for (final DenizenSegment segment in denizenSegments(text)) {
    if (segment.tag) {
      current
        ..write('<')
        ..write(segment.text)
        ..write('>');
      continue;
    }
    for (int index = 0; index < segment.text.length; index++) {
      final String at = segment.text[index];
      if (at == '|') {
        items.add(current.toString());
        current.clear();
      } else {
        current.write(at);
      }
    }
  }
  items.add(current.toString());
  return items;
}

/// A colour or escape tag as its text: `<&a>`, `<red>`, `<&color[#hex]>`, `<&co>`, `<&chr[2764]>`.
String? _literalTag(DenizenTag tag, bool command) {
  final List<DenizenPart> parts = tag.parts;
  final String base = tag.base.toLowerCase();
  final String code = command ? '§' : '&';
  if (parts.length == 2 && base == 'element' && tag.fallback == null && parts[1].name.toLowerCase() == 'color_gradient') return _gradient(parts, command);
  if (parts.length != 1 || tag.fallback != null) return null;
  final String? parameter = parts.first.parameter;
  if (parameter == null) {
    if (_full('&[0-9a-fk-or]', base)) return '$code${base[1]}';
    if (_escapes.containsKey(base)) return _escapes[base];
    if (_colors.containsKey(base)) return '$code${_colors[base]}';
    return null;
  }
  if (base == '&color') {
    if (_full('#[0-9a-fA-F]{6}', parameter)) {
      if (!command) return '&$parameter';
      final StringBuffer hex = StringBuffer('§x');
      final String digits = parameter.substring(1).toLowerCase();
      for (int index = 0; index < digits.length; index++) {
        hex
          ..write('§')
          ..write(digits[index]);
      }
      return hex.toString();
    }
    if (_colors.containsKey(parameter.toLowerCase())) return '$code${_colors[parameter.toLowerCase()]}';
    return null;
  }
  if (base == '&chr' && _full('[0-9a-fA-F]{1,6}', parameter)) {
    final int point = int.parse(parameter, radix: 16);
    if (point > 0x10FFFF || point >= 0xD800 && point <= 0xDFFF || point < 0x20) return null;
    return String.fromCharCode(point);
  }
  return null;
}

const Map<String, int> _namedColors = <String, int>{
  'white': 0xFFFFFF, 'silver': 0xC0C0C0, 'gray': 0x808080, 'black': 0x000000, 'red': 0xFF0000,
  'maroon': 0x800000, 'yellow': 0xFFFF00, 'olive': 0x808000, 'lime': 0x00FF00, 'green': 0x008000,
  'aqua': 0x00FFFF, 'teal': 0x008080, 'blue': 0x0000FF, 'navy': 0x000080, 'fuchsia': 0xFF00FF,
  'purple': 0x800080, 'orange': 0xFFA500,
};

/// A Denizen colour written as `#rrggbb`, `r,g,b` or a colour name, as an RGB number; null for anything else.
int? _color(String raw) {
  String text = javaTrim(raw).toLowerCase();
  if (text.startsWith('co@')) text = text.substring(3);
  if (_full('#[0-9a-f]{6}', text)) return int.parse(text.substring(1), radix: 16);
  if (_full('[0-9]{1,3},[0-9]{1,3},[0-9]{1,3}', text)) {
    int rgb = 0;
    for (final String channel in text.split(',')) {
      final int value = int.parse(channel);
      if (value > 255) return null;
      rgb = rgb << 8 | value;
    }
    return rgb;
  }
  return _namedColors[text];
}

final Float32List _single = Float32List(1);

/// [value] rounded to single precision, as a Java float holds it.
double _f(double value) {
  _single[0] = value;
  return _single[0];
}

/// `<element[text].color_gradient[from=..;to=..]>` on written text: one colour per character, worked out as Denizen's
/// RGB gradient does, in single precision, so each character gets the colour Denizen gives it. The HSB style, text with
/// tags or formatting codes, and characters outside the basic plane are left to the tag mapping.
String? _gradient(List<DenizenPart> parts, bool command) {
  final String? text = parts.first.parameter, map = parts[1].parameter;
  if (text == null || map == null) return null;
  if (text.isEmpty || text.contains('<') || text.contains('&') || text.contains('§') || text.codeUnits.any((int at) => at >= 0xD800 && at <= 0xDFFF)) return null;
  int? from, to;
  for (final String entry in map.split(';')) {
    final int equals = entry.indexOf('=');
    if (equals <= 0) return null;
    final String key = javaTrim(entry.substring(0, equals)).toLowerCase(), value = entry.substring(equals + 1);
    switch (key) {
      case 'from':
        from = _color(value);
      case 'to':
        to = _color(value);
      case 'style':
        if (javaTrim(value).toLowerCase() != 'rgb') return null;
      default:
        return null;
    }
  }
  if (from == null || to == null) return null;
  final int length = text.length;
  double r = _fromSRGB((from >> 16 & 255).toDouble()), g = _fromSRGB((from >> 8 & 255).toDouble()), b = _fromSRGB((from & 255).toDouble());
  final double toR = _fromSRGB((to >> 16 & 255).toDouble()), toG = _fromSRGB((to >> 8 & 255).toDouble()), toB = _fromSRGB((to & 255).toDouble());
  double x = _f(math.pow(_f(_f(r + g) + b), 0.43).toDouble());
  final double xMove = _f(_f(_f(math.pow(_f(_f(toR + toG) + toB), 0.43).toDouble()) - x) / length);
  final double rMove = _f(_f(toR - r) / length), gMove = _f(_f(toG - g) / length), bMove = _f(_f(toB - b) / length);
  final double exponent = _f(1 / _f(0.43));
  final StringBuffer out = StringBuffer();
  for (int index = 0; index < length; index++) {
    double red = r, green = g, blue = b;
    final double sum = _f(_f(red + green) + blue);
    if (sum > 0) {
      final double multiplier = _f(_f(math.pow(x, exponent).toDouble()) / sum);
      red = _f(red * multiplier);
      green = _f(green * multiplier);
      blue = _f(blue * multiplier);
    }
    String hex = ((_toSRGB(red).toInt() << 16 | _toSRGB(green).toInt() << 8 | _toSRGB(blue).toInt()) & 0xFFFFFFFF).toRadixString(16);
    hex = '${'0' * math.max(0, 6 - hex.length)}$hex';
    if (command) {
      out.write('§x');
      for (int digit = 0; digit < hex.length; digit++) {
        out
          ..write('§')
          ..write(hex[digit]);
      }
    } else {
      out.write('&#$hex');
    }
    out.write(text[index]);
    x = _f(x + xMove);
    r = _f(r + rMove);
    g = _f(g + gMove);
    b = _f(b + bMove);
  }
  return out.toString();
}

double _fromSRGB(double channel) {
  final double value = _f(channel / 255);
  if (value <= 0.04045) return _f(value / _f(12.92));
  return _f(math.pow((value + 0.055) / 1.055, 2.4).toDouble());
}

double _toSRGB(double value) {
  final double inner = value <= _f(0.0031308) ? _f(_f(12.92) * value) : _f(_f(_f(1.055) * _f(math.pow(value, _f(1 / _f(2.4))).toDouble())) - _f(0.055));
  return _f(_f(255.9999) * inner);
}

String? _attributeName(List<DenizenPart> parts, int index) =>
    index < parts.length && parts[index].parameter == null ? parts[index].name.toLowerCase() : null;

_Result<_Step> _fact(String name, String kind, int next) => _Result<_Step>.ok(_Step(_Expr(name, kind), next));

_Result<_Step> _locationFact(String root, List<DenizenPart> parts, String? next) {
  if (next != null && <String>['x', 'y', 'z'].contains(next)) return _fact('$root.$next', 'n', 3);
  if (next == 'world') return _fact('$root.world', 's', _attributeName(parts, 3) == 'name' ? 4 : 3);
  return _fact('$root.location', 'L', 2);
}

_Result<_Step> _expressionStep(String text, String kind, int next) => _Result<_Step>.ok(_Step(_Expr(text, kind), next));

/// The context key an inventory opening or closing event lists, meaning it passes the inventory's contents and location.
const String _inventoryContents = '@contents';

/// A material read from text, as an item key: `minecraft:` added when it names no namespace.
String _material(String text) {
  final String lowered = "lower(replace($text, 'i@', ''))";
  return "(contains($lowered, ':') ? $lowered : 'minecraft:' + $lowered)";
}

/// The kind a definition has when its define did not convert.
const String _unconverted = '?';

/// The block a location written x,y,z,world is in, written `x,y,z,world` with whole coordinates, as Denizen's simple form.
String _blockKey(String location) {
  final List<String> coordinates = <String>[
    for (int axis = 0; axis < 3; axis++) "text(floor(num(get(split($location, ','), $axis, 0))))",
  ];
  return "(${coordinates.join(" + ',' + ")} + ',' + get(split($location, ','), 3, ''))";
}

/// A number as Denizen writes it: without a trailing `.0`.
String _trimmed(double number) => number == number.roundToDouble() ? number.toInt().toString() : javaDoubleToString(number);

/// Seconds per unit of the duration reads Denizen gives, and the reads a value takes as a duration first.
const Map<String, String> _durationReads = <String, String>{
  'in_seconds': '', 'in_milliseconds': ' * 1000', 'in_minutes': ' / 60', 'in_hours': ' / 3600',
  'in_days': ' / 86400', 'in_weeks': ' / 604800', 'in_years': ' / 31536000',
};

/// A value as a number of seconds: a duration or a number as it is, written duration text as its seconds.
String _seconds(_Expr value) {
  if (value.kind == 'd' || value.kind == 'n') return value.text;
  if (value.kind == 's' && _full(r"'[^'\\]*'", value.text)) {
    final int? ticks = denizenTicks(value.text.substring(1, value.text.length - 1));
    if (ticks != null) return _trimmed(ticks / 20.0);
  }
  return 'duration_seconds(${value.text})';
}

/// `after`, `before`, `after_last` and `before_last`: the text around the first or last place the other text appears,
/// ignoring case. Where it does not appear, after gives nothing and before all the text.
String _around(String text, String other, String name) {
  final String parts = 'split(lower($text), lower($other))', found = 'contains(lower($text), lower($other))';
  return switch (name) {
    'after' => "($found ? slice($text, len(first($parts)) + len($other), len($text)) : '')",
    'before' => 'slice($text, 0, len(first($parts)))',
    'after_last' => "($found ? slice($text, len($text) - len(last($parts)), len($text)) : '')",
    _ => '($found ? slice($text, 0, len($text) - len(last($parts)) - len($other)) : $text)',
  };
}

const Map<String, String> _durationComparisons = <String, String>{
  'is_more_than': ' > ', 'is_less_than': ' < ', 'is_more_than_or_equal_to': ' >= ', 'is_less_than_or_equal_to': ' <= ',
};

/// A data node as constant JSON: scalars by the typed rules, lists as arrays, keys as objects. Null when a value holds
/// a tag.
JElement? _data(DenizenNode node, int depth) {
  if (depth > denizenFlagMaximumNesting) return null;
  if (node is DenizenScalar) return node.text.contains('<') ? null : denizenScalar(node.text);
  if (node is DenizenSequence) {
    final JArray array = JArray();
    for (final DenizenItem item in node.items) {
      if (item.text.contains('<') || item.children != null) return null;
      array.add(denizenScalar(item.text));
    }
    return array;
  }
  final JObject object = JObject();
  for (final DenizenEntry entry in (node as DenizenMapping).entries) {
    final JElement? value = _data(entry.value, depth + 1);
    if (value == null) return null;
    object.add(entry.key, value);
  }
  return object;
}

/// The tokens of an if line after its command word, with parentheses split off as their own tokens.
List<String> _conditionTokens(List<String> raw) {
  final List<String> tokens = <String>[];
  for (final String token in raw) {
    String rest = token;
    while (rest.length > 1 && (rest.startsWith('(') || rest.startsWith('!('))) {
      if (rest.startsWith('!(')) {
        tokens.add('!');
        rest = rest.substring(1);
      }
      tokens.add('(');
      rest = rest.substring(1);
    }
    int closing = 0;
    while (rest.length > 1 && rest.endsWith(')')) {
      closing++;
      rest = rest.substring(0, rest.length - 1);
    }
    tokens.add(rest);
    for (int index = 0; index < closing; index++) {
      tokens.add(')');
    }
  }
  return tokens;
}

/// A world fact gives a Bukkit name or a dimension key by platform, so a comparison with one resolves both sides.
bool _world(_Expr expr) => expr.text == 'player.world' || expr.text == 'npc.world' || expr.text == 'context.world';

String _equality(_Expr left, _Expr right) => _world(left) || _world(right) ? 'same_world' : 'same';

/// Denizen's advanced matcher for the simple forms: alternatives with `|` and `*` at either end, ignoring case.
_Result<_Cond> _matcher(_Expr value, String pattern) {
  final List<String> tests = <String>[];
  final String subject = 'lower(${_textual(value)})';
  for (final String alternative in pattern.toLowerCase().split('|')) {
    String core = alternative;
    final bool start = core.startsWith('*');
    final bool end = core.endsWith('*') && core.length > 1;
    if (start) core = core.substring(1);
    if (end) core = core.substring(0, core.length - 1);
    if (core.contains('*') || core.contains('[') || core.contains('?') || alternative.startsWith('regex:')) {
      return _Result<_Cond>.fail('matches pattern $pattern uses matcher features behavior expressions lack');
    }
    if (core.isEmpty) return const _Result<_Cond>.ok(_Atom('true'));
    if (start && end) {
      tests.add('contains($subject, ${_quote(core)})');
    } else if (start) {
      tests.add('ends_with($subject, ${_quote(core)})');
    } else if (end) {
      tests.add('starts_with($subject, ${_quote(core)})');
    } else {
      tests.add('${_equality(value, value)}(${_textual(value)}, ${_quote(core)})');
    }
  }
  return _Result<_Cond>.ok(_Atom(tests.length == 1 ? tests.first : '(${tests.join(' || ')})'));
}

bool _capabilities(_Cond cond) => switch (cond) {
      _Atom() => false,
      _Capability() => true,
      _And(:final _Cond left, :final _Cond right) => _capabilities(left) || _capabilities(right),
      _Or(:final _Cond left, :final _Cond right) => _capabilities(left) || _capabilities(right),
      _Not(:final _Cond inner) => _capabilities(inner),
    };

String _render(_Cond cond) => switch (cond) {
      _Atom(:final String expression) => expression,
      _Capability() => throw StateError('capability conditions are not expressions'),
      _And(:final _Cond left, :final _Cond right) => '(${_render(left)} && ${_render(right)})',
      _Or(:final _Cond left, :final _Cond right) => '(${_render(left)} || ${_render(right)})',
      _Not(:final _Cond inner) => '!(${_render(inner)})',
    };

/// The condition node: one expression condition when no capability is involved, otherwise nested conditions.
JObject _build(_Cond cond, JObject then, JObject? otherwise) {
  if (!_capabilities(cond)) {
    final JObject node = JObject()
      ..addString('type', 'condition')
      ..addString('expression', _render(cond))
      ..add('then', then);
    if (otherwise != null) node.add('else', otherwise);
    return node;
  }
  return switch (cond) {
    _Capability(:final String capability, :final JObject arguments, :final JObject expressions) => () {
        final JObject node = JObject()
          ..addString('type', 'condition')
          ..addString('capability', capability)
          ..add('arguments', arguments.deepCopy());
        if (expressions.isNotEmpty) node.add('expressions', expressions.deepCopy());
        node.add('then', then);
        if (otherwise != null) node.add('else', otherwise);
        return node;
      }(),
    _Not(:final _Cond inner) => _build(inner, otherwise ?? _sequence(<JObject>[]), then),
    _And(:final _Cond left, :final _Cond right) => _build(left, _build(right, then, otherwise?.deepCopy()), otherwise),
    _Or(:final _Cond left, :final _Cond right) => _build(left, then, _build(right, then.deepCopy(), otherwise)),
    _Atom() => throw StateError('handled above'),
  };
}

class _Expressions {
  _Expressions(this.converter);

  final _Converter converter;

  // ---- Values ----

  /// An argument value: a single tag is that tag's expression, text without tags a literal, anything else joined text.
  _Result<_Expr> value(String raw, _Scope scope, _Pending pending) {
    final List<DenizenSegment> segments = denizenSegments(raw);
    if (segments.length == 1 && segments.first.tag) {
      final DenizenTag tag = denizenTag(segments.first.text);
      final String? code = _literalTag(tag, false);
      if (code != null) return _Result<_Expr>.ok(_Expr(_quote(code), 's'));
      return this.tag(tag, scope, pending, 0);
    }
    bool tags = false;
    for (final DenizenSegment segment in segments) {
      if (segment.tag) tags = true;
    }
    if (!tags) return _Result<_Expr>.ok(_literal(raw));
    final List<String> pieces = <String>[];
    final StringBuffer text = StringBuffer();
    for (final DenizenSegment segment in segments) {
      if (!segment.tag) {
        text.write(segment.text);
        continue;
      }
      final DenizenTag tag = denizenTag(segment.text);
      final String? code = _literalTag(tag, false);
      if (code != null) {
        text.write(code);
        continue;
      }
      final _Result<_Expr> part = this.tag(tag, scope, pending, 0);
      if (part.failed) return part;
      if (text.isNotEmpty) {
        pieces.add(_quote(text.toString()));
        text.clear();
      }
      pieces.add(_textual(part.value!));
    }
    if (text.isNotEmpty) pieces.add(_quote(text.toString()));
    if (!pieces.first.startsWith("'")) pieces.insert(0, "''");
    return _Result<_Expr>.ok(_Expr('(${pieces.join(' + ')})', 's'));
  }

  // ---- Text ----

  /// Text with its tags mapped. Colour and escape tags become formatting codes (`&`, or section signs inside commands),
  /// `<script.data_key[...]>` its literal text, and any other tag a `{{ expression }}` hole. A literal `{{` in a
  /// template is written as a hole that gives it.
  _Result<_Text> text(String raw, _Scope scope, _Pending pending, bool command, int depth) {
    final StringBuffer literal = StringBuffer();
    final StringBuffer template = StringBuffer();
    bool isDynamic = false;
    for (final DenizenSegment segment in denizenSegments(raw)) {
      if (!segment.tag) {
        literal.write(segment.text);
        template.write(segment.text.replaceAll('{{', "{{ '{{' }}"));
        continue;
      }
      final DenizenTag tag = denizenTag(segment.text);
      final String? code = _literalTag(tag, command);
      if (code != null) {
        literal.write(code);
        template.write(code.replaceAll('{{', "{{ '{{' }}"));
        continue;
      }
      final DenizenNode? data = depth < 4 ? dataNode(tag, scope) : null;
      if (data is DenizenScalar) {
        final _Result<_Text> inner = text(data.text, scope, pending, command, depth + 1);
        if (inner.failed) return inner;
        literal.write(inner.value!.literal ?? '');
        template.write(inner.value!.isDynamic ? inner.value!.template : inner.value!.literal!.replaceAll('{{', "{{ '{{' }}"));
        isDynamic |= inner.value!.isDynamic;
        continue;
      }
      final _Result<_Expr> expr = this.tag(tag, scope, pending, depth);
      if (expr.failed) return _Result<_Text>.fail(expr.reason!);
      template
        ..write('{{ ')
        ..write(expr.value!.text)
        ..write(' }}');
      isDynamic = true;
    }
    return _Result<_Text>.ok(_Text(isDynamic ? null : literal.toString(), template.toString(), isDynamic));
  }

  // ---- Tags ----

  /// A tag as an expression, with its `||` fallback applied to a flag read.
  _Result<_Expr> tag(DenizenTag tag, _Scope scope, _Pending pending, int depth) {
    if (depth > 4) return const _Result<_Expr>.fail('data values nest too deep');
    final _Result<_Expr>? data = dataFallback(tag, scope, pending, depth);
    if (data != null) return data;
    final _Result<_Expr>? noted = areaFallback(tag, scope, pending);
    if (noted != null) return noted;
    final _Result<_Step> base = this.base(tag, scope, pending, depth);
    if (base.failed) return _Result<_Expr>.fail(base.reason!);
    _Expr expr = base.value!.expr;
    final List<DenizenPart> parts = tag.parts;
    int index = base.value!.next;
    while (index < parts.length) {
      final DenizenPart part = parts[index];
      if (part.name.toLowerCase() == 'if_null' && part.parameter != null && index == parts.length - 1) {
        final _Result<_Expr> fallback = this.fallback(expr, part.parameter!, scope, pending);
        if (fallback.failed) return fallback;
        expr = fallback.value!;
        index++;
        continue;
      }
      final _Result<_Step> next = attribute(expr, parts, index, scope, pending);
      if (next.failed) return _Result<_Expr>.fail(next.reason!);
      expr = next.value!.expr.withGuard(expr.guard);
      index = next.value!.next;
    }
    if (tag.fallback != null) return fallback(expr, tag.fallback!, scope, pending);
    return _Result<_Expr>.ok(expr);
  }

  /// A data key read with a fallback (`||` or a last `if_null`): a constant, so the fallback stands in exactly when the
  /// key does not exist. Null for any other tag.
  _Result<_Expr>? dataFallback(DenizenTag tag, _Scope scope, _Pending pending, int depth) {
    final List<DenizenPart> parts = tag.parts;
    String? fallback = tag.fallback;
    if (fallback == null && parts.length == 3 && parts[2].name.toLowerCase() == 'if_null' && parts[2].parameter != null) fallback = parts[2].parameter;
    if (fallback == null || tag.base.toLowerCase() != 'script' || parts.length < 2 || !const <String>['data_key', 'yaml_key'].contains(parts[1].name.toLowerCase())) return null;
    final DenizenTag bare = DenizenTag(parts.sublist(0, 2), null);
    if (tag.fallback != null && parts.length != 2 || (parts[1].parameter?.contains('<') ?? false)) return null;
    if (dataNode(bare, scope) == null) return value(fallback, scope, pending);
    return this.tag(bare, scope, pending, depth);
  }

  /// A noted area read with a fallback (`||` or a last `if_null`): the area when it is noted, which is never unset, or else
  /// the fallback. Null for any other tag.
  _Result<_Expr>? areaFallback(DenizenTag tag, _Scope scope, _Pending pending) {
    final List<DenizenPart> parts = tag.parts;
    final String base = tag.base.toLowerCase();
    if (base != 'cuboid' && base != 'ellipsoid' || parts.first.parameter == null || parts.first.parameter!.contains('<')) return null;
    String? fallback = tag.fallback;
    if (fallback == null && parts.length == 2 && parts[1].name.toLowerCase() == 'if_null' && parts[1].parameter != null) fallback = parts[1].parameter;
    if (fallback == null || parts.length > 2 || parts.length == 2 && tag.fallback != null) return null;
    final String? area = this.area(base, parts.first, scope, pending);
    if (area != null) return _Result<_Expr>.ok(_Expr(area, 'a'));
    return value(fallback, scope, pending);
  }

  _Result<_Expr> fallback(_Expr expr, String raw, _Scope scope, _Pending pending) {
    // A flag test and a constant never fail, so their fallback is never used.
    if (expr.before == null &&
        (expr.guard == null || expr.guard == 'true') &&
        expr.kind == 'b' &&
        (expr.text == 'true' || expr.text.startsWith('has_flag(') || expr.guard == 'true')) {
      return _Result<_Expr>.ok(_Expr(expr.text, 'b'));
    }
    if (expr.before == null && expr.guard == null) return const _Result<_Expr>.fail('the || fallback works only on a flag, definition or list item read; other tags have no unset value');
    final _Result<_Expr> value = this.value(raw, scope, pending);
    if (value.failed) return value;
    if (expr.before == null) return _Result<_Expr>.ok(_Expr('(${expr.guard} ? ${expr.text} : ${value.value!.text})', 'a'));
    return _Result<_Expr>.ok(_Expr('${expr.before}${value.value!.text}${expr.after}', 'a'));
  }
}
