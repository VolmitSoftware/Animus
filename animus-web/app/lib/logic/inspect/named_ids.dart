/// Game ids and the choices of a schema in words, as every form says them.
library;

import '../gui/gui_json.dart' show humanizeKey;
import '../words.dart';

/// An id in words, another namespace in brackets: `minecraft:polar_bear`
/// reads "Polar bear", `mymod:dragon` "Dragon (mymod)".
String idName(String id) {
  final int colon = id.indexOf(':');
  final String namespace = colon < 0 ? 'minecraft' : id.substring(0, colon);
  final String words = (colon < 0 ? id : id.substring(colon + 1)).replaceAll(RegExp(r'[_./-]+'), ' ').trim();
  if (words.isEmpty) return '';
  final String name = capital(words);
  return namespace == 'minecraft' ? name : '$name ($namespace)';
}

/// How the texts and pictures of a display face the player.
const Map<String, String> facingWords = <String, String>{'fixed': 'Fixed', 'vertical': 'Turns sideways', 'horizontal': 'Tilts up and down', 'center': 'Turns every way'};

/// Which window a shop opens in.
const Map<String, String> shopWindowWords = <String, String>{'native': 'Trading screen', 'chest': 'Chest window'};

/// The value [value] of the choice [field] as every form says it.
String choiceName(String field, String value) =>
    switch (field) { 'billboard' => facingWords[value], 'style' => shopWindowWords[value], _ => null } ?? (value.contains(':') ? idName(value) : humanizeKey(value));

/// A painting variant by name: `minecraft:kebab` reads "Kebab".
String paintingName(String variant) => idName(variant);

/// A particle by name: `minecraft:happy_villager` reads "Happy villager".
String particleName(String particle) => idName(particle);
