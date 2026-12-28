@TestOn('vm')
library;

import 'dart:io';

import 'package:animus_editor/logic/terrain/terrain_data.dart';
import 'package:animus_editor/mc/terrain/block_boxes.dart';
import 'package:animus_editor/mc/terrain/terrain_models.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/terrain_land.dart';

/// The places where a side of a box lies, in order.
List<double> _edges(Iterable<Bounds3> boxes, double Function(Vector3) axis) => <double>{
  for (final Bounds3 each in boxes)
    for (final Vector3 at in <Vector3>[each.min, each.max]) (axis(at) * 1e4).round() / 1e4,
}.toList()..sort();

/// Whether two lists of boxes fill the same space, however it is cut.
bool _same(List<Bounds3> a, List<Bounds3> b) {
  final Iterable<Bounds3> all = a.followedBy(b);
  final List<double> xs = _edges(all, (Vector3 at) => at.x), ys = _edges(all, (Vector3 at) => at.y), zs = _edges(all, (Vector3 at) => at.z);
  for (int i = 1; i < xs.length; i++) {
    for (int j = 1; j < ys.length; j++) {
      for (int k = 1; k < zs.length; k++) {
        final Vector3 middle = Vector3((xs[i - 1] + xs[i]) / 2, (ys[j - 1] + ys[j]) / 2, (zs[k - 1] + zs[k]) / 2);
        bool within(Bounds3 box) => box.overlaps(Bounds3(middle, middle));
        if (a.any(within) != b.any(within)) return false;
      }
    }
  }
  return true;
}

List<Bounds3> _boxes(String text) {
  final List<double> at = <double>[for (final String each in text.split(' ').where((String each) => each.isNotEmpty)) double.parse(each) / 16];
  return <Bounds3>[for (int i = 0; i < at.length; i += 6) Bounds3(Vector3(at[i], at[i + 1], at[i + 2]), Vector3(at[i + 3], at[i + 4], at[i + 5]))];
}

String _told(List<Bounds3> boxes) => boxes.map((Bounds3 each) => '${each.min * 16} ${each.max * 16}').join(', ');

void main() {
  List<Bounds3> of(String state) => blockBoxes(TerrainBlockState.parse(state), const <Bounds3>[Bounds3(Vector3.zero, Vector3(1, 1, 1))]);

  test('A fence holds back what jumps and an open gate nothing', () {
    expect(of('minecraft:oak_fence[north=true]').map((Bounds3 each) => each.max.y), everyElement(1.5));
    expect(of('minecraft:oak_fence_gate[facing=east,open=false]').single.size.x, closeTo(.25, 1e-9));
    expect(of('minecraft:oak_fence_gate[facing=east,open=true]'), isEmpty);
  });

  test('Signs, torches and buttons are walked through, a block without a rule is its model', () {
    for (final String each in const <String>['oak_sign', 'wall_torch', 'stone_button', 'lever']) {
      expect(of('minecraft:$each'), isEmpty, reason: each);
    }
    expect(of('minecraft:stone'), hasLength(1));
    expect(of('minecraft:packed_mud').single.max.y, 1);
    expect(of('minecraft:mud').single.max.y, 14 / 16);
  });

  test('Every block has the shape it has in the game', () {
    final TerrainModels models = packBlocks();
    final List<String> wrong = <String>[];
    List<String> blocks = const <String>[];
    int read = 0;
    for (final String line in File('test/fixtures/block_shapes.txt').readAsLinesSync()) {
      if (line.startsWith('#')) continue;
      if (line.startsWith('@')) {
        blocks = line.substring(2).split(' ');
        continue;
      }
      final int cut = line.indexOf('|');
      final List<Bounds3> game = _boxes(line.substring(cut + 1));
      for (final String block in blocks) {
        read++;
        final String state = 'minecraft:$block${cut == 0 ? '' : '[${line.substring(0, cut)}]'}';
        final List<Bounds3> ours = models.of(state).solid;
        if (!_same(ours, game)) wrong.add('$state is ${_told(ours)}, in the game ${_told(game)}');
      }
    }
    expect(read, greaterThan(10000));
    expect(wrong, isEmpty);
  }, skip: withoutBlocks);
}
