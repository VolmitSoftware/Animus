/// The functions only behaviors have, as `BehaviorExpression` on the server
/// runs them: the same limits, refusals and steps charged.
part of 'behavior_eval.dart';

/// The most players `players` and `players_near` give, and NPCs `npcs`.
const int behaviorMaxPlayers = 100, behaviorMaxNpcs = 1024;

/// The distance between two worlds.
const double _otherWorld = 1.0e9;

/// The result of behavior function [name], null when there is none of that
/// name.
Object? _behaviorFunction(BehaviorEvalScope run, String name, List<Object?> args) {
  void arity(int minimum, [int? maximum]) {
    final int most = maximum ?? minimum;
    if (args.length < minimum || args.length > most) {
      throw BehaviorEvalFailure('$name takes ${minimum == most ? '$minimum' : '$minimum or $most'} arguments, got ${args.length}');
    }
  }

  List<Object?> list(int index) {
    final Object? value = args[index];
    if (value is List<Object?>) return value;
    throw BehaviorEvalFailure('$name: argument ${index + 1} must be a list, got ${previewTypeName(value)}');
  }

  Map<String, Object?> map(int index) {
    final Object? value = args[index];
    if (value is Map<String, Object?>) return value;
    throw BehaviorEvalFailure('$name: argument ${index + 1} must be a map, got ${previewTypeName(value)}');
  }

  String text(int index) => previewStringify(args[index]);

  int whole(Object? value) {
    if (value is double && _isWhole(value)) return value.toInt();
    throw BehaviorEvalFailure('$name: expected a whole number, got ${previewStringify(value)}');
  }

  int within(Object? value, int highest) {
    final int index = whole(value);
    if (index < 0 || index > highest) throw BehaviorEvalFailure('$name: index $index is outside 0..$highest');
    return index;
  }

  List<Object?> bounded(List<Object?> items) {
    if (items.length > behaviorMaxItems) throw BehaviorEvalFailure('$name: at most $behaviorMaxItems items');
    return items;
  }

  String flagScope(int index) {
    final String scope = text(index);
    if (!ExpressionLanguage.fallback.flagScopes.contains(scope)) {
      throw BehaviorEvalFailure("flag scope must be player, npc, relationship or global, got '$scope'");
    }
    return scope;
  }

  /// The value a flag function found, its fallback, or the failure.
  Object? flagOr(Object? value, String missing) {
    if (value != null) return expressionValue(value);
    if (args.length == 3) return args[2];
    throw BehaviorEvalFailure(missing);
  }

  final FactBook facts = run.facts;
  switch (name) {
    case 'get':
      arity(2, 3);
      final Object? container = args[0];
      final Object? found = switch (container) {
        final List<Object?> items => switch (whole(args[1])) {
          final int index when index >= 0 && index < items.length => items[index],
          _ => null,
        },
        final Map<String, Object?> entries => entries[text(1)],
        _ => throw BehaviorEvalFailure('get: expected a list or map, got ${previewTypeName(container)}'),
      };
      if (found != null) return found;
      if (args.length == 3) return args[2];
      throw BehaviorEvalFailure('get: no ${container is List<Object?> ? 'index' : 'key'} ${text(1)}');
    case 'has':
      arity(2);
      return map(0).containsKey(text(1));
    case 'keys':
      arity(1);
      run._charge(map(0).length);
      return <Object?>[...map(0).keys];
    case 'values':
      arity(1);
      run._charge(map(0).length);
      return <Object?>[...map(0).values];
    case 'put':
      arity(3);
      final String key = text(1);
      if (key.isEmpty || key.length > behaviorMaxKeyLength) throw const BehaviorEvalFailure('map keys are 1 to $behaviorMaxKeyLength characters');
      final Map<String, Object?> entries = <String, Object?>{...map(0), key: args[2]};
      if (entries.length > behaviorMaxItems) throw const BehaviorEvalFailure('put: at most $behaviorMaxItems items');
      run._charge(entries.length);
      return entries;
    case 'remove':
      arity(2);
      if (args[0] is List<Object?>) {
        final List<Object?> items = <Object?>[...list(0)]..removeAt(within(args[1], list(0).length - 1));
        run._charge(items.length);
        return items;
      }
      final Map<String, Object?> entries = <String, Object?>{...map(0)}..remove(text(1));
      run._charge(entries.length);
      return entries;
    case 'append':
      arity(2);
      final List<Object?> items = bounded(<Object?>[...list(0), args[1]]);
      run._charge(items.length);
      return items;
    case 'insert':
      arity(3);
      final List<Object?> items = bounded(<Object?>[...list(0)]..insert(within(args[1], list(0).length), args[2]));
      run._charge(items.length);
      return items;
    case 'index_of':
      arity(2);
      run._charge(list(0).length);
      return list(0).indexWhere((Object? item) => previewSame(item, args[1])).toDouble();
    case 'first' || 'last':
      arity(1);
      final List<Object?> items = list(0);
      if (items.isEmpty) throw BehaviorEvalFailure('$name: the list is empty');
      return name == 'first' ? items.first : items.last;
    case 'slice':
      arity(3);
      final int size = args[0] is List<Object?> ? list(0).length : text(0).length;
      final int from = whole(args[1]).clamp(0, size), to = whole(args[2]).clamp(from, size);
      run._charge(to - from);
      return args[0] is List<Object?> ? list(0).sublist(from, to) : text(0).substring(from, to);
    case 'reverse':
      arity(1);
      if (args[0] is List<Object?>) {
        run._charge(list(0).length);
        return list(0).reversed.toList();
      }
      run._charge(text(0).length ~/ 64);
      return String.fromCharCodes(text(0).runes.toList().reversed);
    case 'sort':
      arity(1);
      final List<Object?> items = <Object?>[...list(0)];
      run._charge(items.length * 8);
      if (items.every((Object? item) => item is double)) {
        items.sort((Object? a, Object? b) => (a! as double).compareTo(b! as double));
      } else if (items.every((Object? item) => item is String)) {
        items.sort((Object? a, Object? b) => (a! as String).compareTo(b! as String));
      } else {
        throw const BehaviorEvalFailure('sort: the list must hold only numbers or only text');
      }
      return items;
    case 'sum':
      arity(1);
      run._charge(list(0).length);
      double total = 0;
      for (final Object? item in list(0)) {
        if (item is! double) throw const BehaviorEvalFailure('sum: every item must be a number');
        total += item;
      }
      return total;
    case 'join':
      arity(2);
      run._charge(list(0).length);
      return list(0).map(previewStringify).join(text(1));
    case 'split':
      arity(2);
      if (text(1).isEmpty) throw const BehaviorEvalFailure('split: the separator is empty');
      final List<Object?> parts = bounded(<Object?>[...text(0).split(text(1))]);
      run._charge(parts.length);
      return parts;
    case 'range':
      arity(2);
      final int from = whole(args[0]), to = whole(args[1]);
      if (to - from >= behaviorMaxItems) throw const BehaviorEvalFailure('range: at most $behaviorMaxItems items');
      run._charge(to - from + 1);
      return <Object?>[for (int value = from; value <= to; value++) value.toDouble()];
    case 'trim':
      arity(1);
      return text(0).trim();
    case 'replace':
      arity(3);
      if (text(1).isEmpty) throw const BehaviorEvalFailure('replace: the text to find is empty');
      return text(0).replaceAll(text(1), text(2));
    case 'starts_with':
      arity(2);
      return text(0).startsWith(text(1));
    case 'ends_with':
      arity(2);
      return text(0).endsWith(text(1));
    case 'num':
      arity(1);
      return _number(args[0]);
    case 'int':
      arity(1);
      return _number(args[0]).truncateToDouble();
    case 'truthy':
      arity(1);
      return switch (args[0]) {
        final bool flag => flag,
        final double number => number != 0,
        final Object? other => other is String && other.toLowerCase() == 'true',
      };
    case 'same':
      arity(2);
      return _same(args[0], args[1]);
    case 'same_world':
      arity(2);
      return _sameWorld(facts, text(0), text(1));
    case 'text':
      arity(1);
      return text(0);
    case 'random':
      arity(2);
      final int minimum = whole(args[0]), maximum = whole(args[1]);
      if (maximum < minimum) throw const BehaviorEvalFailure('random: the maximum is below the minimum');
      return minimum == maximum ? args[0] : (minimum + _below(run.random, maximum - minimum + 1)).toDouble();
    case 'random_decimal':
      arity(0);
      return run.random.nextDouble();
    case 'chance':
      arity(1);
      final double percent = _number(args[0]);
      return run.random.nextDouble() * 100 < percent;
    case 'pick':
      arity(1);
      final List<Object?> items = list(0);
      if (items.isEmpty) throw const BehaviorEvalFailure('pick: the list is empty');
      return items[run.random.nextInt(items.length)];
    case 'flag':
      arity(2, 3);
      return flagOr(run.flag(flagScope(0), text(1)), "flag '${text(1)}' is not set");
    case 'has_flag':
      arity(2);
      return run.flag(flagScope(0), text(1)) != null;
    case 'quest':
      arity(2);
      return run.quest(flagScope(0), text(1)).toDouble();
    case 'has_player':
      arity(0);
      return facts.player != null;
    case 'now':
      arity(0);
      return run.factsRead['now()'] = facts.now;
    case 'type_of':
      arity(1);
      return switch (args[0]) {
        List<Object?>() => 'list',
        Map<String, Object?>() => 'map',
        bool() => 'boolean',
        num() => 'number',
        _ => 'text',
      };
    case 'distance':
      arity(2);
      final _Spot from = _Spot.read(name, args[0]), to = _Spot.read(name, args[1]);
      if (from.world != null && to.world != null && !_same(from.world, to.world)) return _otherWorld;
      return from.distance(to);
    case 'offset':
      arity(4);
      final _Spot at = _Spot.read(name, args[0]);
      String fixed(double from, int index) => previewStdFunction('fixed', <Object?>[from + _number(args[index]), 2.0])! as String;
      return '${fixed(at.x, 1)},${fixed(at.y, 2)},${fixed(at.z, 3)}${at.world == null ? '' : ',${at.world}'}';
    case 'within':
      arity(2);
      return _within(facts, _Spot.read(name, args[0]), args[1]);
    case 'duration_seconds':
      arity(1);
      return _durationSeconds(args[0]);
    case 'duration_text':
      arity(1);
      return _durationText(_number(args[0]));
    case 'players':
      arity(1);
      final Set<String> found = <String>{};
      for (final Object? item in args[0] is List<Object?> ? list(0) : args) {
        final String? id = _playerId(item);
        if (id != null && found.length < behaviorMaxPlayers) found.add(id);
      }
      run._charge(found.length);
      return <Object?>[...found];
    case 'player_info':
      arity(1);
      return _info(run, 'player', _playerId(args[0]), facts.players, facts.player);
    case 'npc_info':
      arity(1);
      return _info(run, 'npc', _npcId(args[0]), facts.npcs, facts.npc);
    case 'player_named':
      arity(1);
      return _playerNamed(run, text(0).trim().toLowerCase());
    case 'players_near':
      arity(2);
      return _playersNear(run, _Spot.read(name, args[0]), _number(args[1]));
    case 'npcs':
      arity(0);
      final List<Object?> found = <Object?>[...facts.npcs.keys.take(behaviorMaxNpcs)];
      run._charge(found.length);
      return found;
    case 'player_flag':
      arity(2, 3);
      return flagOr(facts.playerFlags['${_playerId(args[0])}/${text(1)}'], "flag '${text(1)}' is not set for that player");
    case 'npc_flag':
      arity(2, 3);
      return flagOr(facts.npcFlags['${_npcId(args[0])}/${text(1)}'], "flag '${text(1)}' is not set for that NPC");
    case 'player_has_flag':
      arity(2);
      return facts.playerFlags.containsKey('${_playerId(args[0])}/${text(1)}');
    case 'npc_has_flag':
      arity(2);
      return facts.npcFlags.containsKey('${_npcId(args[0])}/${text(1)}');
    case 'flag_expiry':
      arity(2);
      return facts.expiries['${flagScope(0)}/${text(1)}'] ?? 0.0;
    case 'player_flag_expiry':
      arity(2);
      return facts.playerExpiries['${_playerId(args[0])}/${text(1)}'] ?? 0.0;
  }
  return null;
}

