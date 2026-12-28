import 'dart:async';
import 'dart:math' as math;

/// Asks again for what did not arrive, each time after a longer while.
final class SecondTries {
  final Map<String, int> _times = <String, int>{};
  final Map<String, Timer> _waiting = <String, Timer>{};

  static const int _firstSeconds = 4, _mostSeconds = 300;

  /// Whether [id] did not arrive and is asked for again.
  bool has(String id) => _times.containsKey(id);

  /// Runs [ask] after a while. It says whether that worked with [later] or
  /// [settled].
  void later(String id, void Function() ask) {
    final int before = _times[id] ?? 0;
    _times[id] = math.min(before + 1, 8);
    _waiting[id]?.cancel();
    _waiting[id] = Timer(Duration(seconds: math.min(_firstSeconds << before, _mostSeconds)), () {
      _waiting.remove(id);
      ask();
    });
  }

  /// [id] is there, or never will be.
  void settled(String id) {
    _times.remove(id);
    _waiting.remove(id)?.cancel();
  }
}
