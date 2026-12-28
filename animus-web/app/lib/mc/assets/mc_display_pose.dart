/// Which `display` transform a stage draws a model with.
///
/// Drops are `fixed` (`RealDropService.java:316` sets
/// `ItemDisplayTransform.FIXED`), menu item icons are `none`
/// (`MenuIcon.itemDisplay` leaves the type byte at 0). The client falls back
/// from a left hand to the right hand entry when the model has only one.
library;

import 'package:block_stage/block_stage.dart';

import 'mc_model_json.dart';
import 'mc_model_resolver.dart';

enum McDisplayPose {
  none,
  fixed,
  gui,
  ground,
  head,
  thirdPersonRightHand,
  thirdPersonLeftHand,
  firstPersonRightHand,
  firstPersonLeftHand;

  String get key => switch (this) {
    McDisplayPose.none => 'none',
    McDisplayPose.fixed => 'fixed',
    McDisplayPose.gui => 'gui',
    McDisplayPose.ground => 'ground',
    McDisplayPose.head => 'head',
    McDisplayPose.thirdPersonRightHand => 'thirdperson_righthand',
    McDisplayPose.thirdPersonLeftHand => 'thirdperson_lefthand',
    McDisplayPose.firstPersonRightHand => 'firstperson_righthand',
    McDisplayPose.firstPersonLeftHand => 'firstperson_lefthand',
  };
}

McDisplayTransformJson? mcDisplayTransform(McResolvedModel model, McDisplayPose pose) {
  if (pose == McDisplayPose.none) return null;
  final McDisplayTransformJson? own = model.display[pose.key];
  if (own != null) return own;
  return switch (pose) {
    McDisplayPose.thirdPersonLeftHand => model.display['thirdperson_righthand'],
    McDisplayPose.firstPersonLeftHand => model.display['firstperson_righthand'],
    _ => null,
  };
}

/// The client applies `display` as scale, then rotation, then translation in
/// sixteenths, all about the model's centre (0.5, 0.5, 0.5). Null (pose
/// `none`, or a model without the entry) is the identity.
///
/// `ItemTransform.apply` composes the rotation with
/// `Quaternionf().rotationXYZ(x, y, z)`, which is the matrix `Rx * Ry * Rz` ,
/// Z reaches the vertex first. (`ModelPart.translateAndRotate` uses
/// `rotationZYX` instead, which is why `mc_rig_mesher.dart` builds the
/// opposite chain; the two client call sites genuinely differ.)
Matrix4 mcDisplayPoseMatrix(McDisplayTransformJson? transform) {
  if (transform == null) return Matrix4.identity();
  final List<double> r = transform.rotation;
  final List<double> t = transform.translation;
  final List<double> s = transform.scale;
  return Matrix4.translation(Vector3(0.5 + t[0] / 16, 0.5 + t[1] / 16, 0.5 + t[2] / 16))
      * Matrix4.rotationX(r[0])
      * Matrix4.rotationY(r[1])
      * Matrix4.rotationZ(r[2])
      * Matrix4.scale(s[0], s[1], s[2])
      * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5));
}

/// `ItemTransform.apply` with the left-hand fix: a left-hand context mirrors
/// the transform's translation X and rotation Y and Z.
McDisplayTransformJson? mcMirrorForLeftHand(McDisplayTransformJson? transform) => transform == null
    ? null
    : McDisplayTransformJson(
        rotation: <double>[transform.rotation[0], -transform.rotation[1], -transform.rotation[2]],
        translation: <double>[-transform.translation[0], transform.translation[1], transform.translation[2]],
        scale: transform.scale,
      );

/// The item renderer's model matrix in an entity layer: the display
/// transform, then `translate(-0.5, -0.5, -0.5)`, so the model is centred on
/// the attachment point (`ItemStackRenderState` in world contexts).
Matrix4 mcItemDisplayMatrix(McResolvedModel model, McDisplayPose pose, {bool leftHand = false}) {
  final McDisplayTransformJson? transform = mcDisplayTransform(model, pose);
  return Matrix4.translation(const Vector3(-0.5, -0.5, -0.5)) * mcDisplayPoseMatrix(leftHand ? mcMirrorForLeftHand(transform) : transform);
}
