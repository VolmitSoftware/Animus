/// A second pose of a generated layer (`cat#main@sitting`): what the
/// model's `setupAnim` changes from the rest pose when a render state field
/// is set.
library;

import 'package:block_stage/block_stage.dart';

import 'mc_rig.dart';

final class McVanillaLayerPose {
  const McVanillaLayerPose({
    this.rotationsDeg = const <String, Vector3>{},
    this.offsetsPx = const <String, Vector3>{},
    this.hides = const <String>{},
    this.shows = const <String>{},
    this.bares = const <String>{},
  });

  /// Part rotations that replace the rest rotation, degrees.
  final Map<String, Vector3> rotationsDeg;

  /// Moves from the rest pivot, model pixels.
  final Map<String, Vector3> offsetsPx;

  /// Parts this pose hides, and parts hidden at rest that it shows.
  final Set<String> hides;
  final Set<String> shows;

  /// Parts this pose draws without their own boxes.
  final Set<String> bares;
}

/// [poses] applied in order over a layer that hides [restHidden], later
/// poses winning where two touch the same part.
McRigPose mcLayerPose(Set<String> restHidden, Iterable<McVanillaLayerPose> poses) {
  final Map<String, Vector3> rotations = <String, Vector3>{};
  final Map<String, Vector3> offsets = <String, Vector3>{};
  final Set<String> hidden = <String>{...restHidden}, bare = <String>{};
  for (final McVanillaLayerPose pose in poses) {
    rotations.addAll(pose.rotationsDeg);
    offsets.addAll(pose.offsetsPx);
    hidden
      ..removeAll(pose.shows)
      ..addAll(pose.hides);
    bare.addAll(pose.bares);
  }
  return McRigPose(partRotationsDeg: rotations, partOffsetsPx: offsets, hidden: hidden, bare: bare);
}
