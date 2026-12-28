import '../gui/gui_json.dart';

/// How an NPC shows the shop it opens: the window in place of the one the shop
/// has, and the villager in the title of the trading screen.
typedef ShopLook = ({String? style, ({String profession, int level})? villager});

/// What [npc] says about [shop]; nothing about any shop but its own
/// (`ShopBinding`).
ShopLook shopLookOf(JsonMap npc, String shop) {
  final JsonMap module = asMap(asMap(npc['modules'])['animus:shop']);
  if (module['shop'] != shop) return (style: null, villager: null);
  final JsonMap villager = asMap(module['villager']);
  return (
    style: asString(module['style']),
    villager: npc['type'] == 'minecraft:villager'
        ? (profession: asString(villager['profession']) ?? 'minecraft:none', level: asInt(villager['level']) ?? 1)
        : null,
  );
}
