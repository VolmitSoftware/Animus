@TestOn('vm')
library;

import 'dart:math' as math;

import 'package:animus_editor/mc/assets/mc_model_resolver.dart';
import 'package:animus_editor/mc/assets/mc_model_store.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart';
import 'package:animus_editor/mc/terrain/terrain_ground.dart';
import 'package:animus_editor/mc/terrain/terrain_models.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/terrain_land.dart';

Map<String, Object?> _face(String side) => <String, Object?>{'texture': '#all', 'cullface': side};

Map<String, Object?> _box(List<num> from, List<num> to) => <String, Object?>{
      'from': from,
      'to': to,
      'faces': <String, Object?>{for (final String side in <String>['down', 'up', 'north', 'south', 'west', 'east']) side: _face(side)},
    };

final Map<String, Object?> _models = <String, Object?>{
  'block/cube_all': <String, Object?>{
    'elements': <Object?>[
      _box(<num>[0, 0, 0], <num>[16, 16, 16]),
    ],
  },
  'block/dirt': <String, Object?>{'parent': 'block/cube_all', 'textures': <String, Object?>{'all': 'block/dirt'}},
  'block/stone': <String, Object?>{'parent': 'block/cube_all', 'textures': <String, Object?>{'all': 'block/stone'}},
  'block/glass': <String, Object?>{'parent': 'block/cube_all', 'textures': <String, Object?>{'all': 'block/glass'}},
  'block/slab': <String, Object?>{
    'textures': <String, Object?>{'all': 'block/stone'},
    'elements': <Object?>[
      _box(<num>[0, 0, 0], <num>[16, 8, 16]),
    ],
  },
  'block/slab_top': <String, Object?>{
    'textures': <String, Object?>{'all': 'block/stone'},
    'elements': <Object?>[
      _box(<num>[0, 8, 0], <num>[16, 16, 16]),
    ],
  },
  // A step: one face that culls against north only.
  'block/step': <String, Object?>{
    'textures': <String, Object?>{'all': 'block/stone'},
    'elements': <Object?>[
      <String, Object?>{
        'from': <num>[0, 0, 0],
        'to': <num>[16, 16, 8],
        'faces': <String, Object?>{'north': _face('north')},
      },
    ],
  },
  'block/post': <String, Object?>{
    'textures': <String, Object?>{'all': 'block/stone'},
    'elements': <Object?>[
      _box(<num>[6, 0, 6], <num>[10, 16, 10]),
    ],
  },
  'block/arm': <String, Object?>{
    'textures': <String, Object?>{'all': 'block/stone'},
    'elements': <Object?>[
      _box(<num>[7, 12, 0], <num>[9, 15, 9]),
    ],
  },
  'block/water': <String, Object?>{'textures': <String, Object?>{'particle': 'block/water_still'}},
};

final Map<String, Object?> _states = <String, Object?>{
  'stone': <String, Object?>{'variants': <String, Object?>{'': <String, Object?>{'model': 'block/stone'}}},
  'dirt': <String, Object?>{'variants': <String, Object?>{'': <String, Object?>{'model': 'block/dirt'}}},
  'glass': <String, Object?>{'variants': <String, Object?>{'': <String, Object?>{'model': 'block/glass'}}},
  'water': <String, Object?>{'variants': <String, Object?>{'': <String, Object?>{'model': 'block/water'}}},
  'stone_slab': <String, Object?>{
    'variants': <String, Object?>{
      'type=bottom': <String, Object?>{'model': 'block/slab'},
      'type=top': <String, Object?>{'model': 'block/slab_top'},
      'type=double': <String, Object?>{'model': 'block/stone'},
    },
  },
  'step': <String, Object?>{
    'variants': <String, Object?>{
      'facing=north': <String, Object?>{'model': 'block/step'},
      'facing=east': <String, Object?>{'model': 'block/step', 'y': 90},
    },
  },
  'fence': <String, Object?>{
    'multipart': <Object?>[
      <String, Object?>{'apply': <String, Object?>{'model': 'block/post'}},
      <String, Object?>{'when': <String, Object?>{'north': 'true'}, 'apply': <String, Object?>{'model': 'block/arm'}},
      <String, Object?>{
        'when': <String, Object?>{
          'OR': <Object?>[
            <String, Object?>{'east': 'true'},
            <String, Object?>{'west': 'true'},
          ],
        },
        'apply': <String, Object?>{'model': 'block/arm', 'y': 90},
      },
    ],
  },
};

TerrainModels _models0() => TerrainModels(
      McModelResolver(McJsonModelStore.fromJson(<String, Object?>{'models': _models, 'items': <String, Object?>{}, 'blockstates': <String, Object?>{}})),
      uv: (String id) => const McUvRect(0, 0, 1, 1),
      blockstates: _states,
    );

/// Blocks in a row from the origin, with nothing around them.
final class _Row implements BlockVolume {
  _Row(this.states);

  final TerrainModels models = _models0();
  final List<String> states;

  @override
  StageBlock? blockAt(int x, int y, int z) => y == 0 && z == 0 && x >= 0 && x < states.length ? models.of(states[x]) : null;
}

/// The sides that are drawn of [states] in a row, on the [sheet] or on all.
int _sides(List<String> states, {int? sheet}) {
  final Ground ground = Ground(blocks: _Row(states), box: BlockBox(0, 0, 0, states.length, 1, 1), sheets: TerrainModels.sheets);
  int sum = 0;
  for (final GroundPart part in ground.parts) {
    for (final MapEntry<int, Mesh> mesh in ground.meshesOf(part).entries) {
      if (sheet == null || mesh.key == sheet) sum += mesh.value.quadCount;
    }
  }
  return sum;
}

