/// Turns model ids into flat, texture-resolved geometry.
///
/// A model inherits from its `parent` until a root is reached: textures merge
/// child-over-parent, `display` merges per key, `elements` come from the
/// nearest ancestor that declares them, `gui_light` from the nearest that sets
/// it. `#name` texture references chase the merged map (bounded, because the
/// jar has `#all -> #texture` style chains). Two parents are sentinels:
/// `builtin/generated` (a flat item: `layer0..layerN` become the extrusion
/// mesher's input) and `builtin/entity` (a renderer in code; a model that
/// only a block names this way stays undrawn).
///
/// Item definitions (`items/<id>.json`) pick a model per runtime state; the
/// editor knows only the display context, so dispatch takes the resting
/// branch: a condition's `on_false`, a select's `fallback` else first case, a
/// range dispatch's `fallback` else first entry and a composite's every
/// child. Unknown nodes hand back a reason that the stage readouts print.
library;

import 'package:block_stage/block_stage.dart';

import '../rigs/mc_item_layers.dart';
import 'mc_ids.dart';
import 'mc_model_json.dart';
import 'mc_model_store.dart';

const String mcBuiltinGenerated = 'builtin/generated';
const String mcBuiltinEntity = 'builtin/entity';

/// Texture id the mesher draws as the magenta checker.
const String mcMissingTexture = 'missing';
const int _maxParentDepth = 16;

final class McResolvedFace {
  const McResolvedFace({
    required this.texture,
    required this.uv,
    required this.rotation,
    this.cullface,
    this.tintIndex,
  });

  /// Folder-qualified texture id, never a `#variable`.
  final String texture;

  /// `[u1, v1, u2, v2]` in texture pixels, defaulted from the element bounds.
  final List<double> uv;
  final int rotation;
  final String? cullface;
  final int? tintIndex;
}

final class McResolvedElement {
  const McResolvedElement({
    required this.from,
    required this.to,
    required this.faces,
    required this.shade,
    this.rotation,
  });

  /// Model pixels (0..16).
  final List<double> from;
  final List<double> to;
  final Map<String, McResolvedFace> faces;
  final bool shade;
  final McRotationJson? rotation;
}

final class McResolvedModel {
  const McResolvedModel({
    required this.id,
    required this.elements,
    required this.textures,
    required this.display,
    required this.generated,
    required this.entityBuiltin,
    required this.layers,
    this.guiLight,
    this.smooth = true,
  });

  final String id;
  final List<McResolvedElement> elements;

  /// The merged texture map as written, `#variable` values included.
  final Map<String, String> textures;
  final Map<String, McDisplayTransformJson> display;

  /// `builtin/generated` ancestry: draw [layers] with the extrusion mesher.
  final bool generated;

  /// `builtin/entity` ancestry: no geometry here; the stage billboards a sprite.
  final bool entityBuiltin;

  /// `layer0`, `layer1`, ... texture ids in order.
  final List<String> layers;
  final String? guiLight;

  /// Whether its sides darken towards corners in the ground.
  final bool smooth;
}

/// Which atlas an item drawable binds: the items sheet for a generated model
/// (the pack copies a generated layer's `block/` texture into `items.png`
/// under its `block/` id, so every layer is there) and for an element model
/// whose every face reads an `item/` texture; the blocks sheet otherwise.
///
/// The model's id folder is not the rule: `item/big_dripleaf` and
/// `item/small_dripleaf` are `item/` ids whose elements read `block/`
/// textures (2 of 753 element items in the 26.2 pack), while no element model
/// mixes folders across its faces. The renderer and the pack's pin test share
/// this so the mesh's UVs and the bound texture can never disagree.
bool mcUsesItemAtlas(McResolvedModel model) {
  if (model.generated) return true;
  bool any = false;
  for (final McResolvedElement element in model.elements) {
    for (final McResolvedFace face in element.faces.values) {
      any = true;
      if (!face.texture.startsWith('item/')) return false;
    }
  }
  return any;
}

sealed class McItemModelResult {
  const McItemModelResult();
}

/// The parts of an item, usually one. The two halves of a bed are a composite
/// of two models, each at a place of its own.
final class McItemModelResolved extends McItemModelResult {
  const McItemModelResolved(this.parts);
  final List<McItemPart> parts;
}

sealed class McItemPart {
  const McItemPart(this.model, this.placement);

  /// Its `display` holds the item up; a part from code takes nothing else.
  final McResolvedModel model;

  /// Where the item definition moves the part, or null when it stays.
  final Matrix4? placement;
}

final class McItemModelPart extends McItemPart {
  const McItemModelPart(super.model, super.placement, this.tints);
  final List<McTintJson> tints;
}

