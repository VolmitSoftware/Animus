/// Block states to baked quads, the way the client picks a blockstate
/// variant: the `variants` entry whose properties all match (the first of
/// a weighted list), or every `multipart` entry whose `when` holds. Each
/// state is baked once into quads in block space (0..1), rotated by the
/// variant, each tagged with the side it is culled against. Without the
/// full blockstate file the default variant stands in. `uvlock` is not
/// applied, so a turned stair keeps its texture turned with it.
library;

import 'package:block_stage/block_stage.dart';

import '../../logic/terrain/terrain_data.dart';
import '../assets/mc_model_json.dart';
import '../assets/mc_model_resolver.dart';
import '../assets/mc_tint.dart';
import '../assets/mc_uv.dart';
import '../mesh/mc_element_mesher.dart';
import 'block_boxes.dart';

bool _matches(Map<String, String> properties, String key) {
  if (key.isEmpty) return true;
  for (final String pair in key.split(',')) {
    final int equals = pair.indexOf('=');
    if (equals < 0) continue;
    if (properties[pair.substring(0, equals)] != pair.substring(equals + 1)) return false;
  }
  return true;
}

/// Property values a block takes by default whenever it has them.
const Set<String> _defaultValues = <String>{'bottom', 'straight', 'false', 'none', 'floor', 'lower', 'single', 'y', '0'};

/// For a state written with only some properties (`oak_stairs[facing=east]`,
/// as a definition writes one): the variant agreeing with every property
/// given that takes the most default values for the rest.
MapEntry<String, Object?>? _closest(Map<String, Object?> variants, Map<String, String> properties) {
  MapEntry<String, Object?>? best;
  int bestScore = -1;
  for (final MapEntry<String, Object?> entry in variants.entries) {
    int score = 0;
    bool agrees = true;
    for (final String pair in entry.key.split(',')) {
      final int equals = pair.indexOf('=');
      if (equals < 0) continue;
      final String? given = properties[pair.substring(0, equals)];
      final String value = pair.substring(equals + 1);
      if (given == null) {
        if (_defaultValues.contains(value)) score++;
      } else if (given != value) {
        agrees = false;
        break;
      }
    }
    if (agrees && score > bestScore) {
      best = entry;
      bestScore = score;
    }
  }
  return best;
}

bool _when(Map<String, String> properties, Object? condition) {
  if (condition is! Map<String, Object?>) return true;
  final Object? any = condition['OR'], all = condition['AND'];
  if (any is List<Object?>) return any.any((Object? part) => _when(properties, part));
  if (all is List<Object?>) return all.every((Object? part) => _when(properties, part));
  for (final MapEntry<String, Object?> entry in condition.entries) {
    final String actual = properties[entry.key] ?? '';
    if (!'${entry.value}'.split('|').contains(actual)) return false;
  }
  return true;
}

McBlockstateVariantJson? _first(Object? apply) {
  final Object? value = apply is List<Object?> ? (apply.isEmpty ? null : apply.first) : apply;
  if (value is! Map<String, Object?> || value['model'] is! String) return null;
  return McBlockstateVariantJson.fromJson(value);
}

/// The variants [state] draws with, from its full blockstate JSON.
List<McBlockstateVariantJson> terrainVariants(Map<String, Object?> blockstate, TerrainBlockState state) {
  final Object? variants = blockstate['variants'];
  if (variants is Map<String, Object?>) {
    MapEntry<String, Object?>? found;
    for (final MapEntry<String, Object?> entry in variants.entries) {
      if (_matches(state.properties, entry.key)) {
        found = entry;
        break;
      }
    }
    found ??= _closest(variants, state.properties);
    final McBlockstateVariantJson? variant = found == null ? null : _first(found.value);
    return variant == null ? const <McBlockstateVariantJson>[] : <McBlockstateVariantJson>[variant];
  }
  final Object? parts = blockstate['multipart'];
  if (parts is! List<Object?>) return const <McBlockstateVariantJson>[];
  return <McBlockstateVariantJson>[
    for (final Object? part in parts)
      if (part is Map<String, Object?> && _when(state.properties, part['when'])) ?_first(part['apply']),
  ];
}

