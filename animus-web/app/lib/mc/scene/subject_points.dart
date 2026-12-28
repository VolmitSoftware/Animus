/// The outline of what a view has to hold: the corners of figures as they are
/// posed, of texts at their real size, and the edge of shadows.
library;

import 'dart:typed_data';

import 'package:block_stage/block_stage.dart';

/// Corners of [thing] in the world, seen from the side of [yaw] and [pitch]
/// where it turns to the viewer.
Iterable<Vector3> pointsOf(StageThing thing, {required GameFont font, required double yaw, required double pitch}) sync* {
  Matrix4 facing(Vector3 place, Billboard billboard, double own, double tip) =>
      Matrix4.placed(place, yaw: billboard == Billboard.vertical || billboard == Billboard.center ? yaw - 180 : own) *
      Matrix4.rotationX(billboard == Billboard.horizontal || billboard == Billboard.center ? -pitch : tip);
  switch (thing) {
    case Figure(:final Matrix4 place, :final double shadow):
      final Matrix4 at = thing.billboard == Billboard.fixed ? place : facing(place.translation, thing.billboard, 0, 0);
      for (final FigurePart part in thing.parts) {
        if (part.mesh.isEmpty) continue;
        final Matrix4 matrix = at * part.matrix;
        yield* part.mesh.bounds.corners.map(matrix.apply);
      }
      if (shadow > 0) {
        final Vector3 foot = place.translation;
        yield* <Vector3>[foot + Vector3(shadow, 0, 0), foot - Vector3(shadow, 0, 0), foot + Vector3(0, 0, shadow), foot - Vector3(0, 0, shadow)];
      }
    case WorldText(:final Vector3 place):
      final TextLayout layout = TextLayout.of(thing.rows, font, lineWidth: thing.lineWidth, align: thing.align);
      if (layout.width == 0) return;
      final Matrix4 turned = facing(place, thing.billboard, thing.yaw, thing.pitch);
      final Matrix4 matrix = thing.transform == null ? turned : turned * thing.transform!;
      final double half = layout.width / 2 * fontPixel, high = layout.height * fontPixel;
      final double top = thing.tag ? fontPixel : high + fontPixel, bottom = thing.tag ? -high : 0;
      // The plate is a pixel longer on one side, a different one for a name tag.
      final double left = thing.tag ? -half - fontPixel : -half, right = thing.tag ? half : half + fontPixel;
      yield* <Vector3>[Vector3(left, top, 0), Vector3(right, top, 0), Vector3(right, bottom, 0), Vector3(left, bottom, 0)].map(matrix.apply);
    case StageLines(:final Float32List ends):
      for (int i = 0; i + 2 < ends.length; i += 3) {
        yield Vector3(ends[i], ends[i + 1], ends[i + 2]);
      }
    case _:
  }
}
