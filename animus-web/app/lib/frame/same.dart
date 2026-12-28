/// Values that are equal when each of them is, for what a part of the page
/// follows.
final class Same {
  const Same(this.values);

  final List<Object?> values;

  @override
  bool operator ==(Object other) => other is Same && other.values.length == values.length && values.indexed.every(((int, Object?) each) => other.values[each.$1] == each.$2);

  @override
  int get hashCode => Object.hashAll(values);
}
