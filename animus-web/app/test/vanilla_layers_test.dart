import 'package:animus_editor/mc/rigs/mc_rig.dart';
import 'package:animus_editor/mc/rigs/mc_vanilla_layer_pose.dart';
import 'package:animus_editor/mc/rigs/mc_vanilla_layers.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import '../tool/generate_entity_layers.dart' show renderLayers;

Map<String, Object?> _part({List<num> pose = const <num>[0, 0, 0, 0, 0, 0, 1, 1, 1], List<Object?> cubes = const <Object?>[], Map<String, Object?> children = const <String, Object?>{}, bool hidden = false}) =>
    <String, Object?>{'pose': pose, 'cubes': cubes, 'children': children, if (hidden) 'hidden': 1};

Map<String, Object?> _layer(Map<String, Object?> head) => <String, Object?>{
      'w': 64,
      'h': 32,
      'root': _part(children: <String, Object?>{'head': head}),
    };

void main() {
  const Map<String, Object?> plain = <String, Object?>{'o': <num>[-4, 0, 0.5], 's': <num>[8, 2, 1], 'uv': <num>[0, 16]};
  final VanillaLayers layers = VanillaLayers(
    RegExp(r"r'''(.*)'''", dotAll: true).firstMatch(
      renderLayers(<String, Object?>{
        'minecraft:golem#main': _layer(_part(
          pose: const <num>[0, 12, 0, 0, 1.5707963267948966, 0, 2, 2, 2],
          cubes: const <Object?>[
            plain,
            <String, Object?>{...plain, 'm': 1, 'g': <num>[0.25, 0.25, 0.25]},
            <String, Object?>{...plain, 'g': <num>[0, 1, 0], 'f': <String>['north', 'up']},
          ],
          hidden: true,
        )),
        'minecraft:golem#main@sitting': _layer(_part(pose: const <num>[0, 10, 1, 0, 0, 0, 2, 2, 2])),
      }),
    )!.group(1)!,
  );

  test('Should read back each part of a layer with its boxes', () {
    final McRig rig = layers.rig('golem#main')!;
    expect((rig.id, rig.textureWidth, rig.textureHeight), ('golem#main', 64, 32));
    final McRigPart head = rig.part('head')!;
    expect((head.pivot, head.rotationDeg, head.scale), (const Vector3(0, 12, 0), const Vector3(0, 90, 0), 2));
    final [McBox first, McBox second, McBox third] = head.boxes;
    expect((first.origin, first.size, first.u, first.v), (const Vector3(-4, 0, 0.5), const Vector3(8, 2, 1), 0, 16));
    expect((first.mirror, first.inflate, first.grow, first.faces), (false, 0, null, null));
    expect((second.mirror, second.inflate), (true, 0.25));
    expect((third.mirror, third.grow), (false, const Vector3(0, 1, 0)));
    expect(third.faces, <String>{'north', 'up'});
    expect(layers.rig('golem#main'), same(rig), reason: 'its meshes hang on its parts');
  });

  test('Should keep what a layer hides, and a second pose as what it changes', () {
    expect(layers.hides('golem#main'), <String>{'head'});
    final McVanillaLayerPose pose = layers.pose('golem#main@sitting')!;
    expect(pose.rotationsDeg, <String, Vector3>{'head': Vector3.zero});
    expect(pose.offsetsPx, <String, Vector3>{'head': const Vector3(0, -2, 1)});
    expect(pose.shows, <String>{'head'});
    expect(<String>[...pose.hides, ...pose.bares], isEmpty);
  });

  test('Should know nothing of a layer the client does not have', () {
    expect((layers.rig('golem#none'), layers.pose('golem#none@sitting')), (null, null));
    expect(layers.hides('golem#none'), isEmpty);
  });

  test('Should read every layer of the client', () {
    expect(mcVanilla.names.length, greaterThan(270));
    for (final String name in mcVanilla.names) {
      expect(mcVanilla.rig(name)!.part('_root'), isNotNull, reason: name);
    }
  });
}
