import 'package:block_stage/block_stage.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_appearance.dart' show bodySettingsTypes;
import '../../model/server_binding.dart' show jsonEquals;

/// Fields that change the body itself.
const List<String> _body = <String>['type', 'disguise', 'skin', 'pose', 'armorStand', 'attributes', 'glowing', 'teamColor', 'baby'];

/// The parts of a figure that differ between two definitions: `equipment:head`
/// for a slot, an empty name for all of the body.
Set<String> touchedParts(JsonMap before, JsonMap after) {
  if (<String>[..._body, ...bodySettingsTypes.keys].any((String field) => !jsonEquals(before[field], after[field]))) return const <String>{''};
  final JsonMap old = asMap(before['equipment']), now = asMap(after['equipment']);
  return <String>{
    for (final String slot in <String>{...old.keys, ...now.keys})
      if (!jsonEquals(old[slot], now[slot])) 'equipment:$slot',
  };
}

/// [figure] with an outline in [colour] around [parts].
Figure markParts(Figure figure, Set<String> parts, int colour) => Figure(
  figure.key,
  place: figure.place,
  parts: <FigurePart>[
    for (final FigurePart each in figure.parts)
      FigurePart(
        each.name,
        mesh: each.mesh,
        texture: each.texture,
        matrix: each.matrix,
        tint: each.tint,
        surface: each.surface,
        shading: each.shading,
        glint: each.glint,
        bright: each.bright,
        outlined: parts.any((String part) => part.isEmpty || each.name == part || each.name.startsWith('$part:')),
      ),
  ],
  billboard: figure.billboard,
  flames: figure.flames,
  press: figure.press,
  opacity: figure.opacity,
  hurt: figure.hurt,
  glow: colour,
  shadow: figure.shadow,
  shadowStrength: figure.shadowStrength,
  pressable: figure.pressable,
  range: figure.range,
  light: figure.light,
);
