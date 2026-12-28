/// What bodies stand on and bump into: the parts of a block's model, and the
/// game's own shape where that is another one.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/terrain/terrain_data.dart';
import '../assets/mc_model_resolver.dart';

/// The upright parts of [model], turned by [turn] about the block's middle.
List<Bounds3> modelParts(McResolvedModel model, Matrix4? turn) => <Bounds3>[
  for (final McResolvedElement each in model.elements)
    if (each.rotation == null)
      switch (Bounds3(Vector3(each.from[0], each.from[1], each.from[2]) * (1 / 16), Vector3(each.to[0], each.to[1], each.to[2]) * (1 / 16))) {
        final Bounds3 box => turn == null ? box : Bounds3.around(<Vector3>[turn.apply(box.min), turn.apply(box.max)]),
      },
];

final RegExp _passable = RegExp(r'(^|_)(torch|sign|pressure_plate|button)$|^(lever|tripwire_hook|nether_portal|small_dripleaf)$');

/// Whole cubes whose models are made of planes or drawn by a renderer.
final RegExp _cube = RegExp(r'^(mangrove_roots|barrier|chorus_flower|mushroom_stem)$|_mushroom_block$|shulker_box$');

const String _head = '4 0 4 12 8 12';
const String _smallChest = '1 0 1 15 14 15';

/// Thinner parts are pictures, not bodies.
const double _plane = .001;

/// In sixteenths, by the last words of the id.
const Map<String, String> _always = <String, String>{
  'cactus': '1 0 1 15 15 15',
  'repeater': '0 0 0 16 2 16',
  'comparator': '0 0 0 16 2 16',
  'lily_pad': '1 0 1 15 1.5 15',
  'brewing_stand': '1 0 1 15 2 15 7 2 7 9 14 9',
  'dragon_egg': '1 0 1 15 16 15',
  'ender_chest': _smallChest,
  'flower_pot': '5 0 5 11 6 11',
  'piglin_head': '3 0 3 13 8 13',
  'skull': _head,
  'zombie_head': _head,
  'player_head': _head,
  'creeper_head': _head,
  'dragon_head': _head,
  'dried_ghast': '3 0 3 13 10 13',
  'conduit': '5 5 5 11 11 11',
  'bamboo': '6.5 0 6.5 9.5 16 9.5',
  'scaffolding': '0 0 0 2 16 2 0 0 14 2 16 16 14 0 0 16 16 2 14 0 14 16 16 16 0 14 0 16 16 16',
  'lectern': '0 0 0 16 2 16 4 2 4 12 14 12',
  'campfire': '0 0 0 16 7 16',
  'composter': '0 0 0 16 2 16 0 2 0 2 16 16 2 2 0 16 16 2 2 2 14 16 16 16 14 2 2 16 16 14',
  'honey_block': '1 0 1 15 15 15',
  'sculk_shrieker': '0 0 0 16 8 16',
  'golem_statue': '3 0 3 13 14 13',
  'azalea': '6 0 6 10 16 10 0 8 0 16 16 16',
  'decorated_pot': '1 0 1 15 16 15',
};

/// For a block looking or hanging north.
const Map<String, String> _facing = <String, String>{
  'ladder': '0 0 13 16 16 16',
  'wall_hanging_sign': '0 14 6 16 16 10',
  'piglin_wall_head': '3 4 8 13 12 16',
  'wall_skull': '4 4 8 12 12 16',
  'wall_head': '4 4 8 12 12 16',
};

/// For a block standing on the ground; the others hang from a side.
const Map<String, String> _grown = <String, String>{
  'ice_crystal': '3 0 3 13 7 13',
  'amethyst_cluster': '3 0 3 13 7 13',
  'large_amethyst_bud': '3 0 3 13 5 13',
  'medium_amethyst_bud': '3 0 3 13 4 13',
  'small_amethyst_bud': '4 0 4 12 3 12',
  'end_rod': '6 0 6 10 16 10',
  'lightning_rod': '6 0 6 10 16 10',
  'chain': '6.5 0 6.5 9.5 16 9.5',
};

