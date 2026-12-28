/// Meshes of everything a figure is made of, each built once: a mesh that is
/// handed over again stays on the graphics card.
library;

import 'package:block_stage/block_stage.dart';

import '../assets/mc_display_pose.dart';
import '../assets/mc_model_json.dart';
import '../assets/mc_model_resolver.dart';
import '../assets/mc_tint.dart';
import '../assets/mc_uv.dart';
import '../mesh/mc_element_mesher.dart';
import '../mesh/mc_generated_mesher.dart';
import '../rigs/mc_item_layers.dart';
import '../rigs/mc_rig.dart';
import '../rigs/mc_rig_mesher.dart';
import '../terrain/terrain_ground.dart' show meadow;
import '../terrain/terrain_models.dart';

/// A mesh with its texture and its place in the model it belongs to.
typedef ModelPiece = ({Mesh mesh, String texture, Matrix4? place, int tint, bool mixed});

/// What an item or a block is drawn with.
final class ModelPieces {
  const ModelPieces(this.pieces) : missing = null, waits = false;

  /// There is nothing to draw, and [missing] says why.
  const ModelPieces.missing(String this.missing) : pieces = const <ModelPiece>[], waits = false;

  /// The states of the blocks are still on their way.
  const ModelPieces.waiting() : pieces = const <ModelPiece>[], missing = null, waits = true;

  final List<ModelPiece> pieces;
  final String? missing;
  final bool waits;

  /// These pieces as parts of a figure.
  List<FigurePart> parts(String name, Matrix4 at, {bool glint = false, bool bright = false}) => <FigurePart>[
        for (int i = 0; i < pieces.length; i++)
          FigurePart(
            i == 0 ? name : '$name:$i',
            mesh: pieces[i].mesh,
            texture: pieces[i].texture,
            matrix: pieces[i].place == null ? at : at * pieces[i].place!,
            tint: pieces[i].tint,
            surface: pieces[i].mixed ? Surface.mixed : Surface.cut,
            glint: glint ? Glint.item : Glint.none,
            bright: bright,
          ),
      ];
}

final class FigureModels {
  FigureModels({required this.resolver, required this.blocks, required this.items, required this.tile, required this.states});

  final McModelResolver resolver;

  /// Where a texture lies on the sheet of the blocks and on that of the items.
  final McUvLookup blocks, items;

  /// The pixels of a texture, for the outline of a flat item.
  final McPixelSource Function(String texture) tile;

  /// Every state of every block; null until they are there.
  final TerrainModels? Function() states;

  static const int _most = 800;

  final Map<String, ModelPieces> _kept = <String, ModelPieces>{};

  ModelPieces _keep(String key, ModelPieces Function() build) {
    final ModelPieces? kept = _kept[key];
    if (kept != null) return kept;
    final ModelPieces built = build();
    if (built.waits) return built;
    if (_kept.length >= _most) _kept.remove(_kept.keys.first);
    return _kept[key] = built;
  }

  /// The item [id] (`diamond_sword`) as the client's item renderer leaves it
  /// at [pose]: about the origin, a block across at most.
  ModelPieces item(String id, McDisplayPose pose, {bool leftHand = false, int? dye}) => _keep('item:$id:${pose.name}:$leftHand:$dye', () {
        final McItemModelResult found = resolver.resolveItem(id, pose.key);
        if (found is! McItemModelResolved) return ModelPieces.missing((found as McItemModelSprite).reason);
        final bool mixed = mcSeesThrough(id);
        return ModelPieces(<ModelPiece>[
          for (final McItemPart part in found.parts) ..._pieces(part, mcItemDisplayMatrix(part.model, pose, leftHand: leftHand), dye, mixed: mixed),
        ]);
      });

