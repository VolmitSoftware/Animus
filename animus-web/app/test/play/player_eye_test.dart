import 'dart:math' as math;

import 'package:animus_editor/parts/gui/player_eye.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

const List<Vector3> _wide = <Vector3>[Vector3(-1.2, 1, 2.5), Vector3(2.1, 2.4, 2.5)];

bool _fits(Eye eye, double width, double height) => _wide.every((Vector3 point) {
  final Vector3 way = point - eye.place;
  final double depth = way.dot(eye.forward), slope = 1 / eye.rayThrough(width / 2, 0, width, height).direction.dot(eye.forward);
  final double up = depth * math.sqrt(slope * slope - 1);
  return way.dot(eye.up).abs() <= up && way.dot(eye.right).abs() <= up * width / height;
});

void main() {
  test('should look from the eyes of a player with the view of the game', () {
    final PlayerEye eye = PlayerEye(OrbitRig())..aim(const Vector3(0, 1.62, 2.5), const <Vector3>[Vector3(0, 1.62, 2.5)], 1.5);
    expect((eye.eye.place - const Vector3(0, 1.62, 0)).length, lessThan(.01));
    expect(eye.eye.fieldOfView, closeTo(70, 1e-9));
    expect(eye.isIn, isTrue);
  });

  test('should widen until all of it fits, in a narrow picture as well', () {
    for (final (double, double) size in const <(double, double)>[(800, 500), (340, 826), (390, 300)]) {
      final PlayerEye eye = PlayerEye(OrbitRig())..aim(const Vector3(0, 1.62, 2.5), _wide, size.$1 / size.$2);
      expect(_fits(eye.eye, size.$1, size.$2), isTrue, reason: '$size');
    }
  });

  test('should glide out to the view around it and rest there', () {
    final PlayerEye eye = PlayerEye(OrbitRig())..aim(const Vector3(0, 1.62, 2.5), _wide, 1);
    eye.leaves = true;
    expect(eye.rests, isFalse);
    for (int i = 0; i < 60; i++) {
      eye.advance(1 / 60);
    }
    expect(eye.isOut, isTrue);
  });
}
