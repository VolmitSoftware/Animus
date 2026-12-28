@TestOn('vm')
library;

import 'package:animus_editor/logic/motion/long_leg.dart';
import 'package:animus_editor/logic/motion/maneuver.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/voxel.dart';
import 'package:animus_editor/mc/terrain/ground_voxels.dart';
import 'package:animus_editor/mc/terrain/terrain_models.dart';
import 'package:test/test.dart';

import 'support/terrain_land.dart';

const MovementProfile _walker = MovementProfile(
  modes: <PathMode>{PathMode.walk},
  width: .6,
  height: 1.8,
  stepHeight: .6,
  jumpHeight: 1.25,
  maximumFall: 3,
  diagonals: true,
  climbs: true,
  opensDoors: true,
);

void main() {
  late final TerrainModels models = packBlocks();
  TerrainVoxels world(String Function(int x, int y, int z) state) => TerrainVoxels(landOf(2, state), models);

  test('should read shape, fluid, danger and doors of a block', () {
    String at(int x, int y, int z) => switch ((x, y)) {
      (1, 4) => 'minecraft:oak_door[facing=east,half=lower,hinge=left,open=false]',
      (2, 4) => 'minecraft:water',
      (3, 4) => 'minecraft:oak_fence_gate[facing=north,open=false]',
      (4, 4) => 'minecraft:oak_trapdoor[facing=north,half=bottom,open=false]',
      (5, 4) => 'minecraft:oak_trapdoor[facing=north,half=top,open=false]',
      (6, 4) => 'minecraft:oak_door[facing=east,half=lower,hinge=left,open=true]',
      (7, 4) => 'minecraft:magma_block',
      (_, < 4) => 'minecraft:stone',
      _ => 'minecraft:air',
    };
    final TerrainVoxels blocks = world(at);
    expect(blocks.at(1, 4, 1)!.whenOpen.boxes.single.maxZ, .1875);
    expect(blocks.at(2, 4, 1)!.water, isTrue);
    expect(blocks.at(3, 4, 1)!.boxes.single.maxY, 1.5);
    expect(blocks.at(3, 4, 1)!.whenOpen.boxes, isEmpty);
    expect(blocks.at(4, 4, 1)!.opened, isNull);
    expect(blocks.at(5, 4, 1)!.opened, isNotNull);
    expect(blocks.at(6, 4, 1)!.opened, isNull);
    expect(blocks.at(7, 4, 1)!.hazard, isTrue);
    expect(blocks.at(8, 3, 1)!.boxes, Voxel.solid.boxes);
    expect(blocks.at(8, 4, 1)!.boxes, isEmpty);
    expect(blocks.at(-1, 4, 1), isNull);
    expect(blocks.loaded(0, 0, 1, 1), isTrue);
    expect(blocks.loaded(0, 0, 2, 1), isFalse);
  }, skip: withoutBlocks);

  test('should lead a walker round a wall and through a door', () {
    String at(int x, int y, int z) => y < 4 ? 'minecraft:stone' : (x == 12 && y < 7 && z != 20 ? 'minecraft:stone' : 'minecraft:air');
    final WalkedLeg leg = walkLeg(world(at), const Place(8.5, 4, 8.5), const Place(16.5, 4, 8.5), _walker);
    expect(leg.end, LegEnd.goal);
    expect(leg.walks.fold<double>(0, (double sum, PathWalk walk) => sum + walk.length), greaterThan(20));
  }, skip: withoutBlocks);
}
