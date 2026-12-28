/// The box models of the client by `ModelLayerLocation` without the namespace
/// (`zombie#main`). The mesh root is the part `_root`.
library;

import 'dart:convert';

import 'package:block_stage/block_stage.dart';

import 'mc_rig.dart';
import 'mc_vanilla_layer_pose.dart';
import 'mc_vanilla_layers.g.dart';

final VanillaLayers mcVanilla = VanillaLayers(mcVanillaLayerText);

/// Reads what `tool/generate_entity_layers.dart` writes: numbers in a row, with
/// the usual ones at the end left out.
final class VanillaLayers {
  VanillaLayers(String text) : _all = jsonDecode(text) as Map<String, Object?>;

  final Map<String, Object?> _all;
  final Map<String, McRig> _rigs = <String, McRig>{};
  final Map<String, Set<String>> _hides = <String, Set<String>>{};
  final Map<String, McVanillaLayerPose> _posed = <String, McVanillaLayerPose>{};

  late final Map<String, Object?> _layers = _all['layers']! as Map<String, Object?>, _hidden = _all['hidden']! as Map<String, Object?>, _poses = _all['poses']! as Map<String, Object?>;

  Iterable<String> get names => _layers.keys;

  /// A layer as the client builds it and poses it at rest. The same one is
  /// given again: its meshes hang on its parts.
  McRig? rig(String layer) {
    final Object? found = _layers[layer];
    if (found is! List<Object?>) return null;
    return _rigs[layer] ??= McRig(id: layer, textureWidth: found[0]! as int, textureHeight: found[1]! as int, heightBlocks: 0, parts: <McRigPart>[_part(found[2])]);
  }

  /// The parts a layer hides at rest (`ModelPart.visible`), such as the chests
  /// of a donkey without one.
  Set<String> hides(String layer) => _hides[layer] ??= _names(_hidden[layer]);

  /// A second pose of a layer, `zombie#main@name`, as changes from its rest pose.
  McVanillaLayerPose? pose(String name) {
    final Object? found = _poses[name];
    if (found is! List<Object?>) return null;
    return _posed[name] ??= McVanillaLayerPose(
      rotationsDeg: _places(_at(found, 0)),
      offsetsPx: _places(_at(found, 1)),
      hides: _names(_at(found, 2)),
      shows: _names(_at(found, 3)),
      bares: _names(_at(found, 4)),
    );
  }

  static McRigPart _part(Object? value) {
    final List<Object?> part = value! as List<Object?>, pose = part[1]! as List<Object?>;
    return McRigPart(
      name: part[0]! as String,
      pivot: _vector(pose, 0),
      rotationDeg: pose.length > 3 ? _vector(pose, 3) : Vector3.zero,
      scale: _number(_at(pose, 6)) ?? 1,
      boxes: <McBox>[for (final Object? box in _list(_at(part, 2))) _box(box! as List<Object?>)],
      children: <McRigPart>[for (final Object? child in _list(_at(part, 3))) _part(child)],
    );
  }

  static McBox _box(List<Object?> box) {
    final Object? grown = _at(box, 8), faces = _at(box, 10);
    return McBox(
      origin: _vector(box, 0),
      size: _vector(box, 3),
      u: _number(box[6])!,
      v: _number(box[7])!,
      inflate: _number(grown) ?? 0,
      grow: grown is List<Object?> ? _vector(grown, 0) : null,
      mirror: _at(box, 9) == 1,
      faces: faces == null ? null : _names(faces),
    );
  }

  static Object? _at(List<Object?> list, int index) => index < list.length ? list[index] : null;
  static List<Object?> _list(Object? value) => value is List<Object?> ? value : const <Object?>[];
  static double? _number(Object? value) => value is num ? value.toDouble() : null;
  static Vector3 _vector(List<Object?> numbers, int from) => Vector3(_number(numbers[from])!, _number(numbers[from + 1])!, _number(numbers[from + 2])!);
  static Set<String> _names(Object? value) => <String>{for (final Object? each in _list(value)) each! as String};
  static Map<String, Vector3> _places(Object? value) => <String, Vector3>{
        if (value is Map<String, Object?>)
          for (final MapEntry<String, Object?> each in value.entries) each.key: _vector(each.value! as List<Object?>, 0),
      };
}
