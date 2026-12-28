/// The trims on armour: a grey pattern in the colours of a material
/// (`EquipmentLayerRenderer`). The texture id of a trim is its pattern and its
/// colours, `trims/entity/humanoid/coast*gold`; the pack has both.
library;

import 'dart:typed_data';

import '../../host/pixels.dart';
import '../npc/npc_look.dart' show NpcItem;

const List<String> mcTrimPatterns = <String>[
  'bolt', 'coast', 'dune', 'eye', 'flow', 'host', 'raiser', 'rib', 'sentry', 'shaper', 'silence', 'snout', 'spire', 'tide', 'vex', 'ward', 'wayfinder', 'wild', //
];

const List<String> mcTrimMaterials = <String>['amethyst', 'copper', 'diamond', 'emerald', 'gold', 'iron', 'lapis', 'netherite', 'quartz', 'redstone', 'resin'];

/// Those that armour of the same material shows in a darker shade.
const Set<String> _darker = <String>{'copper', 'diamond', 'gold', 'iron', 'netherite'};

const String _grey = 'palettes/trim_base';

/// The pictures of the pack that trims are made of.
final List<String> mcTrimTextureIds = <String>[
  for (final String pattern in mcTrimPatterns) ...<String>['trims/entity/humanoid/$pattern', 'trims/entity/humanoid_leggings/$pattern'],
  _grey,
  for (final String material in mcTrimMaterials) 'palettes/trim/$material',
  for (final String material in _darker) 'palettes/trim/${material}_darker',
];

String? _named(String trim, String field, List<String> known) {
  final String? name = RegExp('\\b$field\\s*:\\s*["\']?(?:minecraft:)?([a-z0-9_./-]+)["\']?\\s*[,}]').firstMatch(trim)?.group(1);
  return known.contains(name) ? name : null;
}

/// The texture of the trim on [item], armour of [material], or null without
/// one that the client has pictures for.
String? mcTrimTexture(NpcItem item, {required String material, required bool legs}) {
  final String? trim = item.component('trim');
  if (trim == null) return null;
  final String? pattern = _named(trim, 'pattern', mcTrimPatterns), of = _named(trim, 'material', mcTrimMaterials);
  if (pattern == null || of == null) return null;
  return 'trims/entity/${legs ? 'humanoid_leggings' : 'humanoid'}/$pattern*$of${of == material && _darker.contains(of) ? '_darker' : ''}';
}

/// The pattern, its grey colours and those that take their place.
typedef McTrimPictures = ({String pattern, String from, String to});

/// What the texture [id] is made of, or null when it is no trim.
McTrimPictures? mcTrimPictures(String id) {
  final int star = id.indexOf('*');
  return star < 0 ? null : (pattern: id.substring(0, star), from: _grey, to: 'palettes/trim/${id.substring(star + 1)}');
}

/// [pattern] with every colour of [from] as the one at its place in [to].
Pixels mcRecoloured(Pixels pattern, {required Pixels from, required Pixels to}) {
  final Uint8List old = from.rgba, young = to.rgba, out = Uint8List.fromList(pattern.rgba);
  final Map<int, int> places = <int, int>{
    for (int at = 0; at < old.length && at < young.length; at += 4) old[at] << 16 | old[at + 1] << 8 | old[at + 2]: at,
  };
  for (int at = 0; at < out.length; at += 4) {
    final int? place = out[at + 3] == 0 ? null : places[out[at] << 16 | out[at + 1] << 8 | out[at + 2]];
    if (place == null) continue;
    out.setRange(at, at + 3, young, place);
    out[at + 3] = out[at + 3] * young[place + 3] ~/ 255;
  }
  return Pixels(pattern.width, pattern.height, out);
}