/// A whole number from 0 up to, not including, [bound].
int _below(math.Random random, int bound) => bound <= 0x100000000 ? random.nextInt(bound) : (random.nextDouble() * bound).floor();

final RegExp _numeric = RegExp(r'^[ \t\n\v\f\r]*(-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][-+]?[0-9]+)?)[ \t\n\v\f\r]*$');
final RegExp _barePoint = RegExp(r'\.(?![0-9])');

/// The number [value] is or its text writes; null for any other text. Java
/// reads `5.`, Dart does not.
double? _numberOrNull(Object? value) => switch (value) {
  final double number => number,
  final String text => switch (_numeric.firstMatch(text)?.group(1)) {
    final String digits => double.parse(digits.replaceAll(_barePoint, '')),
    null => null,
  },
  _ => null,
};

double _number(Object? value) => _numberOrNull(value) ?? (throw BehaviorEvalFailure("'${previewStringify(value)}' is not a number"));

/// Numerically when both sides are numbers or write one, otherwise as text
/// without regard to case.
bool _same(Object? left, Object? right) {
  final double? a = _numberOrNull(left), b = _numberOrNull(right);
  return a != null && b != null ? a == b : previewStringify(left).toLowerCase() == previewStringify(right).toLowerCase();
}

bool _sameWorld(FactBook facts, String left, String right) => facts.world(left).toLowerCase() == facts.world(right).toLowerCase();

