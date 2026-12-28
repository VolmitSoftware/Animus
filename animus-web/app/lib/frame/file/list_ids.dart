import '../../model/server_binding.dart' show jsonEquals;

/// Names for the items of the lists of a file, which have none of their own.
/// An item keeps its name when it is edited, moved or when others come and
/// go, so what is open stays open and the focus stays where it was.
final class ListIds {
  final Map<String, (List<Object?>, List<int>)> _lists = <String, (List<Object?>, List<int>)>{};
  int _next = 0;

  /// One name for each of [values], the list at [path].
  List<String> of(String path, List<Object?> values) {
    final (List<Object?>, List<int>)? before = _lists[path];
    if (before == null) {
      _lists[path] = (values, <int>[for (int at = 0; at < values.length; at++) _next++]);
    } else if (!identical(before.$1, values)) {
      _lists[path] = (values, _follow(before.$1, before.$2, values));
    }
    return <String>[for (final int id in _lists[path]!.$2) _name(path, id)];
  }

  /// The place that [name] stands for, or null.
  (String path, int index)? placeOf(String name) {
    for (final MapEntry<String, (List<Object?>, List<int>)> list in _lists.entries) {
      if (!name.startsWith('at-${list.key}#')) continue;
      final int at = list.value.$2.indexWhere((int id) => _name(list.key, id) == name);
      if (at >= 0) return (list.key, at);
    }
    return null;
  }

  /// The name of the item at [index] of the list at [path], once it was drawn.
  String? nameAt(String path, int index) {
    final List<int>? ids = _lists[path]?.$2;
    return ids == null || index >= ids.length ? null : _name(path, ids[index]);
  }

  /// The name that an item gets which is about to be added at [path].
  String next(String path) => _name(path, _next);

  static String _name(String path, int id) => 'at-$path#$id';

  List<int> _follow(List<Object?> old, List<int> ids, List<Object?> now) {
    int start = 0;
    while (start < old.length && start < now.length && jsonEquals(old[start], now[start])) {
      start++;
    }
    int end = 0;
    while (end < old.length - start && end < now.length - start && jsonEquals(old[old.length - 1 - end], now[now.length - 1 - end])) {
      end++;
    }
    final List<int> left = <int>[for (int at = start; at < old.length - end; at++) at];
    final List<int?> middle = <int?>[];
    for (int at = start; at < now.length - end; at++) {
      final int same = left.indexWhere((int other) => jsonEquals(old[other], now[at]));
      middle.add(same < 0 ? null : ids[left.removeAt(same)]);
    }
    // The same number of items: what is left was edited where it stands.
    final bool edited = old.length == now.length;
    return <int>[
      ...ids.take(start),
      for (final int? id in middle) id ?? (edited && left.isNotEmpty ? ids[left.removeAt(0)] : _next++),
      ...ids.skip(old.length - end),
    ];
  }
}