const Set<String> _translucentKeys = <String>{'ice', 'slime_block', 'honey_block', 'tinted_glass'};

/// Blocks that mix with what is behind them.
bool mcSeesThrough(String key) => _translucentKeys.contains(key) || key.contains('stained_glass');

bool _joins(String key) => key == 'glass' || key == 'glass_pane' || key == 'ice' || key.endsWith('stained_glass') || key.endsWith('stained_glass_pane') || key == 'tinted_glass';

/// Cutout or see-through blocks that never hide a neighbour.
bool _open(String key) => _joins(key) || mcSeesThrough(key) || key.endsWith('_leaves') || key == 'spawner' || key == 'barrier';

const Set<String> _air = <String>{'air', 'cave_air', 'void_air', 'light', 'structure_void'};
const Set<String> _wet = <String>{'water', 'bubble_column', 'kelp', 'kelp_plant', 'seagrass', 'tall_seagrass'};

/// Light a block gives, `Blocks` in the client.
const Map<String, int> _lights = <String, int>{
  'beacon': 15, 'campfire': 15, 'conduit': 15, 'end_gateway': 15, 'end_portal': 15, 'fire': 15, 'glowstone': 15, 'jack_o_lantern': 15, 'lantern': 15, 'lava': 15, //
  'lava_cauldron': 15, 'ochre_froglight': 15, 'pearlescent_froglight': 15, 'verdant_froglight': 15, 'sea_lantern': 15, 'shroomlight': 15, 'end_rod': 14, 'torch': 14, //
  'wall_torch': 14, 'copper_torch': 14, 'copper_wall_torch': 14, 'nether_portal': 11, 'crying_obsidian': 10, 'soul_campfire': 10, 'soul_fire': 10, 'soul_lantern': 10, //
  'soul_torch': 10, 'soul_wall_torch': 10, 'enchanting_table': 7, 'ender_chest': 7, 'glow_lichen': 7, 'redstone_torch': 7, 'redstone_wall_torch': 7, 'sculk_catalyst': 6, //
  'amethyst_cluster': 5, 'large_amethyst_bud': 4, 'magma_block': 3, 'medium_amethyst_bud': 2, 'small_amethyst_bud': 1, 'brewing_stand': 1, 'brown_mushroom': 1, //
  'dragon_egg': 1, 'end_portal_frame': 1, 'sculk_sensor': 1, 'calibrated_sculk_sensor': 1,
};

/// Blocks whose light needs their `lit` state.
const Map<String, int> _litLights = <String, int>{'redstone_lamp': 15, 'furnace': 13, 'smoker': 13, 'blast_furnace': 13, 'redstone_ore': 9, 'deepslate_redstone_ore': 9, 'copper_bulb': 15};

int _glow(TerrainBlockState state) {
  final String key = state.key;
  final bool? lit = state.properties['lit'] == null ? null : state.properties['lit'] == 'true';
  if (key.endsWith('candle')) return (lit ?? false) ? 3 * (int.tryParse(state.properties['candles'] ?? '') ?? 1) : 0;
  if (key.endsWith('copper_lantern')) return 15;
  final int? always = _lights[key];
  if (always != null) return lit == false ? 0 : always;
  final int? when = _litLights[key.replaceFirst('waxed_', '')];
  return when != null && (lit ?? false) ? when : 0;
}

Face _faceOf(Vector3 out) {
  if (out.y < -0.5) return Face.down;
  if (out.y > 0.5) return Face.up;
  if (out.z < -0.5) return Face.north;
  if (out.z > 0.5) return Face.south;
  return out.x < -0.5 ? Face.west : Face.east;
}

/// The top of a fluid block with no fluid above it.
const double terrainFluidTop = 14 / 16;

/// Bakes block states with the pack's models; one bake per state string.
final class TerrainModels {
  TerrainModels(this.resolver, {required this.uv, this.blockstates});

