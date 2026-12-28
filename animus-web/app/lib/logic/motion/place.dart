import 'dart:math' as math;
import 'dart:typed_data';

/// A point or an offset in blocks: +x east, +y up, +z south.
final class Place {
  const Place(this.x, this.y, this.z);

  static const Place zero = Place(0, 0, 0);

  final double x, y, z;

  Place operator +(Place other) => Place(x + other.x, y + other.y, z + other.z);
  Place operator -(Place other) => Place(x - other.x, y - other.y, z - other.z);
  Place operator *(double scale) => Place(x * scale, y * scale, z * scale);

  double get length => math.sqrt(x * x + y * y + z * z);
  double distance(Place other) => blocksAcross(x - other.x, y - other.y, z - other.z);

  /// Over x and z only, as the server measures who can see an NPC.
  double flatDistance(Place other) => _hypotenuse(x - other.x, z - other.z);

  Place towards(Place other, double share) => this + (other - this) * share;

  @override
  bool operator ==(Object other) => other is Place && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => 'Place($x, $y, $z)';
}

/// The length of a line over three sides, to the last bit as the server rounds
/// it: of ways of almost equal length that bit chooses one.
double blocksAcross(double x, double y, double z) => _hypotenuse(_hypotenuse(x, y), z);

final ByteData _bits = ByteData(8);

/// [value] with the lower half of its bits at zero.
double _coarse(double value) {
  _bits
    ..setFloat64(0, value)
    ..setUint32(4, 0);
  return _bits.getFloat64(0);
}

/// Java's `Math.hypot`, which rounds better than a plain square root.
double _hypotenuse(double x, double y) {
  final double a = math.max(x.abs(), y.abs()), b = math.min(x.abs(), y.abs());
  if (b == 0) return a;
  final double apart = a - b;
  if (apart > b) {
    final double top = _coarse(a), rest = a - top;
    return math.sqrt(top * top - (b * -b - rest * (a + top)));
  }
  final double twice = a + a, top = _coarse(twice), rest = twice - top, side = _coarse(b);
  return math.sqrt(top * side - (apart * -apart - (top * (b - side) + rest * b)));
}

/// [degrees] as the server wraps an angle: -180 up to, not including, 180.
double wrapDegrees(double degrees) {
  final double wrapped = degrees.remainder(360);
  if (wrapped >= 180) return wrapped - 360;
  if (wrapped < -180) return wrapped + 360;
  return wrapped;
}

/// One block along where a yaw and a pitch look, in degrees.
Place lookAlong(double yaw, double pitch) {
  final double turn = yaw * math.pi / 180, tilt = pitch * math.pi / 180;
  final double flat = math.cos(tilt);
  return Place(-math.sin(turn) * flat, -math.sin(tilt), math.cos(turn) * flat);
}
