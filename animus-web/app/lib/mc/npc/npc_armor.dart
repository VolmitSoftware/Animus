/// Which worn items the client draws as layers over a body, and with which
/// textures.
library;

import '../rigs/mc_item_layers.dart';
import '../rigs/mc_mob_worn.dart';
import '../rigs/mc_player_rig.dart';
import 'npc_look.dart';

/// An armour material and its layer textures (`assets/minecraft/equipment`).
final class McArmorPiece {
  const McArmorPiece({required this.slot, required this.material});

  final NpcSlot slot;

  /// `iron`, `gold`, `leather`, `turtle_scute`.
  final String material;

  McArmorLayer get layer => switch (slot) {
    NpcSlot.head => McArmorLayer.head,
    NpcSlot.legs => McArmorLayer.legs,
    NpcSlot.feet => McArmorLayer.feet,
    _ => McArmorLayer.chest,
  };

  /// The young have one picture for all four pieces.
  String texture({bool baby = false}) => 'entity/equipment/${baby ? 'humanoid_baby' : slot == NpcSlot.legs ? 'humanoid_leggings' : 'humanoid'}/$material';
  bool get dyeable => material == 'leather';
}

final RegExp _armorId = RegExp(r'^(leather|chainmail|iron|golden|diamond|netherite|copper)_(helmet|chestplate|leggings|boots)$');

/// The humanoid armour piece [item] is, or null. Only the slot the item
/// equips into draws it, as `HumanoidArmorLayer` does.
McArmorPiece? mcArmorPiece(NpcItem item) {
  if (item.key == 'turtle_helmet') return const McArmorPiece(slot: NpcSlot.head, material: 'turtle_scute');
  final RegExpMatch? match = _armorId.firstMatch(item.key);
  if (match == null) return null;
  final NpcSlot slot = switch (match.group(2)) {
    'helmet' => NpcSlot.head,
    'chestplate' => NpcSlot.chest,
    'leggings' => NpcSlot.legs,
    _ => NpcSlot.feet,
  };
  return McArmorPiece(slot: slot, material: mcArmorMaterials[match.group(1)]!);
}

/// The head that [item] is, which the client wears by its own model
/// (`SkullBlockRenderer`), or null for anything else.
McItemLayer? mcWornHead(NpcItem item) => item.key.endsWith('_head') || item.key.endsWith('_skull') ? mcHeadLayer(item.key.substring(0, item.key.lastIndexOf('_'))) : null;