/// A location written `x,y,z` or `x,y,z,world`.
class _Spot {
  const _Spot(this.x, this.y, this.z, this.world);

  factory _Spot.read(String function, Object? value) =>
      _Spot.tryRead(previewStringify(value)) ?? (throw BehaviorEvalFailure('$function: expected a location x,y,z,world, got ${previewStringify(value)}'));

  static _Spot? tryRead(String text) {
    final List<String> parts = text.split(',');
    if (parts.length < 3 || parts.length > 4) return null;
    final double? x = _numberOrNull(parts[0]), y = _numberOrNull(parts[1]), z = _numberOrNull(parts[2]);
    return x == null || y == null || z == null ? null : _Spot(x, y, z, parts.length > 3 ? parts[3].trim() : null);
  }

  final double x, y, z;
  final String? world;

  double distance(_Spot other) => math.sqrt((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y) + (z - other.z) * (z - other.z));
}

bool _within(FactBook facts, _Spot at, Object? area) {
  final Object? bounds = area is Map<String, Object?> ? area['bounds'] : null;
  final Object? world = area is Map<String, Object?> ? area['world'] : null;
  if (area is! Map<String, Object?> || bounds is! List<Object?> || bounds.length != 6 || world is! String) {
    throw const BehaviorEvalFailure('within: expected an area map with world, shape and six bounds');
  }
  if (at.world != null && !_sameWorld(facts, at.world!, world)) return false;
  final List<double> b = bounds.map(_number).toList();
  if (area['shape'] == 'ellipsoid') {
    final double dx = (at.x - b[0]) / b[3], dy = (at.y - b[1]) / b[4], dz = (at.z - b[2]) / b[5];
    return dx * dx + dy * dy + dz * dz <= 1;
  }
  bool inside(double value, double one, double other) => value >= math.min(one, other).floorToDouble() && value < math.max(one, other).floorToDouble() + 1;
  return inside(at.x, b[0], b[3]) && inside(at.y, b[1], b[4]) && inside(at.z, b[2], b[5]);
}