  static const int _solid = 0, _clear = 1, _water = 2, _lava = 3;

  /// The sheets the quads name by number.
  static const List<GroundSheet> sheets = <GroundSheet>[
    GroundSheet(mcBlockSheet),
    GroundSheet(mcBlockSheet, seeThrough: true),
    GroundSheet(mcWaterSheet, seeThrough: true),
    GroundSheet(mcLavaSheet),
  ];

  final McModelResolver resolver;
  final McUvLookup uv;

  /// Full blockstate files by key (`oak_stairs`), or null when the pack has
  /// none and default variants stand in.
  final Map<String, Object?>? blockstates;

  static const StageBlock _nothing = StageBlock(quads: <BlockQuad>[]);

  final Map<(String, bool), StageBlock> _baked = <(String, bool), StageBlock>{};

  /// The block of [stateText]. A fluid with more of itself [above] fills its
  /// place to the top.
  StageBlock of(String stateText, {bool above = false}) => _baked.putIfAbsent((stateText, above), () => _bake(TerrainBlockState.parse(stateText), above));

  static const Set<String> _turning = <String>{'grass_block', 'dirt', 'sand', 'red_sand', 'stone', 'bedrock', 'netherrack', 'podzol', 'mycelium', 'coarse_dirt', 'rooted_dirt', 'snow_block', 'dirt_path'};

  /// Whether the client turns a block of [state] by its place.
  bool turns(String state) => _turning.contains(state.replaceFirst('minecraft:', '').split('[').first);

  final Map<String, List<StageBlock>> _turned = <String, List<StageBlock>>{};

  /// [state] as it stands at a place: some blocks are turned there, so that a
  /// field of them shows no pattern.
  StageBlock turned(String state, int x, int y, int z) {
    if (!turns(state)) return of(state);
    final List<StageBlock> all = _turned.putIfAbsent(state, () {
      final StageBlock block = of(state);
      return <StageBlock>[
        for (int quarter = 0; quarter < 4; quarter++) quarter == 0 ? block : _quarter(block, quarter),
      ];
    });
    return all[variantAt(x, y, z, all.length)];
  }

  static StageBlock _quarter(StageBlock block, int quarter) {
    final Matrix4 turn = Matrix4.translation(const Vector3(0.5, 0, 0.5)) * Matrix4.rotationY(quarter * -90) * Matrix4.translation(const Vector3(-0.5, 0, -0.5));
    Face turned(Face face) => _faceOf(turn.apply(face.normal) - turn.apply(Vector3.zero));
    return StageBlock(
      quads: <BlockQuad>[
        for (final BlockQuad quad in block.quads)
          BlockQuad(
            corners: <double>[
              for (int c = 0; c < 12; c += 3)
                ...switch (turn.apply(Vector3(quad.corners[c], quad.corners[c + 1], quad.corners[c + 2]))) {
                  Vector3(:final double x, :final double y, :final double z) => <double>[x, y, z],
                },
            ],
            uvs: quad.uvs,
            face: turned(quad.face),
            cull: quad.cull == null ? null : turned(quad.cull!),
            colour: quad.colour,
            sheet: quad.sheet,
            layer: quad.layer,
            shaded: quad.shaded,
            smooth: quad.smooth,
          ),
      ],
      full: block.full,
      shades: block.shades,
      dims: block.dims,
      glows: block.glows,
      joins: block.joins,
      boxes: block.boxes,
    );
  }

  /// `water` or `lava` when [state] is that fluid or holds it.
  static String? fluidOf(TerrainBlockState state) => _wet.contains(state.key) || state.waterlogged ? 'water' : (state.key == 'lava' ? 'lava' : null);

