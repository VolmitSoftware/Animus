import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_look.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  switch (entry.input['do']) {
    case 'text':
      final JsonMap npc = asMap(entry.input['npc']);
      final BodyText text = BodyText.of(NpcLook.fromDefinition(npc), hologram: npc['hologram'], bubble: asString(entry.input['bubble']));
      final TextStyle style = text.style;
      return <String, Object?>{
        'rows': <Object?>[
          for (final TextRow row in text.rows) <Object?>[row.text, row.offset],
        ],
        'blank': <Object?>[for (final TextRow row in text.rows) row.text.isEmpty],
        'hidesName': text.hidesName,
        'aboveName': text.aboveName,
        'style': <Object?>[style.billboard, style.shadowed, style.seeThrough, style.viewRange, style.delay, style.duration],
      };
    case 'signs':
      final NpcPose pose = NpcPose.values.byName(entry.input['pose']! as String);
      final Set<BodySign> signs = bodySigns(
        pose,
        invisible: entry.flag('invisible'),
        glowing: entry.flag('glowing'),
        burning: entry.flag('burning'),
        sneaking: entry.flag('sneaking'),
        sprinting: entry.flag('sprinting'),
        gliding: entry.flag('gliding'),
      );
      return <String, Object?>{
        'signs': <Object?>[for (final BodySign sign in signs) sign.name]..sort(),
        'pose': javaConstant(clientPose(pose, gliding: entry.flag('gliding')).name).toUpperCase(),
      };
    case 'lift':
      return <String, Object?>{
        'lift': textLift(
          entry.input['type']! as String,
          height: entry.number('height'),
          seat: entry.number('seat'),
          aboveName: entry.flag('above'),
          scale: entry.number('scale'),
        ),
      };
    default:
      final NpcArmorStand stand = NpcArmorStand.parse(entry.input['stand']);
      return <String, Object?>{'small': stand.small, 'arms': stand.arms, 'base': stand.basePlate, 'invisible': stand.invisible};
  }
}

void main() {
  test('should put the text over a body and show it as the plugin does', () => comparePreview('body-look', _answer));
}