const String _uuid = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}';
final RegExp _playerForm = RegExp('^(?:p@)?($_uuid)\$'), _npcForm = RegExp('^(?:n@)?($_uuid)\$');

/// A player's or NPC's UUID in lower case, also written `p@` or `n@` and the
/// UUID; null for anything else.
String? _playerId(Object? value) => value is String ? _playerForm.firstMatch(value.trim())?.group(1)!.toLowerCase() : null;
String? _npcId(Object? value) => value is String ? _npcForm.firstMatch(value.trim())?.group(1)!.toLowerCase() : null;

/// Everything known about [id], empty when it is nobody.
JsonMap _info(BehaviorEvalScope run, String root, String? id, Map<String, JsonMap> known, String? own) {
  final JsonMap found = expressionValue(known[id] ?? const <String, Object?>{})! as JsonMap;
  if (id == own) run.factsRead.addAll(<String, Object?>{for (final MapEntry<String, Object?> fact in found.entries) '$root.${fact.key}': fact.value});
  return found;
}

/// The player whose name is, starts with or holds [wanted], in that order,
/// and of two the shorter name.
String _playerNamed(BehaviorEvalScope run, String wanted) {
  if (wanted.isEmpty) return '';
  final String? any = run.facts.anyName;
  if (any != null) return run.factsRead['player_named()'] = any;
  String best = '', bestName = '';
  int bestRank = 3;
  for (final Object? entry in asList(run.facts.server['players'])) {
    final String? id = _playerId(entry);
    final Object? name = run.facts.players[id]?['name'];
    if (id == null || name is! String) continue;
    final String lowered = name.toLowerCase();
    final int rank = lowered == wanted
        ? 0
        : lowered.startsWith(wanted)
        ? 1
        : lowered.contains(wanted)
        ? 2
        : 3;
    final bool shorter = name.length < bestName.length || name.length == bestName.length && lowered.compareTo(bestName.toLowerCase()) < 0;
    if (rank < bestRank || rank == bestRank && rank > 0 && rank < 3 && shorter) (best, bestName, bestRank) = (id, name, rank);
  }
  return best;
}

