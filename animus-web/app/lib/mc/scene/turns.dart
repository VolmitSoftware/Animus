import 'dart:typed_data';

import 'package:block_stage/block_stage.dart';

/// The turn of a unit quaternion `[x, y, z, w]`.
Matrix4 quaternionTurn(List<double> q) {
  final double x = q[0], y = q[1], z = q[2], w = q[3];
  final double xx = x * x, yy = y * y, zz = z * z;
  final double xy = x * y, xz = x * z, yz = y * z;
  final double wx = w * x, wy = w * y, wz = w * z;
  return Matrix4.of(
    Float64List(16)
      ..[0] = 1 - 2 * (yy + zz)
      ..[1] = 2 * (xy + wz)
      ..[2] = 2 * (xz - wy)
      ..[4] = 2 * (xy - wz)
      ..[5] = 1 - 2 * (xx + zz)
      ..[6] = 2 * (yz + wx)
      ..[8] = 2 * (xz + wy)
      ..[9] = 2 * (yz - wx)
      ..[10] = 1 - 2 * (xx + yy)
      ..[15] = 1,
  );
}

Matrix4 sizedBy(double factor) => Matrix4.scale(factor, factor, factor);

/// The numbers of [corners] in a row, each corner run through [place].
List<double> cornersAt(List<List<double>> corners, Matrix4? place) {
  if (place == null) return <double>[for (final List<double> corner in corners) ...corner];
  final List<double> out = <double>[];
  for (final List<double> corner in corners) {
    final Vector3 at = place.apply(Vector3(corner[0], corner[1], corner[2]));
    out
      ..add(at.x)
      ..add(at.y)
      ..add(at.z);
  }
  return out;
}
