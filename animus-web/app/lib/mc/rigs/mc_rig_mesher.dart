/// Boxes to quads with the vanilla unwrap, and where the parts of a rig stand.
///
/// Spaces, as the client stacks them:
/// - part space: blocks, Y down, relative to the part's pivot. The mesh of a
///   part is in it, so a pose only changes matrices;
/// - model space ([mcRigPartMatrices]): blocks, Y down, origin 24 px above
///   the feet, which is the `PoseStack` after `LivingEntityRenderer` flips it
///   with `scale(-1, -1, 1)` and `translate(0, -1.501, 0)`;
/// - rig space ([mcRigModelToWorld]): blocks, Y up, feet at the origin,
///   facing +Z (Minecraft yaw 0), after the client's `180 - bodyRot` turn.
library;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_uv.dart';
import '../mesh/mc_element_mesher.dart';
import '../scene/turns.dart';
import 'mc_rig.dart';

const double mcRigFeetPx = 24;

/// Model space to rig space: `(x, 1.5 - y, -z)`, then the rig's scale about
/// the feet.
Matrix4 mcRigModelToWorld(McRig rig) => sizedBy(rig.scale) * Matrix4.translation(const Vector3(0, mcRigFeetPx / 16, 0)) * Matrix4.scale(1, -1, -1);

/// Every visible part's transform from part space to model space. A hidden
/// part is absent, and so is everything under it.
Map<String, Matrix4> mcRigPartMatrices(McRig rig, McRigPose pose) {
  final Map<String, Matrix4> out = <String, Matrix4>{};
  void walk(McRigPart part, Matrix4? parent) {
    if (pose.hidden.contains(part.name)) return;
    final Vector3 rot = pose.rotationOf(part);
    Matrix4 local = Matrix4.translation(pose.pivotOf(part) * (1 / 16));
    if (parent != null) local = parent * local;
    if (rot.z != 0) local = local * Matrix4.rotationZ(rot.z);
    if (rot.y != 0) local = local * Matrix4.rotationY(rot.y);
    if (rot.x != 0) local = local * Matrix4.rotationX(rot.x);
    if (part.scale != 1) local = local * sizedBy(part.scale);
    out[part.name] = local;
    for (final McRigPart child in part.children) {
      walk(child, local);
    }
  }

  for (final McRigPart part in rig.parts) {
    walk(part, null);
  }
  return out;
}

final Expando<Map<(int, int), Mesh>> _meshes = Expando<Map<(int, int), Mesh>>('part meshes');

/// The boxes of [part], built once. Equal constant parts are one object, so a
/// part keeps a mesh per texture size.
Mesh mcRigPartMesh(McRig rig, McRigPart part) => (_meshes[part] ??= <(int, int), Mesh>{}).putIfAbsent((rig.textureWidth, rig.textureHeight), () {
      final MeshBuilder builder = MeshBuilder();
      for (final McBox box in part.boxes) {
        _box(builder, box, rig.textureWidth.toDouble(), rig.textureHeight.toDouble());
      }
      return builder.build();
    });

void _box(MeshBuilder builder, McBox box, double tw, double th) {
  final Vector3 grow = box.grow ?? Vector3(box.inflate, box.inflate, box.inflate);
  final Vector3 from = (box.origin - grow) * (1 / 16), to = (box.origin + box.size + grow) * (1 / 16);
  // `ModelPart.Cube` mirrors by swapping the two X bounds and keeping every
  // polygon's UV pairing, so the box is reflected through its own YZ plane.
  final double x0 = box.mirror ? to.x : from.x, x1 = box.mirror ? from.x : to.x;
  final double y0 = from.y, y1 = to.y, z0 = from.z, z1 = to.z;
  final double w = box.size.x, h = box.size.y, d = box.size.z;
  // Side polygons begin with the larger U, and the bottom one has its V
  // bounds reversed.
  McUvRect uv(double u, double v, double uw, double vh) => McUvRect(u / tw, v / th, (u + uw) / tw, (v + vh) / th);
  McUvRect side(double u, double v, double uw, double vh) => McUvRect((u + uw) / tw, v / th, u / tw, (v + vh) / th);

  void face(Face side, List<double> corners, McUvRect at) {
    if (!(box.faces?.contains(side.name) ?? true)) return;
    // Y runs down in here and a mirrored box is reflected, so a side may be
    // listed the wrong way round.
    final Vector3 a = Vector3(corners[0], corners[1], corners[2]);
    final Vector3 inward = (Vector3(corners[3], corners[4], corners[5]) - a).cross(Vector3(corners[6], corners[7], corners[8]) - a);
    if (inward.dot(side.normal) <= 0) return mcAddQuad(builder, corners, at.corners);
    final List<double> uvs = at.corners;
    mcAddQuad(
      builder,
      <double>[for (int c = 3; c >= 0; c--) ...corners.sublist(c * 3, c * 3 + 3)],
      <double>[for (int c = 3; c >= 0; c--) ...uvs.sublist(c * 2, c * 2 + 2)],
    );
  }

  // Vanilla unwrap: top at (u+d, v), bottom at (u+d+w, v), then the row at
  // v+d: west (u, d wide), north (u+d, w), east (u+d+w, d), south (u+2d+w, w).
  // West is min X, the entity's right.
  final double u = box.u, v = box.v;
  face(Face.down, <double>[x0, y0, z1, x1, y0, z1, x1, y0, z0, x0, y0, z0], uv(u + d, v, w, d));
  face(Face.up, <double>[x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1], McUvRect((u + d + w) / tw, (v + d) / th, (u + d + w + w) / tw, v / th));
  face(Face.east, <double>[x1, y0, z1, x1, y0, z0, x1, y1, z0, x1, y1, z1], side(u + d + w, v + d, d, h));
  face(Face.north, <double>[x1, y0, z0, x0, y0, z0, x0, y1, z0, x1, y1, z0], side(u + d, v + d, w, h));
  face(Face.west, <double>[x0, y0, z0, x0, y0, z1, x0, y1, z1, x0, y1, z0], side(u, v + d, d, h));
  face(Face.south, <double>[x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1], side(u + 2 * d + w, v + d, w, h));
}