List<Object?> _playersNear(BehaviorEvalScope run, _Spot at, double radius) {
  final FactBook facts = run.facts;
  final List<({double distance, String id})> found = <({double distance, String id})>[];
  for (final Object? entry in asList(facts.server['players'])) {
    final String? id = _playerId(entry);
    final Object? place = facts.players[id]?['location'];
    if (id == null || place is! String) continue;
    if (id == facts.player) run.factsRead['player.location'] = place;
    final _Spot? other = _Spot.tryRead(place);
    if (other == null || at.world != null && other.world != null && !_sameWorld(facts, at.world!, other.world!)) continue;
    final double distance = at.distance(other);
    if (distance <= radius) found.add((distance: distance, id: id));
  }
  found.sort((({double distance, String id}) a, ({double distance, String id}) b) {
    final int nearer = a.distance.compareTo(b.distance);
    return nearer != 0 ? nearer : a.id.compareTo(b.id);
  });
  run._charge(found.length);
  return <Object?>[for (final ({double distance, String id}) entry in found.take(behaviorMaxPlayers)) entry.id];
}

const Map<String, double> _durationUnits = <String, double>{'t': 0.05, 's': 1, 'm': 60, 'h': 3600, 'd': 86400, 'w': 604800, 'y': 31536000};
final RegExp _durationPart = RegExp(r'([0-9]+(?:\.[0-9]+)?)([tsmhdwy])');

/// Seconds in a Denizen duration: a number, or text such as 10m, 30t or d@1d1h.
double _durationSeconds(Object? value) {
  final double? plain = _numberOrNull(value);
  if (plain != null) return plain;
  String text = previewStringify(value).trim().toLowerCase();
  if (text.startsWith('d@')) text = text.substring(2);
  int at = 0;
  double total = 0;
  for (Match? part = _durationPart.matchAsPrefix(text); part != null; part = _durationPart.matchAsPrefix(text, at)) {
    total += double.parse(part.group(1)!) * _durationUnits[part.group(2)!]!;
    at = part.end;
  }
  if (at == 0 || at != text.length) throw BehaviorEvalFailure("'${previewStringify(value)}' is not a duration");
  return total;
}

/// A duration as Denizen writes it: days and hours, minutes under a day, seconds under ten minutes.
String _durationText(double seconds) {
  final int total = math.max(0, seconds.floor());
  final int days = total ~/ 86400, hours = total % 86400 ~/ 3600, minutes = total % 3600 ~/ 60, rest = total % 60;
  final List<String> parts = <String>[
    if (days > 0) '${days}d',
    if (hours > 0) '${hours}h',
    if (minutes > 0 && days == 0) '${minutes}m',
    if (rest > 0 && total < 600) '${rest}s',
  ];
  return parts.isEmpty ? '0s' : parts.join(' ');
}