const Map<String, String> _bell = <String, String>{'ceiling': '7 13 7 9 16 9', 'single_wall': '7 13 0 9 15 13', 'double_wall': '7 13 0 9 15 16'};
const List<String> _candles = <String>['7 0 7 9 6 9', '5 0 6 11 6 9', '5 0 6 10 6 11', '5 0 5 11 6 10'];
const List<String> _pickles = <String>['6 0 6 10 6 10', '3 0 3 13 6 13', '2 0 2 14 6 14', '2 0 2 14 7 14'];
const Map<String, double> _spike = <String, double>{'base': 2, 'middle': 3, 'frustum': 4, 'tip': 5, 'tip_merge': 5};

List<Bounds3> _read(String text) {
  final List<double> at = <double>[for (final String each in text.split(' ')) double.parse(each) / 16];
  return <Bounds3>[for (int i = 0; i < at.length; i += 6) Bounds3(Vector3(at[i], at[i + 1], at[i + 2]), Vector3(at[i + 3], at[i + 4], at[i + 5]))];
}

List<Bounds3> _turned(List<Bounds3> boxes, Vector3 Function(Vector3) turn) => <Bounds3>[
  for (final Bounds3 each in boxes) Bounds3.around(<Vector3>[turn(each.min), turn(each.max)]),
];

/// [boxes] made for the north, seen to [side].
List<Bounds3> _looking(List<Bounds3> boxes, String? side) => switch (side) {
  'east' => _turned(boxes, (Vector3 at) => Vector3(1 - at.z, at.y, at.x)),
  'south' => _turned(boxes, (Vector3 at) => Vector3(1 - at.x, at.y, 1 - at.z)),
  'west' => _turned(boxes, (Vector3 at) => Vector3(at.z, at.y, 1 - at.x)),
  _ => boxes,
};

/// [boxes] made for the ground, growing to [side] or along an axis.
List<Bounds3> _growing(List<Bounds3> boxes, String? side) => switch (side) {
  'down' => _turned(boxes, (Vector3 at) => Vector3(at.x, 1 - at.y, at.z)),
  'north' || 'z' => _turned(boxes, (Vector3 at) => Vector3(at.x, at.z, 1 - at.y)),
  'south' => _turned(boxes, (Vector3 at) => Vector3(at.x, at.z, at.y)),
  'east' || 'x' => _turned(boxes, (Vector3 at) => Vector3(at.y, at.x, at.z)),
  'west' => _turned(boxes, (Vector3 at) => Vector3(1 - at.y, at.x, at.z)),
  _ => boxes,
};

/// A post with arms to the sides a block is joined to, by half its width.
List<Bounds3> _cross(Map<String, String> state, {required double? post, required double arm, double height = 1}) {
  bool to(String side) => !const <String?>{null, 'false', 'none'}.contains(state[side]);
  final double near = .5 - arm, far = .5 + arm;
  return <Bounds3>[
    if (post != null) Bounds3(Vector3(.5 - post, 0, .5 - post), Vector3(.5 + post, height, .5 + post)),
    if (to('north')) Bounds3(Vector3(near, 0, 0), Vector3(far, height, far)),
    if (to('south')) Bounds3(Vector3(near, 0, near), Vector3(far, height, 1)),
    if (to('west')) Bounds3(Vector3(0, 0, near), Vector3(far, height, far)),
    if (to('east')) Bounds3(Vector3(near, 0, near), Vector3(1, height, far)),
  ];
}

String? _byName(Map<String, String> shapes, String key) {
  for (final MapEntry<String, String> each in shapes.entries) {
    if (key == each.key || key.endsWith('_${each.key}')) return each.value;
  }
  return null;
}

