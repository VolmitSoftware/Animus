/// What the mobs wear beyond the armour of a humanoid: saddles, and what goes
/// in their body slot (`assets/minecraft/equipment`).
library;

import '../assets/mc_tint.dart';
import 'mc_mob_body.dart';

/// Armour materials by item id prefix, as `assets/minecraft/equipment` names
/// their textures.
const Map<String, String> mcArmorMaterials = <String, String>{
  'leather': 'leather',
  'chainmail': 'chainmail',
  'iron': 'iron',
  'golden': 'gold',
  'diamond': 'diamond',
  'netherite': 'netherite',
  'copper': 'copper',
};

/// Leather's undyed colour (`DyedItemColor.LEATHER_COLOR`).
const int mcLeatherColor = 0xA06540;

/// The saddle layer and texture each saddled mob draws for a `saddle` in
/// its saddle slot.
const Map<String, (String, String)> mcMobSaddles = <String, (String, String)>{
  'minecraft:horse': ('horse#saddle', 'entity/equipment/horse_saddle/saddle'),
  'minecraft:pig': ('pig#saddle', 'entity/equipment/pig_saddle/saddle'),
  'minecraft:strider': ('strider#saddle', 'entity/equipment/strider_saddle/saddle'),
  'minecraft:donkey': ('donkey#saddle', 'entity/equipment/donkey_saddle/saddle'),
  'minecraft:mule': ('mule#saddle', 'entity/equipment/mule_saddle/saddle'),
  'minecraft:skeleton_horse': ('skeleton_horse#saddle', 'entity/equipment/skeleton_horse_saddle/saddle'),
  'minecraft:zombie_horse': ('zombie_horse#saddle', 'entity/equipment/zombie_horse_saddle/saddle'),
  'minecraft:camel': ('camel#saddle', 'entity/equipment/camel_saddle/saddle'),
  'minecraft:camel_husk': ('camel_husk#saddle', 'entity/equipment/camel_husk_saddle/saddle'),
  'minecraft:nautilus': ('nautilus#saddle', 'entity/equipment/nautilus_saddle/saddle'),
  'minecraft:zombie_nautilus': ('nautilus#saddle', 'entity/equipment/nautilus_saddle/saddle'),
};

const Set<String> _nautilusMetals = <String>{'iron', 'golden', 'diamond', 'netherite', 'copper'};
const Set<String> _horseMaterials = <String>{'leather', ..._nautilusMetals};

/// `red_carpet` without `_carpet`, or null for another item.
String? _before(String itemKey, String ending) => itemKey.endsWith(ending) ? itemKey.substring(0, itemKey.length - ending.length) : null;

/// What a mob has on for [itemKey] in its body slot, [dye] being the colour of
/// a dyed item. Nothing when the client shows nothing for it.
List<McMobLayer> mcMobBodyArmor(String type, String itemKey, int? dye, {bool baby = false}) {
  switch (type) {
    case 'minecraft:happy_ghast':
      if (_before(itemKey, '_harness') case final String color when mcDyes.contains(color)) {
        return <McMobLayer>[McMobLayer(baby ? 'happy_ghast_baby_harness#main' : 'happy_ghast_harness#main', 'entity/equipment/happy_ghast_body/${color}_harness')];
      }
    case 'minecraft:wolf':
      if (itemKey == 'wolf_armor' && !baby) {
        return <McMobLayer>[
          const McMobLayer('wolf_armor#main', 'entity/equipment/wolf_body/armadillo_scute'),
          if (dye != null) McMobLayer('wolf_armor#main', 'entity/equipment/wolf_body/armadillo_scute_overlay', tint: mcOpaque(dye)),
        ];
      }
    case 'minecraft:horse' || 'minecraft:skeleton_horse' || 'minecraft:zombie_horse':
      if (_before(itemKey, '_horse_armor') case final String material when !baby && _horseMaterials.contains(material)) {
        final String layer = type == 'minecraft:horse' ? 'horse_armor#main' : 'undead_horse_armor#main';
        return <McMobLayer>[
          McMobLayer(layer, 'entity/equipment/horse_body/${mcArmorMaterials[material]}', tint: material == 'leather' ? mcOpaque(dye ?? mcLeatherColor) : mcTintNone),
          if (material == 'leather') McMobLayer(layer, 'entity/equipment/horse_body/leather_overlay'),
        ];
      }
    case 'minecraft:llama' || 'minecraft:trader_llama':
      if (_before(itemKey, '_carpet') case final String color when !baby && mcDyes.contains(color)) {
        return <McMobLayer>[McMobLayer('llama#decor', 'entity/equipment/llama_body/$color')];
      }
    case 'minecraft:nautilus' || 'minecraft:zombie_nautilus':
      if (_before(itemKey, '_nautilus_armor') case final String material when !baby && _nautilusMetals.contains(material)) {
        return <McMobLayer>[McMobLayer('nautilus_armor#main', 'entity/equipment/nautilus_body/${mcArmorMaterials[material]}')];
      }
  }
  return const <McMobLayer>[];
}

/// Every texture [mcMobBodyArmor] and [mcMobSaddles] bind.
final List<String> mcMobEquipmentTextureIds = <String>[
  for (final String dye in mcDyes) ...<String>['entity/equipment/happy_ghast_body/${dye}_harness', 'entity/equipment/llama_body/$dye'],
  'entity/equipment/wolf_body/armadillo_scute',
  'entity/equipment/wolf_body/armadillo_scute_overlay',
  for (final String material in _nautilusMetals) 'entity/equipment/nautilus_body/${mcArmorMaterials[material]}',
  for (final String material in _horseMaterials) 'entity/equipment/horse_body/${mcArmorMaterials[material]}',
  'entity/equipment/horse_body/leather_overlay',
  for (final (String, String) saddle in mcMobSaddles.values) saddle.$2,
];
