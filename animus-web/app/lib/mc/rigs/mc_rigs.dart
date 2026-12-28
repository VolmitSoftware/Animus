/// Body rigs by Animus body type, their default textures, and the equipment
/// textures the client draws over them. Texture ids are jar paths under
/// `textures/` without `.png`; `tool/extract_minecraft_world_assets.dart`
/// copies exactly [mcEntityTextureIds] into the pack.
library;

import '../npc/npc_objects.dart';
import 'mc_dragon_rig.dart';
import 'mc_armor_stand_rig.dart';
import 'mc_item_layers.dart';
import 'mc_mob_textures.dart';
import 'mc_mob_worn.dart';
import 'mc_player_rig.dart';
import 'mc_rig.dart';
import 'mc_trims.dart';

/// The body types drawn with a hand-built rig.
const List<String> mcBodyTypes = <String>[
  'minecraft:player',
  'minecraft:armor_stand',
  'minecraft:ender_dragon',
];

/// A mannequin is drawn as the player it looks like.
const String mcMannequin = 'minecraft:mannequin';

/// Every body type a transport presents: the hand-built rigs, the
/// mannequin, the mobs built from the client's layers and the objects.
const List<String> mcPresentedBodyTypes = <String>[...mcBodyTypes, mcMannequin, ...mcMobBodyTypes, ...mcObjectBodyTypes];

const String mcSteveTexture = 'entity/player/wide/steve';
const String mcAlexTexture = 'entity/player/slim/alex';

/// The body rig for [type], or null when Animus does not present that type.
McRig? mcBodyRig(String type, {bool slim = false, bool small = false}) => switch (type) {
  'minecraft:player' || mcMannequin => mcPlayerRig(slim: slim),
  'minecraft:armor_stand' => small ? mcSmallTransform(mcArmorStandRig()) : mcArmorStandRig(),
  'minecraft:ender_dragon' => mcEnderDragonRig(),
  _ => null,
};

/// The texture a body wears when nothing else is chosen: the default variant
/// a freshly spawned entity of that type shows.
String? mcBodyTexture(String type, {bool slim = false}) => switch (type) {
  'minecraft:player' => slim ? mcAlexTexture : mcSteveTexture,
  mcMannequin => mcSteveTexture,
  'minecraft:armor_stand' => 'entity/armorstand/armorstand',
  'minecraft:ender_dragon' => 'entity/enderdragon/dragon',
  _ => null,
};

/// Every texture the preview may bind, for the extraction tool.
final List<String> mcEntityTextureIds = <String>[
  for (final String type in mcBodyTypes) mcBodyTexture(type)!,
  mcAlexTexture,
  // The client's other default skins: a player body without a skin wears
  // one of these, picked from its UUID (lib/logic/npc/default_skins.dart).
  for (final String arms in const <String>['slim', 'wide'])
    for (final String character in const <String>['alex', 'ari', 'efe', 'kai', 'makena', 'noor', 'steve', 'sunny', 'zuri'])
      if ('entity/player/$arms/$character' != mcSteveTexture && 'entity/player/$arms/$character' != mcAlexTexture) 'entity/player/$arms/$character',
  for (final String material in mcArmorMaterials.values) ...<String>[
    'entity/equipment/humanoid/$material',
    'entity/equipment/humanoid_leggings/$material',
  ],
  'entity/equipment/humanoid/leather_overlay',
  'entity/equipment/humanoid_leggings/leather_overlay',
  'entity/equipment/humanoid/turtle_scute',
  for (final String material in <String>[...mcArmorMaterials.values, 'leather_overlay', 'turtle_scute']) 'entity/equipment/humanoid_baby/$material',
  'entity/equipment/wings/elytra',
  'entity/trident/trident_riptide',
  ...mcTrimTextureIds,
  ...mcMobTextureIds,
  ...mcMobEquipmentTextureIds,
  ...mcItemTextureIds,
  ...mcObjectTextureIds,
];
