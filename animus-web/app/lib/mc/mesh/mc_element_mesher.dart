/// Element cuboids to quads, the way the client's `BlockModel` bakes them.
///
/// Each declared face is one quad with its corners clockwise as seen from
/// outside. The face's `[u1, v1, u2, v2]` (texture pixels, V down) lands with
/// `(u1, v1)` on the corner the client puts it on; `rotation` (0/90/180/270)
/// turns that assignment. Element `rotation` spins the corners about `origin`
/// on one axis, and `rescale` stretches the other two axes by `1/cos(angle)`
/// so a 45-degree cross still spans the block.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_model_json.dart';
import '../assets/mc_model_resolver.dart';
import '../assets/mc_uv.dart';
import '../scene/turns.dart';

const double _degToRad = math.pi / 180;

/// One side of a model: twelve numbers for its corners in blocks, eight for
/// its texture places, and what the model says about light and neighbours.
typedef ModelQuad = ({List<double> corners, List<double> uvs, String side, String? cull, int colour, bool shade});

/// The sides of [model], each corner run through [place].
List<ModelQuad> mcElementQuads(McResolvedModel model, {required McUvLookup uv, required McTintLookup tint, Matrix4? place}) => <ModelQuad>[
      for (final McResolvedElement element in model.elements)
        for (final MapEntry<String, McResolvedFace> face in element.faces.entries)
          (
            corners: cornersAt(_corners(face.key, element), place),
            uvs: _uvCorners(uv(face.value.texture) ?? McUvRect.missing, face.value.uv, face.value.rotation),
            side: face.key,
            cull: face.value.cullface,
            colour: tint(face.value.tintIndex),
            shade: element.shade,
          ),
    ];

Mesh mcMeshElements(McResolvedModel model, {required McUvLookup uv, required McTintLookup tint, Matrix4? place}) {
  final MeshBuilder builder = MeshBuilder();
  for (final ModelQuad quad in mcElementQuads(model, uv: uv, tint: tint, place: place)) {
    mcAddQuad(builder, quad.corners, quad.uvs, colour: quad.colour);
  }
  return builder.build();
}

/// A side without an area is not drawn: a flat element declares six.
void mcAddQuad(MeshBuilder builder, List<double> corners, List<double> uvs, {int colour = 0xFFFFFFFF}) {
  final Vector3 a = Vector3(corners[0], corners[1], corners[2]);
  final Vector3 across = Vector3(corners[3], corners[4], corners[5]) - a, down = Vector3(corners[9], corners[10], corners[11]) - a;
  if (across.cross(down).length < 1e-9) return;
  builder.quad(corners, uvs, colour: colour);
}

/// Corner order per face: top-left, top-right, bottom-right, bottom-left as
/// seen from outside the block, so the first texture place is the texture's
/// top left. It is the reverse of the cycle `FaceInfo` walks in the client,
/// which is why [_uvCorners] has to negate the face's quarter turns.
List<List<double>> _corners(String face, McResolvedElement element) {
  final double x0 = element.from[0] / 16, y0 = element.from[1] / 16, z0 = element.from[2] / 16;
  final double x1 = element.to[0] / 16, y1 = element.to[1] / 16, z1 = element.to[2] / 16;
  final List<List<double>> corners = switch (face) {
    'up' => <List<double>>[<double>[x0, y1, z0], <double>[x1, y1, z0], <double>[x1, y1, z1], <double>[x0, y1, z1]],
    'down' => <List<double>>[<double>[x0, y0, z1], <double>[x1, y0, z1], <double>[x1, y0, z0], <double>[x0, y0, z0]],
    'north' => <List<double>>[<double>[x1, y1, z0], <double>[x0, y1, z0], <double>[x0, y0, z0], <double>[x1, y0, z0]],
    'south' => <List<double>>[<double>[x0, y1, z1], <double>[x1, y1, z1], <double>[x1, y0, z1], <double>[x0, y0, z1]],
    'west' => <List<double>>[<double>[x0, y1, z0], <double>[x0, y1, z1], <double>[x0, y0, z1], <double>[x0, y0, z0]],
    'east' => <List<double>>[<double>[x1, y1, z1], <double>[x1, y1, z0], <double>[x1, y0, z0], <double>[x1, y0, z1]],
    _ => throw ArgumentError.value(face, 'face'),
  };
  final McRotationJson? turn = element.rotation;
  return turn == null ? corners : <List<double>>[for (final List<double> corner in corners) _rotate(corner, turn)];
}

/// `[u1, v1, u2, v2]` in 0..16 texture pixels mapped into the atlas rect, in
/// corner order, then rotated by quarter turns.
///
/// The client shifts its OWN vertex index (`BlockFaceUV.getShiftedIndex`:
/// `uv[k] = base[(k + turns) % 4]`) over the cycle `FaceInfo` defines.
/// [_corners] walks that cycle backwards, so the same rotation is a negative
/// shift here; adding the turns would render 90 as the client's 270.
List<double> _uvCorners(McUvRect rect, List<double> uv, int rotation) {
  final double u1 = rect.u(uv[0] / 16), v1 = rect.v(uv[1] / 16), u2 = rect.u(uv[2] / 16), v2 = rect.v(uv[3] / 16);
  final List<double> mapped = <double>[u1, v1, u2, v1, u2, v2, u1, v2];
  final int turns = ((rotation ~/ 90) % 4 + 4) % 4;
  return <double>[
    for (int i = 0; i < 4; i++) ...<double>[mapped[(i + 4 - turns) % 4 * 2], mapped[(i + 4 - turns) % 4 * 2 + 1]],
  ];
}

List<double> _rotate(List<double> point, McRotationJson rotation) {
  final double ox = rotation.origin[0] / 16;
  final double oy = rotation.origin[1] / 16;
  final double oz = rotation.origin[2] / 16;
  double x = point[0] - ox, y = point[1] - oy, z = point[2] - oz;
  final double angle = rotation.angle * _degToRad;
  final double c = math.cos(angle), s = math.sin(angle);
  final double rescale = rotation.rescale ? 1 / math.cos(angle).abs() : 1;
  switch (rotation.axis) {
    case 'x':
      final double ny = y * c - z * s, nz = y * s + z * c;
      y = ny * rescale;
      z = nz * rescale;
    case 'y':
      final double nx = x * c + z * s, nz = -x * s + z * c;
      x = nx * rescale;
      z = nz * rescale;
    default:
      final double nx = x * c - y * s, ny = x * s + y * c;
      x = nx * rescale;
      y = ny * rescale;
  }
  return <double>[x + ox, y + oy, z + oz];
}
