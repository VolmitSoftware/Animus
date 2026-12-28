import '../rigs/mc_rigs.dart' show mcSteveTexture;
import '../scene/figure_models.dart';

/// The [pieces] of a player head with the texture [skin] instead of the one
/// the client has for nobody.
ModelPieces wornHead(ModelPieces pieces, String? skin) => skin == null || pieces.pieces.isEmpty
    ? pieces
    : ModelPieces(<ModelPiece>[
        for (final ModelPiece piece in pieces.pieces)
          piece.texture == mcSteveTexture ? (mesh: piece.mesh, texture: skin, place: piece.place, tint: piece.tint, mixed: piece.mixed) : piece,
      ]);
