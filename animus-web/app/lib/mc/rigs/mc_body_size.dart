import '../../logic/motion/seat.dart';

/// The hit box of a body in blocks, with its eyes, its first seat and the round
/// shadow it casts.
final class McBodySize {
  const McBodySize(this.width, this.height, {required this.eyes, required this.seat, this.shadow = 0, this.shadowStrength = 1});

  final double width, height;

  /// How high the eyes are.
  final double eyes;
  final Seat seat;

  /// Radius of the shadow, 0 for none.
  final double shadow, shadowStrength;
}
