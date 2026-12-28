/// Items that the client draws with code instead of a JSON model: chests,
/// heads, banners and the like (`*SpecialRenderer`). Each is one or more
/// generated layers with a texture of its own.
library;

import '../assets/mc_model_json.dart';
import '../assets/mc_tint.dart';
import 'mc_mob_body.dart';
import 'mc_rig.dart';
import 'mc_rigs.dart';
import 'mc_vanilla_layer_pose.dart';
import 'mc_vanilla_layers.dart';

final class McItemLayer {
  const McItemLayer(this.rig, this.textureId, {this.pose = McRigPose.rest, this.tint = mcTintNone});

  final McRig rig;
  final String textureId;
  final McRigPose pose;
  final int tint;
}

McItemLayer _layer(String layer, String textureId, {int tint = mcTintNone}) =>
    McItemLayer(mcVanilla.rig(layer)!, textureId, tint: tint);

/// `SkullBlockRenderer.SKIN_BY_TYPE`: the layer and the texture of each head.
/// A player head without a profile wears Steve.
const Map<String, (String, String)> _heads = <String, (String, String)>{
  'player': ('player_head#main', mcSteveTexture),
  'zombie': ('zombie_head#main', 'entity/zombie/zombie'),
  'creeper': ('creeper_head#main', 'entity/creeper/creeper'),
  'piglin': ('piglin_head#main', 'entity/piglin/piglin'),
  'dragon': ('dragon_skull#main', 'entity/enderdragon/dragon'),
  'skeleton': ('skeleton_skull#main', 'entity/skeleton/skeleton'),
  'wither_skeleton': ('wither_skeleton_skull#main', 'entity/skeleton/wither_skeleton'),
};

/// The head of [kind] (`zombie`), or null for a kind the client does not have.
McItemLayer? mcHeadLayer(String kind) => switch (_heads[kind]) {
      (final String layer, final String texture) => _layer(layer, texture),
      null => null,
    };

String _texturePath(String id) {
  final String path = id.replaceFirst('textures/', '');
  return path.endsWith('.png') ? path.substring(0, path.length - 4) : path;
}

/// What [special] draws, back to front, or null for a renderer that is not
/// known here.
List<McItemLayer>? mcItemLayers(McItemSpecialNode special) {
  switch (special.specialType) {
    case 'banner':
      return <McItemLayer>[
        _layer('standing_banner#main', 'entity/banner/banner_base'),
        _layer('standing_banner#flag', 'entity/banner/banner_base'),
        _layer('standing_banner#flag', 'entity/banner/base', tint: mcDyeTint(special.color)),
      ];
    case 'chest':
      return <McItemLayer>[_layer('chest#main', 'entity/chest/${special.texture}')];
    case 'conduit':
      return <McItemLayer>[_layer('conduit#shell', 'entity/conduit/base')];
    case 'copper_golem_statue':
      const String layer = 'copper_golem#main';
      return <McItemLayer>[
        McItemLayer(
          mcVanilla.rig(layer)!,
          _texturePath(special.texture),
          pose: mcLayerPose(mcVanilla.hides(layer), <McVanillaLayerPose>[mcVanilla.pose('$layer@statue')!]),
        ),
      ];
    case 'decorated_pot':
      return <McItemLayer>[
        _layer('decorated_pot_base#main', 'entity/decorated_pot/decorated_pot_base'),
        _layer('decorated_pot_sides#main', 'entity/decorated_pot/decorated_pot_side'),
      ];
    case 'head':
      final McItemLayer? head = mcHeadLayer(special.kind);
      return head == null ? null : <McItemLayer>[head];
    case 'player_head':
      return <McItemLayer>[mcHeadLayer('player')!];
    case 'shield':
      return <McItemLayer>[_layer('shield#main', 'entity/shield/shield_base_nopattern')];
    case 'shulker_box':
      return <McItemLayer>[_layer('shulker_box#main', 'entity/shulker/${special.texture}')];
    case 'trident':
      return <McItemLayer>[_layer('trident#main', 'entity/trident/trident')];
    default:
      return null;
  }
}

/// The textures of [mcItemLayers] for the extraction tool.
final List<String> mcItemTextureIds = <String>[
  for (final String chest in const <String>['normal', 'trapped', 'ender', 'copper', 'copper_exposed', 'copper_weathered', 'copper_oxidized']) 'entity/chest/$chest',
  'entity/banner/banner_base',
  'entity/banner/base',
  'entity/conduit/base',
  'entity/decorated_pot/decorated_pot_base',
  'entity/decorated_pot/decorated_pot_side',
  'entity/shield/shield_base_nopattern',
  'entity/trident/trident',
];
