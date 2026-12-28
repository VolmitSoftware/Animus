import 'dart:math' as math;

/// Random numbers from a list of shares from 0 up to 1, as the plugin's test
/// took them.
final class Draws implements math.Random {
  Draws(this.shares);

  /// The shares in `in.draws` of a case.
  factory Draws.of(Object? json) => Draws(<double>[for (final Object? share in json as List<Object?>? ?? const <Object?>[]) (share! as num).toDouble()]);

  final List<double> shares;
  int used = 0;

  @override
  double nextDouble() => used < shares.length ? shares[used++] : throw StateError('draw ${used + 1} of ${shares.length}');

  @override
  int nextInt(int max) => (nextDouble() * max).floor();

  @override
  bool nextBool() => nextDouble() < 0.5;
}