  Iterable<ModelPiece> _pieces(McItemPart part, Matrix4 held, int? dye, {required bool mixed}) sync* {
    final Matrix4 place = part.placement == null ? held : held * part.placement!;
    switch (part) {
      case McItemCodePart(:final List<McItemLayer> layers):
        for (final McItemLayer layer in layers) {
          yield* rigPieces(layer.rig, layer.pose, layer.textureId, place, tint: layer.tint);
        }
      case McItemModelPart(:final McResolvedModel model, :final List<McTintJson> tints):
        final bool ofItems = mcUsesItemAtlas(model);
        final Mesh mesh = model.generated
            ? mcMeshGenerated(
                <McGeneratedLayer>[
                  for (int i = 0; i < model.layers.length; i++)
                    McGeneratedLayer(tile(model.layers[i]), (ofItems ? items : blocks)(model.layers[i]) ?? McUvRect.missing, i < tints.length ? i : null),
                ],
                tint: mcTintLookup(tints, dye: dye),
              )
            : mcMeshElements(model, uv: ofItems ? items : blocks, tint: mcTintLookup(tints, dye: dye));
        if (!mesh.isEmpty) yield (mesh: mesh, texture: ofItems ? mcItemSheet : mcBlockSheet, place: place, tint: mcTintNone, mixed: mixed);
    }
  }

  /// The boxes of [rig] in [pose] with [place] around them.
  static Iterable<ModelPiece> rigPieces(McRig rig, McRigPose pose, String texture, Matrix4 place, {int tint = mcTintNone}) sync* {
    final Map<String, Matrix4> matrices = mcRigPartMatrices(rig, pose);
    for (final McRigPart part in rig.allParts) {
      final Matrix4? matrix = matrices[part.name];
      if (matrix == null || part.boxes.isEmpty) continue;
      yield (mesh: mcRigPartMesh(rig, part), texture: texture, place: place * matrix, tint: tint, mixed: false);
    }
  }

  /// The block [state] (`oak_stairs[facing=east]`, `sand`) with its corner at
  /// the origin, one block across.
  ModelPieces block(String state) => _keep('block:$state', () {
        final String key = state.split('[').first;
        // The usual state of a block is known without the big file.
        final TerrainModels? models = states() ?? (state.contains('[') ? null : usual);
        if (models == null) return const ModelPieces.waiting();
        final List<MeshBuilder> sheets = <MeshBuilder>[for (final GroundSheet _ in TerrainModels.sheets) MeshBuilder()];
        for (final BlockQuad quad in models.of(state).quads) {
          mcAddQuad(sheets[quad.sheet], quad.corners, quad.uvs, colour: quad.colour);
        }
        final List<ModelPiece> pieces = <ModelPiece>[
          for (final (int index, GroundSheet sheet) in TerrainModels.sheets.indexed)
            if (!sheets[index].isEmpty) (mesh: sheets[index].build(), texture: sheet.texture, place: null, tint: mcTintNone, mixed: sheet.seeThrough),
        ];
        return pieces.isEmpty ? ModelPieces.missing('$key has no model') : ModelPieces(pieces);
      });

  /// The usual state of every block, known without the big file of them all.
  late final TerrainModels usual = TerrainModels(resolver, uv: blocks);

  late final Ground _meadow = meadow(usual);

  /// Grass as far as one sees, its surface at 0.
  Ground get grass => _meadow;

  /// A block model no state names, such as `block/item_frame`.
  ModelPieces blockModel(String id) => _keep('model:$id', () {
        final McResolvedModel? model = resolver.resolveModel(id);
        final Mesh? mesh = model == null ? null : mcMeshElements(model, uv: blocks, tint: (int? _) => mcTintNone);
        return mesh == null || mesh.isEmpty
            ? ModelPieces.missing('$id has no model')
            : ModelPieces(<ModelPiece>[(mesh: mesh, texture: mcBlockSheet, place: null, tint: mcTintNone, mixed: false)]);
      });

  static final Map<String, Mesh> _own = <String, Mesh>{};

  /// A model that is not of the game, drawn with one picture of its own.
  /// [signature] names the model and the texture variable it is drawn with.
  static Mesh ownModel(McResolvedModel model, String signature) {
    if (_own.length >= _most) _own.clear();
    return _own.putIfAbsent(signature, () => mcMeshElements(model, uv: (String _) => const McUvRect(0, 0, 1, 1), tint: (int? _) => mcTintNone));
  }
}
