import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/voxel.dart';

/// The room of the plugin's test: 12 by 16 by 7 blocks from -2 58 -3, or 20
/// wide with the chunk east of it missing.
final class PreviewRoom implements VoxelField {
  PreviewRoom(Object? blocks, {bool missing = false}) : _width = missing ? 20 : 12, complete = !missing {
    for (final (List<int> at, Voxel cell) in previewFills(blocks)) {
      for (int x = at[0]; x <= at[3]; x++) {
        for (int y = at[1]; y <= at[4]; y++) {
          for (int z = at[2]; z <= at[5]; z++) {
            _cells[(x, y, z)] = cell;
          }
        }
      }
    }
  }

  final int _width;
  final Map<(int, int, int), Voxel> _cells = <(int, int, int), Voxel>{};

  @override
  final bool complete;

  @override
  bool contains(int x, int y, int z) => x >= -2 && x < -2 + _width && y >= 58 && y < 74 && z >= -3 && z < 4;

  @override
  Voxel? at(int x, int y, int z) => !contains(x, y, z) || x >= 16 ? null : _cells[(x, y, z)] ?? Voxel.air;
}

/// The boxes of blocks of one kind that a case lists, the later over the
/// earlier ones.
Iterable<(List<int> at, Voxel cell)> previewFills(Object? blocks) => asList(blocks).map((Object? entry) {
  final JsonMap fill = asMap(entry);
  final Voxel cell = Voxel.of(
    (fill['block']! as String).toLowerCase(),
    _boxes(fill['boxes']),
    waterlogged: fill['waterlogged'] == true,
    openBoxes: fill['open'] == null ? null : _boxes(fill['open']),
  );
  return (<int>[for (final Object? edge in asList(fill['at'])) asInt(edge)!], cell);
});

List<VoxelBox> _boxes(Object? json) => <VoxelBox>[
  for (final Object? box in asList(json))
    switch (<double>[for (final Object? edge in asList(box)) asDouble(edge)!]) {
      [final double minX, final double minY, final double minZ, final double maxX, final double maxY, final double maxZ] => (
        minX: minX,
        minY: minY,
        minZ: minZ,
        maxX: maxX,
        maxY: maxY,
        maxZ: maxZ,
      ),
      _ => throw FormatException('No box: $box'),
    },
];
