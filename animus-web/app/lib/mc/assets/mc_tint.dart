/// Tints, with no biome to read: the client's plains values, stated once.
///
/// Grass and foliage colormaps are sampled at plains temperature and downfall
/// in the client; the constants here are those samples. Water is the plains
/// water colour. `constant` tints carry their own ARGB. Anything else the
/// editor cannot know (potion, map colour) is white, which is what an untinted
/// quad draws as.
library;

import 'mc_model_json.dart';
import 'mc_uv.dart';

const int mcTintNone = 0xFFFFFFFF;
const int mcTintGrass = 0xFF91BD59;
const int mcTintFoliage = 0xFF77AB2F;
const int mcTintDryFoliage = 0xFFBFB755;
const int mcTintWater = 0xFF3F76E4;

/// `0xRRGGBB` as a colour that hides what is behind it.
int mcOpaque(int rgb) => 0xFF000000 | rgb & 0xFFFFFF;

/// `#AARRGGBB` as a colour, or null for anything else.
int? argbOf(String? text) => text == null || !RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(text) ? null : int.parse(text.substring(1), radix: 16);

int _byType(McTintJson tint, int? dye) => switch (tint.type) {
  'dye' when dye != null => mcOpaque(dye),
  'grass' => mcTintGrass,
  'foliage' => mcTintFoliage,
  'dry_foliage' => mcTintDryFoliage,
  'water' => mcTintWater,
  _ => tint.defaultArgb == null ? mcTintNone : mcOpaque(tint.defaultArgb!),
};

/// The tint for a face's `tintindex` against an item definition's `tints`, for
/// an item dyed in [dye] (`0xRRGGBB`).
int mcTintFor(List<McTintJson> tints, int? tintIndex, {int? dye}) {
  if (tintIndex == null || tintIndex < 0 || tintIndex >= tints.length) {
    return mcTintNone;
  }
  return _byType(tints[tintIndex], dye);
}

McTintLookup mcTintLookup(List<McTintJson> tints, {int? dye}) =>
    (int? index) => mcTintFor(tints, index, dye: dye);

const Set<String> _grassTinted = <String>{'grass_block', 'short_grass', 'tall_grass', 'fern', 'large_fern', 'sugar_cane'};

/// World blocks have no item definition in hand; tint by block name.
int mcTintForBlock(String blockId, int? tintIndex) {
  if (tintIndex == null) return mcTintNone;
  if (blockId == 'water' || blockId.endsWith('_water')) return mcTintWater;
  if (blockId.endsWith('_leaves') || blockId == 'vine') return mcTintFoliage;
  return _grassTinted.contains(blockId) ? mcTintGrass : mcTintNone;
}
