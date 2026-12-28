import 'dart:math' as math;
import 'dart:typed_data';

import '../rig_sampler.dart';

/// What a display entity is sent for a bone, as `DisplayTransform`: a place, a
/// rotation, a scale and a rotation before it. The client moves each of the
/// four by itself from one transform to the next.
final class BoneTransform {
  BoneTransform._(List<double> values) : _values = Float32List.fromList(values);

  /// A bone that is not shown: nothing of it, at its place.
  BoneTransform.hidden(Affine at) : this._(<double>[at.m[3], at.m[7], at.m[11], 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1]);

  factory BoneTransform.of(Affine matrix) {
    final List<List<double>> linear = <List<double>>[for (int row = 0; row < 3; row++) matrix.m.sublist(row * 4, row * 4 + 3)];
    final List<List<double>> squares = <List<double>>[
      for (int i = 0; i < 3; i++)
        <double>[for (int j = 0; j < 3; j++) 0.0 + linear[0][i] * linear[0][j] + linear[1][i] * linear[1][j] + linear[2][i] * linear[2][j]],
    ];
    final List<List<double>> turned = _jacobi(squares);
    final List<int> order = _descending(<double>[squares[0][0], squares[1][1], squares[2][2]]);
    final List<Vector3> after = <Vector3>[
      for (final int at in order) <double>[turned[0][at], turned[1][at], turned[2][at]],
    ];
    final List<double> sizes = <double>[for (final int at in order) math.sqrt(math.max(0, squares[at][at]))];
    if (_determinant(after[0], after[1], after[2]) < 0) after[2] = _times(after[2], -1);
    final List<Vector3> before = <Vector3>[];
    final double largest = math.max(sizes[0], 1e-9);
    for (int i = 0; i < 3; i++) {
      if (sizes[i] <= largest * 1e-7 || sizes[i] < 1e-9) break;
      Vector3 column = <double>[for (final List<double> row in linear) _dot(row, after[i]) / sizes[i]];
      for (final Vector3 earlier in before) {
        final double along = _dot(column, earlier);
        column = <double>[for (int axis = 0; axis < 3; axis++) column[axis] - earlier[axis] * along];
      }
      final double length = _length(column);
      if (length < 1e-6) break;
      before.add(_times(column, 1 / length));
    }
    for (int i = before.length; i < 3; i++) {
      sizes[i] = 0;
    }
    switch (before.length) {
      case 0:
        before.addAll(const <Vector3>[
          <double>[1, 0, 0],
          <double>[0, 1, 0],
          <double>[0, 0, 1],
        ]);
      case 1:
        final Vector3 across = _cross(before[0], before[0][0].abs() < .9 ? const <double>[1, 0, 0] : const <double>[0, 1, 0]);
        before.add(_times(across, 1 / _length(across)));
        before.add(_cross(before[0], before[1]));
      case 2:
        before.add(_cross(before[0], before[1]));
    }
    if (_determinant(before[0], before[1], before[2]) < 0) {
      before[2] = _times(before[2], -1);
      sizes[2] = -sizes[2];
    }
    return BoneTransform._(<double>[
      matrix.m[3], matrix.m[7], matrix.m[11], //
      ..._quaternion(before),
      ...sizes,
      ..._quaternion(<Vector3>[
        for (int axis = 0; axis < 3; axis++) <double>[after[0][axis], after[1][axis], after[2][axis]],
      ]),
    ]);
  }

  /// Fourteen numbers of 32 bits: place, left rotation, scale, right rotation.
  final Float32List _values;

  Vector3 get translation => _values.sublist(0, 3);

  /// `[x, y, z, w]`.
  List<double> get left => _values.sublist(3, 7);
  Vector3 get scale => _values.sublist(7, 10);
  List<double> get right => _values.sublist(10, 14);

  /// Grown by [factor] about the origin.
  BoneTransform scaled(double factor) =>
      factor == 1 ? this : _with((int at) => at < 3 || at > 6 && at < 10 ? _values[at] * (Float32List(1)..[0] = factor)[0] : _values[at]);

  BoneTransform moved(double x, double y, double z) => _with(
    (int at) => switch (at) {
      0 => _values[0] + x,
      1 => _values[1] + y,
      2 => _values[2] + z,
      _ => _values[at],
    },
  );