double _top(StageBlock block) => <double>[for (final BlockQuad quad in block.quads) for (int i = 1; i < 12; i += 3) quad.corners[i]].reduce(math.max);

/// Chunks of [side] by [side] from the origin whose blocks [stateAt] gives,
/// from height 0 to 16.
void main() {
  group('blocks', () {
    test('should hide the sides between two stones', () {
      expect(_sides(<String>['minecraft:stone']), 6);
      expect(_sides(<String>['minecraft:stone', 'minecraft:stone']), 10);
    });

    test('should let glass hide glass but not stone', () {
      expect(_sides(<String>['minecraft:glass', 'minecraft:glass']), 10);
      expect(_sides(<String>['minecraft:stone', 'minecraft:glass']), 11);
    });

    test('should pick a slab by its type, which never hides a neighbour unless it is double', () {
      final TerrainModels models = _models0();
      expect(_top(models.of('minecraft:stone_slab[type=bottom]')), 0.5);
      expect(_top(models.of('minecraft:stone_slab[type=top]')), 1);
      expect(_sides(<String>['minecraft:stone_slab[type=bottom]', 'minecraft:stone']), 11);
      expect(_sides(<String>['minecraft:stone_slab[type=double]', 'minecraft:stone']), 10);
    });

    test('should give a state without its properties their usual values', () {
      expect(_top(_models0().of('minecraft:stone_slab')), 0.5);
    });

    test('should turn the side that hides with a turned block', () {
      final TerrainModels models = _models0();
      expect(models.of('minecraft:step[facing=north]').quads.single.cull, Face.north);
      expect(models.of('minecraft:step[facing=east]').quads.single.cull, Face.east);
    });

    test('should add every part of a multipart block whose condition holds', () {
      final TerrainModels models = _models0();
      expect(models.of('minecraft:fence[east=false,north=false,west=false]').quads, hasLength(6));
      expect(models.of('minecraft:fence[east=false,north=true,west=false]').quads, hasLength(12));
      expect(models.of('minecraft:fence[east=true,north=true,west=false]').quads, hasLength(18));
      expect(models.of('minecraft:fence[east=true]').full, isFalse);
    });

    test('should draw water with a lowered surface that mixes, and none between two waters', () {
      final StageBlock water = _models0().of('minecraft:water[level=0]');
      expect(_top(water), terrainFluidTop);
      expect(water.quads.every((BlockQuad quad) => TerrainModels.sheets[quad.sheet].seeThrough), isTrue);
      expect(_sides(<String>['minecraft:water[level=0]']), 6);
      expect(_sides(<String>['minecraft:water[level=0]', 'minecraft:water[level=0]']), 10);
      expect(_top(_models0().of('minecraft:water[level=0]', above: true)), 1);
    });

    test('should fall back to the usual state in a pack without the file of all states', () {
      final TerrainModels models = TerrainModels(
        McModelResolver(McJsonModelStore.fromJson(<String, Object?>{'models': _models, 'items': <String, Object?>{}, 'blockstates': _states})),
        uv: (String id) => const McUvRect(0, 0, 1, 1),
      );
      expect(models.of('minecraft:stone').full, isTrue);
      expect(models.of('minecraft:air').quads, isEmpty);
    });
  });

  group('the ground of a server', () {
    String hill(int x, int y, int z) => y < 4 || (y < 8 && x == 20 && z == 20) ? 'minecraft:stone' : 'minecraft:air';

    test('should have the block of the NPC at its origin and reach as far as its chunks', () {
      final TerrainGround ground = TerrainGround(landOf(2, hill), _models0(), x: 16, y: 4, z: 16);
      // One more on each side for the walls of the land around.
      expect((ground.box.minX, ground.box.minY, ground.box.minZ), (-17, -4, -17));
      expect((ground.box.maxX, ground.box.maxZ), (17, 17));
      expect(ground.blockAt(4, 3, 4)?.full, isTrue);
      expect(ground.blockAt(0, 0, 0), isNull);
      expect(ground.blockAt(0, -1, 0)?.full, isTrue);
    });

    test('should go on around the chunks with the block and the height of the nearest edge', () {
      final TerrainGround ground = TerrainGround(landOf(2, hill), _models0(), x: 16, y: 4, z: 16);
      expect(ground.surface, 'stone');
      expect(ground.edge, 0);
      expect(ground.blockAt(40, -1, 0)?.full, isTrue);
      expect(ground.blockAt(40, 0, 0), isNull);
      expect(ground.build().plain!.y, 0);
    });

    test('should close the side of the land around where the ground is lower at the edge', () {
      String pit(int x, int y, int z) => y < (x < 3 ? 2 : 4) ? 'minecraft:stone' : 'minecraft:air';
      final Ground ground = TerrainGround(landOf(1, pit), _models0(), x: 8, y: 4, z: 8).build();
      expect(ground.plain!.y, 0);
      final Set<(double, double)> walls = <(double, double)>{
        for (final GroundPart part in ground.parts)
          for (final Mesh mesh in ground.meshesOf(part).values)
            for (int quad = 0; quad < mesh.quadCount; quad++)
              if (<Vector3>[for (int corner = 0; corner < 4; corner++) mesh.corner(quad, corner)] case final List<Vector3> corners when corners.every((Vector3 each) => each.x == -8))
                for (final Vector3 each in corners) (each.y, each.x),
      };
      expect(walls, containsAll(<(double, double)>[(-2, -8), (0, -8)]));
    });

    test('should be stone below what was sent, so that no side is open', () {
      expect(TerrainGround(landOf(1, hill), _models0(), x: 8, y: 4, z: 8).blockAt(0, -20, 0)?.full, isTrue);
    });
  });
}
