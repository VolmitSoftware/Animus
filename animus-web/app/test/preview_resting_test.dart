import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/resting.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:test/test.dart';

import 'support/preview.dart';
import 'support/preview_room.dart';

Object? _answer(PreviewCase entry) {
  if (entry.input['do'] == 'seat') {
    final RestSeat seat = restSeat(entry.place('feet'), PreviewRoom(entry.input['blocks'], missing: entry.flag('missing')).at);
    return <String, Object?>{'at': placeJson(seat.at), 'yaw': seat.yaw};
  }
  final JsonMap? seat = entry.input['seat'] as JsonMap?;
  final Stance shown = restingStance(
    NpcPose.values.byName(entry.input['pose']! as String),
    (at: entry.place('at'), yaw: entry.number('yaw'), head: entry.number('head'), pitch: entry.number('pitch')),
    scale: entry.number('scale'),
    seat: seat == null ? null : (at: placeOf(seat['at'])!, yaw: asDouble(seat['yaw'])),
  );
  return <String, Object?>{'at': placeJson(shown.at), 'yaw': shown.yaw, 'head': shown.head, 'pitch': shown.pitch};
}

void main() {
  test('should sit and lie where the plugin puts a body', () => comparePreview('resting', _answer));
}