  BoneTransform _with(double Function(int at) value) => BoneTransform._(<double>[for (int at = 0; at < 14; at++) value(at)]);

  /// The client's way from here to [other], as `Transformation.slerp`.
  BoneTransform toward(BoneTransform other, double part) {
    if (part >= 1) return other;
    final List<double> leftNow = _slerp(left, other.left, part), rightNow = _slerp(right, other.right, part);
    return _with(
      (int at) => switch (at) {
        < 3 || > 6 && < 10 => _values[at] + (other._values[at] - _values[at]) * part,
        < 7 => leftNow[at - 3],
        _ => rightNow[at - 10],
      },
    );
  }

  /// The same place and shape, with the axes in the order [other] has them.
  ///
  /// The plugin orders them by size. Where that order changes between two
  /// frames, as when a bone stretches, the client turns it over on the way.
  /// The picture leaves that out.
  BoneTransform alongside(BoneTransform other) {
    final List<double> leftNow = left, rightNow = right, aim = other.right;
    ({List<int> axes, List<double> turn}) best = _orders.first;
    double nearest = -1;
    for (final ({List<int> axes, List<double> turn}) order in _orders) {
      final List<double> turned = _join(_back(order.turn), rightNow);
      final double near = (turned[0] * aim[0] + turned[1] * aim[1] + turned[2] * aim[2] + turned[3] * aim[3]).abs();
      if (near > nearest + 1e-6) (best, nearest) = (order, near);
    }
    return BoneTransform._(<double>[
      ...translation,
      ..._join(leftNow, best.turn),
      for (final int axis in best.axes) _values[7 + axis],
      ..._join(_back(best.turn), rightNow),
    ]);
  }

  Affine get matrix => Affine.translation(translation) * _rotation(left) * Affine.scale(scale) * _rotation(right);

  bool get isHidden => _values[7] == 0 && _values[8] == 0 && _values[9] == 0;

  /// The same numbers to the last bit, which the server does not send again.
  bool isSame(BoneTransform other) {
    final Int32List mine = _values.buffer.asInt32List(), its = other._values.buffer.asInt32List();
    for (int at = 0; at < 14; at++) {
      if (mine[at] != its[at]) return false;
    }
    return true;
  }
}

/// The 24 ways to lay three axes on each other: which axis comes where, and
/// the turn that does it.
final List<({List<int> axes, List<double> turn})> _orders = <({List<int> axes, List<double> turn})>[
  for (final List<int> axes in const <List<int>>[
    <int>[0, 1, 2],
    <int>[1, 2, 0],
    <int>[2, 0, 1],
    <int>[1, 0, 2],
    <int>[0, 2, 1],
    <int>[2, 1, 0],
  ])
    for (final (double, double) signs in const <(double, double)>[(1, 1), (1, -1), (-1, 1), (-1, -1)]) _order(axes, signs.$1, signs.$2),
];

({List<int> axes, List<double> turn}) _order(List<int> axes, double first, double second) {
  Vector3 column(int at, double sign) => <double>[for (int row = 0; row < 3; row++) axes[at] == row ? sign : 0];
  final Vector3 a = column(0, first), b = column(1, second);
  return (axes: axes, turn: _quaternion(<Vector3>[a, b, _cross(a, b)]));
}

List<double> _back(List<double> q) => <double>[-q[0], -q[1], -q[2], q[3]];

/// First [b], then [a].
List<double> _join(List<double> a, List<double> b) => <double>[
  a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
  a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
  a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
  a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
];

/// `Quaternionf.slerp`: the short way round.
List<double> _slerp(List<double> from, List<double> to, double part) {
  double cosine = 0;
  for (int at = 0; at < 4; at++) {
    cosine += from[at] * to[at];
  }
  double first = 1 - part, second = part;
  if (1 - cosine.abs() > 1e-6) {
    final double sine = 1 / math.sqrt(1 - cosine * cosine), angle = math.atan2((1 - cosine * cosine) * sine, cosine.abs());
    first = math.sin((1 - part) * angle) * sine;
    second = math.sin(part * angle) * sine;
  }
  if (cosine < 0) second = -second;
  return <double>[for (int at = 0; at < 4; at++) from[at] * first + to[at] * second];
}

