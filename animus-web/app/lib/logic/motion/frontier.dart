/// A heap with the most promising entry first. Of equal ones it takes the same
/// as Java's `PriorityQueue`, so ways of equal length are chosen alike.
library;

final class Frontier<T> {
  Frontier(this._before);

  final bool Function(T a, T b) _before;
  final List<T> _entries = <T>[];

  int get length => _entries.length;
  bool get isNotEmpty => _entries.isNotEmpty;

  void add(T entry) {
    int at = _entries.length;
    _entries.add(entry);
    while (at > 0) {
      final int parent = (at - 1) ~/ 2;
      if (!_before(entry, _entries[parent])) break;
      _entries[at] = _entries[parent];
      at = parent;
    }
    _entries[at] = entry;
  }

  T takeFirst() {
    final T first = _entries.first, last = _entries.removeLast();
    if (_entries.isEmpty) return first;
    int at = 0;
    while (true) {
      int child = at * 2 + 1;
      if (child >= _entries.length) break;
      if (child + 1 < _entries.length && _before(_entries[child + 1], _entries[child])) child++;
      if (!_before(_entries[child], last)) break;
      _entries[at] = _entries[child];
      at = child;
    }
    _entries[at] = last;
    return first;
  }
}
