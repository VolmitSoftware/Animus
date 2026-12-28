import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/logic/terrain/terrain_data.dart';
import 'package:animus_editor/logic/terrain/terrain_volume.dart';
import 'package:animus_editor/mc/assets/mc_model_resolver.dart';
import 'package:animus_editor/mc/assets/mc_model_store.dart';
import 'package:animus_editor/mc/terrain/terrain_models.dart';

/// [side] by [side] chunks from the origin, 16 blocks high.
TerrainVolume landOf(int side, String Function(int x, int y, int z) stateAt) => TerrainVolume.of(0, 0, 0, side * 16, 16, side * 16, <TerrainSlice>[
  for (int cz = 0; cz < side; cz++)
    for (int cx = 0; cx < side; cx++)
      () {
        final List<String> palette = <String>['minecraft:air'];
        final List<int> cells = <int>[
          for (int y = 0; y < 16; y++)
            for (int z = 0; z < 16; z++)
              for (int x = 0; x < 16; x++)
                () {
                  final String state = stateAt(cx * 16 + x, y, cz * 16 + z);
                  if (!palette.contains(state)) palette.add(state);
                  return palette.indexOf(state);
                }(),
        ];
        return TerrainSlice.fromJson(<String, Object?>{
          'world': 'w', 'cx': cx, 'cz': cz, 'y': 0, 'height': 16, 'status': 'ok', 'hash': 'h', 'palette': palette, 'bits': 4, //
          'data': base64.encode(terrainPack(cells, 4)),
        })!;
      }(),
]);

const String _pack = '../web/web/assets/mc/26.4.1';

/// Why the blocks of the game are not here, or false.
final Object withoutBlocks = File('$_pack/blockstates.json').existsSync() ? false : 'no model pack extracted in $_pack';

/// The blocks of the extracted model pack.
TerrainModels packBlocks() => TerrainModels(
  McModelResolver(McJsonModelStore.fromJson(jsonDecode(File('$_pack/models.json').readAsStringSync()) as Map<String, Object?>)),
  uv: (String _) => null,
  blockstates: jsonDecode(File('$_pack/blockstates.json').readAsStringSync()) as Map<String, Object?>,
);