Affine _rotation(List<double> q) {
  final double x = q[0], y = q[1], z = q[2], w = q[3];
  return Affine(<double>[
    1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0, //
    2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0, //
    2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0,
  ]);
}

/// The places of three numbers from the largest to the smallest; equal ones
/// keep their order.
List<int> _descending(List<double> values) {
  final List<int> order = <int>[0, 1, 2];
  for (int at = 1; at < 3; at++) {
    int place = at;
    while (place > 0 && values[at] > values[order[place - 1]]) {
      place--;
    }
    order.insert(place, order.removeAt(at));
  }
  return order;
}

/// Turns the symmetric [a] until only its diagonal is left, and gives the
/// turns: its eigenvectors as columns.
List<List<double>> _jacobi(List<List<double>> a) {
  final List<List<double>> v = <List<double>>[
    <double>[1, 0, 0],
    <double>[0, 1, 0],
    <double>[0, 0, 1],
  ];
  // Below this the numbers are rounding, and turning after them would give a
  // bone of equal scales another way in each frame.
  final double still = 1e-12 * (a[0][0] + a[1][1] + a[2][2]);
  for (int sweep = 0; sweep < 32; sweep++) {
    if (a[0][1].abs() <= still && a[0][2].abs() <= still && a[1][2].abs() <= still) break;
    for (final (int p, int q) in const <(int, int)>[(0, 1), (0, 2), (1, 2)]) {
      if (a[p][q].abs() < 1e-300) continue;
      final double theta = (a[q][q] - a[p][p]) / (2 * a[p][q]);
      final double t = theta == 0 ? 1 : theta.sign / (theta.abs() + math.sqrt(theta * theta + 1));
      final double c = 1 / math.sqrt(t * t + 1), s = t * c;
      _turnColumns(a, p, q, c, s);
      for (int k = 0; k < 3; k++) {
        final double first = a[p][k], second = a[q][k];
        a[p][k] = c * first - s * second;
        a[q][k] = s * first + c * second;
      }
      _turnColumns(v, p, q, c, s);
    }
  }
  return v;
}

void _turnColumns(List<List<double>> matrix, int p, int q, double c, double s) {
  for (final List<double> row in matrix) {
    final double first = row[p], second = row[q];
    row[p] = c * first - s * second;
    row[q] = s * first + c * second;
  }
}

/// The rotation with these [columns] as `[x, y, z, w]`.
List<double> _quaternion(List<Vector3> columns) {
  final [Vector3 a, Vector3 b, Vector3 c] = columns;
  final double trace = a[0] + b[1] + c[2];
  final List<double> q;
  if (trace > 0) {
    final double s = math.sqrt(trace + 1) * 2;
    q = <double>[(b[2] - c[1]) / s, (c[0] - a[2]) / s, (a[1] - b[0]) / s, .25 * s];
  } else if (a[0] > b[1] && a[0] > c[2]) {
    final double s = math.sqrt(1 + a[0] - b[1] - c[2]) * 2;
    q = <double>[.25 * s, (b[0] + a[1]) / s, (c[0] + a[2]) / s, (b[2] - c[1]) / s];
  } else if (b[1] > c[2]) {
    final double s = math.sqrt(1 + b[1] - a[0] - c[2]) * 2;
    q = <double>[(b[0] + a[1]) / s, .25 * s, (c[1] + b[2]) / s, (c[0] - a[2]) / s];
  } else {
    final double s = math.sqrt(1 + c[2] - a[0] - b[1]) * 2;
    q = <double>[(c[0] + a[2]) / s, (c[1] + b[2]) / s, .25 * s, (a[1] - b[0]) / s];
  }
  final double length = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]);
  return <double>[for (final double part in q) part / length];
}

double _dot(Vector3 a, Vector3 b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
Vector3 _cross(Vector3 a, Vector3 b) => <double>[a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
double _determinant(Vector3 a, Vector3 b, Vector3 c) => _dot(a, _cross(b, c));
double _length(Vector3 a) => math.sqrt(_dot(a, a));
Vector3 _times(Vector3 a, double factor) => <double>[a[0] * factor, a[1] * factor, a[2] * factor];
