import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/npc_appearance.dart';
import '../../../parts/game_colors.dart';
import '../../../parts/pick/pick_field.dart';
import '../npc_values.dart';
import '../state_rows.dart';

const BoxStyle _swatch = BoxStyle(width: Length.px(14), height: Length.px(14), corners: BoxCorners.all(Length.px(3)), shrink: 0);

/// The sixteen colors that a glow can have.
final List<Pick<String>> glowColors = <Pick<String>>[
  for (final MapEntry<String, Color> each in GameColors.text.entries) Pick<String>(each.key, humanizeKey(each.key), leading: StyledBox(styles: <BoxStyle>[_swatch, BoxStyle(background: each.value)])),
];

/// What the body does with light, size, hands and gravity. One that this body
/// does not have stays while it is set, or nobody could take it out.
List<Widget> effectRows(FileContext file, NpcValues values) {
  final List<String> has = values.isGroup ? npcTraits : traitsFor(values.body);
  return <Widget>[
    for (final String trait in npcTraits)
      if (has.contains(trait) || values.own[trait] != null) _row(file, values, trait, idle: !has.contains(trait)),
  ];
}

Widget _row(FileContext file, NpcValues values, String trait, {required bool idle}) {
  final String path = childPath(r'$', trait);
  final String? note = idle
      ? '${bodyLabel(values.body)} bodies do not have it'
      : values.own[trait] != null && !values.reaches((String body) => traitsFor(body).contains(trait))
          ? 'No member has a body with it'
          : null;
  if (trait == 'teamColor') return PresetRow(file, path, values, at: <String>[trait], options: glowColors, standard: 'white', warning: note);
  return StateRow(file, path, values, at: <String>[trait], standard: trait == 'gravity', warning: note);
}