/// The boxes of [state], whose model has the [parts].
List<Bounds3> blockBoxes(TerrainBlockState state, List<Bounds3> parts) {
  final String key = state.key;
  final Map<String, String> of = state.properties;
  int count(String property) => int.tryParse(of[property] ?? '') ?? 1;
  final String? facing = of['facing'];

  if (key.startsWith('potted_')) return _read(_always['flower_pot']!);
  final String? hung = _byName(_facing, key);
  if (hung != null) return _looking(_read(hung), facing);
  if (_passable.hasMatch(key)) return const <Bounds3>[];
  if (_cube.hasMatch(key)) return const <Bounds3>[Bounds3(Vector3.zero, Vector3(1, 1, 1))];
  final String? grown = _byName(_grown, key);
  if (grown != null) return _growing(_read(grown), of['axis'] ?? facing);
  final String? always = _byName(_always, key);
  if (always != null) return _read(always);

  if (key.endsWith('_fence')) return _cross(of, post: 2 / 16, arm: 2 / 16, height: 1.5);
  if (key.endsWith('_wall')) return _cross(of, post: of['up'] == 'false' ? null : 4 / 16, arm: 3 / 16, height: 1.5);
  if (key.endsWith('_bars')) return _cross(of, post: 1 / 16, arm: 1 / 16);
  if (key.endsWith('_fence_gate')) return of['open'] == 'true' ? const <Bounds3>[] : _looking(_read('0 0 6 16 24 10'), facing);
  if (key.endsWith('candle')) return _read(_candles[count('candles').clamp(1, 4) - 1]);
  if (key.endsWith('chest')) {
    return _looking(
      _read(switch (of['type']) {
        'left' => '1 0 1 16 14 15',
        'right' => '0 0 1 15 14 15',
        _ => _smallChest,
      }),
      facing,
    );
  }
  switch (key) {
    case 'soul_sand' || 'mud':
      return _read('0 0 0 16 14 16');
    case 'snow':
      final double top = (count('layers') - 1) / 8;
      return top <= 0 ? const <Bounds3>[] : <Bounds3>[Bounds3(Vector3.zero, Vector3(1, top, 1))];
    case 'water_cauldron' || 'lava_cauldron' || 'powder_snow_cauldron':
      // The last part is what the cauldron holds.
      return parts.sublist(0, math.max(0, parts.length - 1));
    case 'turtle_egg':
      return _read(count('eggs') == 1 ? '3 0 3 12 7 12' : '1 0 1 15 7 15');
    case 'sea_pickle':
      return _read(_pickles[count('pickles').clamp(1, 4) - 1]);
    case 'bell':
      final String? held = _bell[of['attachment']];
      return _looking(_read(held == null ? '0 0 4 16 16 12' : '4 4 4 12 6 12 5 6 5 11 13 11 $held'), facing);
    case 'icicle' || 'pointed_dripstone' || 'sulfur_spike':
      final double edge = _spike[of['thickness']] ?? 5;
      final Bounds3 spike = Bounds3(Vector3(edge / 16, 0, edge / 16), Vector3(1 - edge / 16, of['thickness'] == 'tip' ? 11 / 16 : 1, 1 - edge / 16));
      return _growing(<Bounds3>[spike], of['vertical_direction']);
    case 'big_dripleaf':
      return switch (of['tilt']) {
        'full' => const <Bounds3>[],
        'partial' => _read('0 11 0 16 13 16'),
        _ => _read('0 11 0 16 15 16'),
      };
    case 'chorus_plant':
      return <Bounds3>[
        ..._read('3 3 3 13 13 13'),
        for (final String side in Face.values.map((Face each) => each.name))
          if (of[side] == 'true') ..._growing(_read('3 13 3 13 16 13'), side),
      ];
    case 'pale_moss_carpet':
      return of['bottom'] == 'false' ? const <Bounds3>[] : _read('0 0 0 16 1 16');
  }
  return <Bounds3>[
    for (final Bounds3 each in parts)
      if (each.size case Vector3(:final double x, :final double y, :final double z) when x > _plane && y > _plane && z > _plane) each,
  ];
}