  StageBlock _bake(TerrainBlockState state, bool above) {
    final String key = state.key;
    if (_air.contains(key)) return _nothing;
    final String? fluid = fluidOf(state);
    final Object? full = blockstates?[key];
    final List<McBlockstateVariantJson> variants = full is Map<String, Object?>
        ? terrainVariants(full, state)
        : <McBlockstateVariantJson>[?resolver.blockVariant(key)];
    final int sheet = mcSeesThrough(key) ? _clear : _solid;
    final List<BlockQuad> quads = <BlockQuad>[];
    final List<Bounds3> parts = <Bounds3>[];
    bool fullCube = false;
    if (key != 'water' && key != 'lava') {
      for (final McBlockstateVariantJson variant in variants) {
        final McResolvedModel? model = resolver.resolveModel(variant.model);
        if (model == null) continue;
        if (model.elements.any((McResolvedElement each) => each.rotation == null && each.from.every((double v) => v <= 0) && each.to.every((double v) => v >= 16))) fullCube = true;
        final Matrix4? turn = _turnOf(variant);
        parts.addAll(modelParts(model, turn));
        _add(quads, model, turn, key, sheet);
      }
    }
    if (fluid != null) quads.addAll(_fluid(fluid, above));
    final List<Bounds3> boxes = blockBoxes(state, parts);
    // A cactus has the ends of a cube and stands free of its neighbours.
    final bool solid = fullCube && fluid == null && !_open(key) && boxes.any((Bounds3 each) => each.size.x == 1);
    final int glows = _glow(state);
    return StageBlock(
      quads: quads,
      full: solid,
      shades: solid,
      boxes: boxes,
      dims: solid ? 15 : (fluid == 'water' || key.endsWith('_leaves') ? 1 : 0),
      glows: glows,
      joins: fluid ?? (_joins(key) ? key : null),
    );
  }

  /// A block state turns its model clockwise as seen from +X and from above.
  static Matrix4? _turnOf(McBlockstateVariantJson variant) => variant.x == 0 && variant.y == 0
      ? null
      : Matrix4.translation(const Vector3(0.5, 0.5, 0.5))
          * Matrix4.rotationY(-variant.y.toDouble())
          * Matrix4.rotationX(-variant.x.toDouble())
          * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5));

  void _add(List<BlockQuad> quads, McResolvedModel model, Matrix4? turn, String key, int sheet) {
    Face? turned(String? side) {
      if (side == null) return null;
      final Vector3 out = Face.values.byName(side).normal;
      return turn == null ? _faceOf(out) : _faceOf(turn.apply(out) - turn.apply(Vector3.zero));
    }

    for (final ModelQuad quad in mcElementQuads(model, uv: uv, tint: (int? index) => mcTintForBlock(key, index), place: turn)) {
      quads.add(BlockQuad(corners: quad.corners, uvs: quad.uvs, face: turned(quad.side)!, cull: turned(quad.cull), colour: quad.colour, sheet: sheet, shaded: quad.shade, smooth: model.smooth));
    }
  }

  List<BlockQuad> _fluid(String fluid, bool above) {
    final bool water = fluid == 'water';
    final double top = above ? 1 : terrainFluidTop;
    const McUvRect flat = McUvRect(0, 0, 1, 1);
    final McUvRect side = McUvRect(0, 1 - top, 1, 1);
    return <BlockQuad>[
      for (final (Face face, List<double> corners) in <(Face, List<double>)>[
        (Face.down, <double>[0, 0, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0]),
        (Face.up, <double>[0, top, 0, 1, top, 0, 1, top, 1, 0, top, 1]),
        (Face.north, <double>[1, top, 0, 0, top, 0, 0, 0, 0, 1, 0, 0]),
        (Face.south, <double>[0, top, 1, 1, top, 1, 1, 0, 1, 0, 0, 1]),
        (Face.west, <double>[0, top, 0, 0, top, 1, 0, 0, 1, 0, 0, 0]),
        (Face.east, <double>[1, top, 1, 1, top, 0, 1, 0, 0, 1, 0, 1]),
      ])
        if (face != Face.up || !above)
          BlockQuad(
            corners: corners,
            uvs: (face.y == 0 ? side : flat).corners,
            face: face,
            // The surface shows under a roof too.
            cull: face == Face.up ? null : face,
            colour: water ? mcTintWater : mcTintNone,
            sheet: water ? _water : _lava,
            smooth: false,
          ),
    ];
  }
}
