/// Item ids for the item pickers: the registry list bundled with the
/// Minecraft pack (`registries.json`), searched by words, with a field's own
/// suggestions first. Any `namespace:item` stays allowed for modded items.
library;

import 'words.dart';

/// "Golden apple" for `minecraft:golden_apple`; a modded id is named by its
/// item key alone.
String itemName(String id) {
  final String key = id.substring(id.indexOf(':') + 1).replaceAll(RegExp(r'[_/.]+'), ' ').trim();
  return key.isEmpty ? id : capital(key);
}

final RegExp _key = RegExp(r'^[a-z0-9_./-]+$');

/// `golden_apple` for an item of the game, with or without `minecraft:`. Null
/// for one of a mod and for a text that is no id, such as an expression.
String? vanillaItemKey(String item) {
  final String id = item.trim().toLowerCase();
  final int colon = id.indexOf(':');
  final String key = id.substring(colon + 1);
  return (colon < 0 || id.substring(0, colon) == 'minecraft') && _key.hasMatch(key) ? key : null;
}
