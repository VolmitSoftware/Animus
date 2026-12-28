/// What terrain drawing needs from the model pack, built once: the baked
/// block models (with the pack's full `blockstates.json` when the site has
/// it, default variants otherwise) and each block's color from above for the
/// tiles of the route map.
library;

import '../../mc/assets/mc_pack_manifest.dart';
import '../../mc/terrain/terrain_models.dart';
import '../../mc/terrain/terrain_tile_image.dart';
import '../model_pack.dart';

final class TerrainAssets {
  TerrainAssets._(this.pack, this.models, {required this.fullStates});

  final ModelPackData pack;
  final TerrainModels models;

  /// False when the site's pack predates `blockstates.json`: stairs, slabs
  /// and fences then draw in their default shape.
  final bool fullStates;

  final Map<String, int> _colors = <String, int>{};

  static const int _unknown = 0x8A8A8A;

  static final Expando<TerrainAssets> _built = Expando<TerrainAssets>('terrain assets');

  /// The assets of [pack], once [load] has built them.
  static TerrainAssets? of(ModelPack pack) => _built[pack];

  /// Loads [pack] and builds the models once. A pack that failed fails here
  /// too, until it is asked for again.
  static Future<TerrainAssets> load(ModelPack pack) async {
    final TerrainAssets? kept = _built[pack];
    if (kept != null) return kept;
    final ModelPackData data = await pack.load();
    final Map<String, Object?>? states = await pack.blockStates();
    return _built[pack] ??= TerrainAssets._(data, TerrainModels(data.resolver, uv: data.manifest.blocks.uv, blockstates: states), fullStates: states != null);
  }

  /// The color [id] shows from above, `0xRRGGBB`.
  int colorOf(String id) => _colors.putIfAbsent(id, () {
        final (String, int)? top = terrainTopTexture(pack.resolver, id);
        final McAtlasEntry? entry = top == null ? null : pack.manifest.blocks.entries[top.$1];
        if (entry == null) return _unknown;
        return terrainMeanColor(pack.blocks.rgba, pack.manifest.blocks.width, entry.x, entry.y, entry.width, entry.height ~/ entry.frames, top!.$2) ?? _unknown;
      });
}
