import 'dart:async';

import '../mc/scene/figure_models.dart';
import '../mc/terrain/terrain_models.dart';
import 'model_pack.dart';
import 'terrain/terrain_assets.dart';

final Expando<FigureModels> _built = Expando<FigureModels>('figure models');

/// The meshes made of [pack], one library for all stages. Null until the pack
/// is there. The states of blocks load when the first one asks for them, and
/// the pack tells its listeners when they have come.
FigureModels? figureModelsOf(ModelPack? pack) {
  final ModelPackData? data = pack?.data;
  if (pack == null || data == null) return null;
  return _built[data] ??= FigureModels(
    resolver: data.resolver,
    blocks: data.manifest.blocks.uv,
    items: data.manifest.items.uv,
    tile: data.tile,
    states: () => _states(pack),
  );
}

final Expando<Future<void>> _loads = Expando<Future<void>>('block states');

TerrainModels? _states(ModelPack pack) {
  final TerrainAssets? there = TerrainAssets.of(pack);
  if (there != null) return there.models;
  _loads[pack] ??= TerrainAssets.load(pack).then(
    (TerrainAssets _) => pack.arrived(),
    // A pack that failed says so itself, and Retry reads it again.
    onError: (Object _) => _loads[pack] = null,
  );
  return null;
}
