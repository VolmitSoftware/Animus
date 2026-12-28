/// What the keys and the thumb of the person ask of a walker. Pure Dart: the
/// browser tells it which are held.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show WalkInput;

final class WalkKeys {
  static const Map<String, (double, double)> _ways = <String, (double, double)>{
    'KeyW': (1, 0),
    'ArrowUp': (1, 0),
    'KeyS': (-1, 0),
    'ArrowDown': (-1, 0),
    'KeyA': (0, 1),
    'ArrowLeft': (0, 1),
    'KeyD': (0, -1),
    'ArrowRight': (0, -1),
  };
  static const Set<String> _sneaks = <String>{'ShiftLeft', 'ShiftRight'};

  /// Pixels to full speed, and those that a resting thumb may slip.
  static const double reach = 48;
  static const double _slip = 6;

  /// Milliseconds within which a second press forward sprints.
  static const double _twice = 300;

  final Set<String> _held = <String>{};
  double _forwardAt = double.negativeInfinity;
  bool _sprints = false;
  (double, double) _stick = (0, 0);

  /// The key at the place [code] is pressed, at [now] in milliseconds.
  /// Whether it has a meaning here.
  bool down(String code, double now) {
    if (!_ways.containsKey(code) && !_sneaks.contains(code) && code != 'Space') return false;
    if (_held.add(code) && _ways[code]?.$1 == 1) {
      _sprints = now - _forwardAt < _twice;
      _forwardAt = now;
    }
    return true;
  }

  void up(String code) {
    _held.remove(code);
    if (_ways[code]?.$1 == 1) _sprints = false;
  }

  /// The thumb is [x] and [y] pixels from where it came down, or has left.
  void stick(double? x, double? y) {
    if (x == null || y == null || math.sqrt(x * x + y * y) < _slip) {
      _stick = (0, 0);
    } else {
      _stick = ((-y / reach).clamp(-1, 1).toDouble(), (-x / reach).clamp(-1, 1).toDouble());
    }
  }

  void clear() {
    _held.clear();
    _sprints = false;
    _stick = (0, 0);
  }

  WalkInput get input {
    double forward = _stick.$1, left = _stick.$2;
    for (final String each in _held) {
      final (double ahead, double aside) = _ways[each] ?? (0, 0);
      forward += ahead;
      left += aside;
    }
    return WalkInput(
      forward: forward.clamp(-1, 1).toDouble() + 0,
      left: left.clamp(-1, 1).toDouble() + 0,
      jump: _held.contains('Space'),
      sneak: _held.any(_sneaks.contains),
      sprint: _sprints,
    );
  }
}