final class McItemCodePart extends McItemPart {
  const McItemCodePart(super.model, super.placement, this.layers);
  final List<McItemLayer> layers;
}

/// No geometry for this item; draw the catalog sprite and say why.
final class McItemModelSprite extends McItemModelResult {
  const McItemModelSprite(this.reason);
  final String reason;
}

/// Accumulator for one parent walk, child first.
final class _Chain {
  final Map<String, String> textures = <String, String>{};
  final Map<String, McDisplayTransformJson> display =
      <String, McDisplayTransformJson>{};
  List<McElementJson> elements = const <McElementJson>[];
  bool elementsDeclared = false;
  bool generated = false;
  bool entityBuiltin = false;
  String? guiLight;
  bool? smooth;
}

final class McModelResolver {
  McModelResolver(this.store);

  final McModelStore store;
  final Map<String, McResolvedModel?> _cache = <String, McResolvedModel?>{};
  final Map<(String, String), McItemModelResult> _items = <(String, String), McItemModelResult>{};

  /// Null when [modelId] or any ancestor is missing from the store.
  McResolvedModel? resolveModel(String modelId) {
    final String id = mcModelId(modelId);
    if (_cache.containsKey(id)) return _cache[id];
    final _Chain? chain = _walk(id);
    if (chain == null) return _cache[id] = null;
    final List<McResolvedElement> elements = <McResolvedElement>[
      for (final McElementJson element in chain.elements)
        McResolvedElement(
          from: element.from,
          to: element.to,
          shade: element.shade,
          rotation: element.rotation,
          faces: <String, McResolvedFace>{
            for (final MapEntry<String, McFaceJson> face
                in element.faces.entries)
              face.key: McResolvedFace(
                texture: _faceTexture(chain.textures, face.value.texture),
                uv:
                    face.value.uv ??
                    _defaultUv(face.key, element.from, element.to),
                rotation: face.value.rotation,
                cullface: face.value.cullface,
                tintIndex: face.value.tintIndex,
              ),
          },
        ),
    ];
    final List<String> layers = <String>[];
    for (int i = 0; chain.textures.containsKey('layer$i'); i++) {
      layers.add(_texture(chain.textures, chain.textures['layer$i']!));
    }
    return _cache[id] = McResolvedModel(
      id: id,
      elements: elements,
      textures: chain.textures,
      display: chain.display,
      generated: chain.generated,
      entityBuiltin: chain.entityBuiltin,
      layers: layers,
      guiLight: chain.guiLight,
      smooth: chain.smooth ?? true,
    );
  }

  /// The resting model for an item key (`diamond_sword`, `grass_block`) in a
  /// display [context] (`gui`, `ground`).
  McItemModelResult resolveItem(String itemKey, String context) {
    final String id = mcItemId(itemKey);
    return _items.putIfAbsent((id, context), () {
      final McItemDefinitionNode? root = store.item(id);
      return root == null ? McItemModelSprite('no item definition for $id') : _dispatch(root, id, context, null);
    });
  }

  /// The default blockstate model for a block key, or null when unknown.
  McResolvedModel? resolveBlock(String blockKey) {
    final McBlockstateVariantJson? variant = blockVariant(blockKey);
    if (variant == null) return null;
    return resolveModel(variant.model);
  }

  /// The blockstate rotation a world block is placed with.
  McBlockstateVariantJson? blockVariant(String blockKey) =>
      store.blockstate(mcBlockId(blockKey))?.defaultVariant;

  McItemModelResult _dispatch(McItemDefinitionNode node, String id, String context, Matrix4? around) {
    final Matrix4? own = node.placement;
    final Matrix4? placement = own == null ? around : (around == null ? own : around * own);
    McItemModelResult first(List<McItemDefinitionNode> nodes, McItemDefinitionNode? fallback, String kind) {
      final McItemDefinitionNode? next = fallback ?? nodes.firstOrNull;
      return next == null ? McItemModelSprite('empty $kind for $id') : _dispatch(next, id, context, placement);
    }

    switch (node) {
      case McItemModelNode(:final String model, :final List<McTintJson> tints):
        return _modelOrSprite(model, tints, id, placement);
      case McItemConditionNode(:final McItemDefinitionNode onFalse):
        return _dispatch(onFalse, id, context, placement);
      case McItemSelectNode(property: 'display_context', :final List<McItemCase> cases) when cases.any((McItemCase c) => c.when.contains(context)):
        return _dispatch(cases.firstWhere((McItemCase c) => c.when.contains(context)).model, id, context, placement);
      case McItemSelectNode(:final List<McItemCase> cases, :final McItemDefinitionNode? fallback):
        return first(<McItemDefinitionNode>[for (final McItemCase c in cases) c.model], fallback, 'select');
      case McItemRangeDispatchNode(:final List<McItemDefinitionNode> entries, :final McItemDefinitionNode? fallback):
        return first(entries, fallback, 'range dispatch');
      case McItemCompositeNode(:final List<McItemDefinitionNode> models):
        final List<McItemPart> parts = <McItemPart>[
          for (final McItemDefinitionNode child in models)
            if (_dispatch(child, id, context, placement) case McItemModelResolved(:final List<McItemPart> parts)) ...parts,
        ];
        return parts.isEmpty ? McItemModelSprite('empty composite for $id') : McItemModelResolved(parts);
      case McItemSpecialNode(:final String specialType, :final String base):
        final List<McItemLayer>? layers = mcItemLayers(node);
        final McResolvedModel? model = resolveModel(base);
        if (layers == null) return McItemModelSprite('special renderer $specialType for $id');
        if (model == null) return McItemModelSprite('missing model $base for $id');
        return McItemModelResolved(<McItemPart>[McItemCodePart(model, placement, layers)]);
      case McItemEmptyNode():
        return McItemModelSprite('empty model for $id');
      case McItemUnknownNode(:final String type):
        return McItemModelSprite('unsupported definition $type for $id');
    }
  }

