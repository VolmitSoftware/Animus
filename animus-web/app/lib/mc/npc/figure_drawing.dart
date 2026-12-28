/// The parts of one figure while they are put together.
library;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_display_pose.dart';
import '../assets/mc_tint.dart';
import '../rigs/mc_rig.dart';
import '../rigs/mc_rig_mesher.dart';
import '../scene/figure_models.dart';
import 'npc_look.dart';

/// An item that could not be drawn, and why.
typedef UndrawnItem = ({String item, String reason});

int _faded(int tint, double opacity) => opacity >= 1 ? tint : (tint & 0xFFFFFF) | ((tint >>> 24) * opacity).round() << 24;

final class FigureDrawing {
  FigureDrawing(this.models);

  /// Null until the pack is there; items and blocks are left out so long.
  final FigureModels? models;
  final List<FigurePart> parts = <FigurePart>[];

  /// What the definition declares that is not drawn, and why.
  final List<String> notes = <String>[];
  final List<UndrawnItem> undrawn = <UndrawnItem>[];

  /// Something is left out until its model is here.
  bool waits = false;

  /// The boxes of [rig], each under [name] and its own. [at] takes the feet
  /// of the rig to where they stand.
  void rig(String name, McRig rig, McRigPose pose, String texture, Matrix4 at, {int tint = mcTintNone, double opacity = 1, Glint glint = Glint.none, bool bright = false, Surface? surface}) {
    final Matrix4 model = at * mcRigModelToWorld(rig);
    final Map<String, Matrix4> matrices = mcRigPartMatrices(rig, pose);
    for (final McRigPart part in rig.allParts) {
      final Matrix4? matrix = matrices[part.name];
      if (matrix == null || part.boxes.isEmpty || pose.bare.contains(part.name)) continue;
      parts.add(FigurePart(
        name.isEmpty ? part.name : '$name:${part.name}',
        mesh: mcRigPartMesh(rig, part),
        texture: texture,
        matrix: model * matrix,
        tint: _faded(tint, opacity),
        surface: surface ?? (opacity < 1 ? Surface.mixed : Surface.cut),
        glint: glint,
        bright: bright,
      ));
    }
  }

  void item(String name, NpcItem item, McDisplayPose pose, Matrix4 at, {bool leftHand = false, bool bright = false}) {
    final ModelPieces? pieces = models?.item(item.modelKey, pose, leftHand: leftHand, dye: item.dyedColor);
    if (pieces == null) return;
    if (pieces.missing case final String reason) undrawn.add((item: item.modelKey, reason: reason));
    parts.addAll(pieces.parts(name, at, glint: item.glint, bright: bright));
  }

  /// The block [state] (`oak_stairs[facing=east]`) with its corner at [at].
  void block(String name, String state, Matrix4 at) {
    final ModelPieces? pieces = models?.block(state.startsWith('minecraft:') ? state.substring(10) : state);
    if (pieces == null) return;
    waits = waits || pieces.waits;
    if (pieces.missing case final String reason) undrawn.add((item: state.split('[').first, reason: reason));
    parts.addAll(pieces.parts(name, at));
  }
}