  McItemModelResult _modelOrSprite(String modelId, List<McTintJson> tints, String id, Matrix4? placement) {
    final McResolvedModel? model = resolveModel(modelId);
    if (model == null) {
      return McItemModelSprite('missing model $modelId for $id');
    }
    if (model.entityBuiltin) {
      return McItemModelSprite('builtin/entity model $modelId for $id');
    }
    if (!model.generated && model.elements.isEmpty) {
      return McItemModelSprite('no elements in $modelId for $id');
    }
    return McItemModelResolved(<McItemPart>[McItemModelPart(model, placement, tints)]);
  }

  _Chain? _walk(String id) {
    final _Chain chain = _Chain();
    String? current = id;
    int depth = 0;
    while (current != null) {
      if (current == mcBuiltinGenerated) {
        chain.generated = true;
        break;
      }
      if (current == mcBuiltinEntity) {
        chain.entityBuiltin = true;
        break;
      }
      final McModelJson? model = store.model(current);
      if (model == null) return null;
      for (final MapEntry<String, String> entry in model.textures.entries) {
        chain.textures.putIfAbsent(entry.key, () => entry.value);
      }
      for (final MapEntry<String, McDisplayTransformJson> entry
          in model.display.entries) {
        chain.display.putIfAbsent(entry.key, () => entry.value);
      }
      if (!chain.elementsDeclared && model.declaresElements) {
        chain.elements = model.elements;
        chain.elementsDeclared = true;
      }
      chain.guiLight ??= model.guiLight;
      chain.smooth ??= model.smooth;
      current = model.parent;
      if (++depth > _maxParentDepth) return null;
    }
    return chain;
  }

  /// A face's `texture` is always a slot name: the client
  /// (`BlockModel.getMaterial`) strips an optional `#` and looks the slot up,
  /// so `block/heavy_core.json`'s bare `"texture": "all"` reads the `all`
  /// slot like `#all` would. An unknown slot is the missing texture.
  static String _faceTexture(Map<String, String> textures, String reference) {
    final String slot = reference.startsWith('#') ? reference.substring(1) : reference;
    final String? value = textures[slot];
    return value == null ? mcMissingTexture : _texture(textures, value);
  }

  /// Chases `#a -> #b -> block/x`; an unresolved variable becomes the missing
  /// texture id so the mesher draws the magenta checker instead of throwing.
  static String _texture(Map<String, String> textures, String reference) {
    String value = reference;
    for (int hop = 0; hop < _maxParentDepth && value.startsWith('#'); hop++) {
      final String? next = textures[value.substring(1)];
      if (next == null) return mcMissingTexture;
      value = next;
    }
    return value.startsWith('#') ? mcMissingTexture : value;
  }

  /// Vanilla's per-face default UV from the element bounds.
  static List<double> _defaultUv(
    String face,
    List<double> from,
    List<double> to,
  ) => switch (face) {
    'down' => <double>[from[0], 16 - to[2], to[0], 16 - from[2]],
    'up' => <double>[from[0], from[2], to[0], to[2]],
    'north' => <double>[16 - to[0], 16 - to[1], 16 - from[0], 16 - from[1]],
    'south' => <double>[from[0], 16 - to[1], to[0], 16 - from[1]],
    'west' => <double>[from[2], 16 - to[1], to[2], 16 - from[1]],
    'east' => <double>[16 - to[2], 16 - to[1], 16 - from[2], 16 - from[1]],
    _ => <double>[0, 0, 16, 16],
  };
}
