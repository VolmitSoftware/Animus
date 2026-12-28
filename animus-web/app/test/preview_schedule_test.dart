import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/schedule_plan.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  final List<JsonMap> locations = asList(entry.input['locations']).map(asMap).toList();
  switch (entry.input['do']) {
    case 'slot':
      final int? slot = scheduleSlot(locations, entry.integer('time'), storm: entry.flag('storm'));
      return <String, Object?>{'slot': slot, 'places': slot == null ? <Object?>[] : scheduleCandidates(locations, slot, storm: entry.flag('storm'))};
    case 'pick':
      return <String, Object?>{'picked': schedulePick(locations, asList(entry.input['from']).cast<int>(), entry.draws)};
    case 'wander':
      final JsonMap location = asMap(entry.input['location']);
      final Object? at = placeJson(scheduleWander(location, entry.draws));
      return <String, Object?>{'at': at, 'goal': placeJson(scheduleGoal(location)), 'used': entry.draws.used};
    case 'rest':
      return <String, Object?>{
        'wait': scheduleWait(entry.input['wait'], entry.draws) / 20,
        'stay': entry.input['stay'] == null
            ? null
            : scheduleWait(entry.input['stay'], PreviewCase(<String, Object?>{'name': '', 'in': entry.input, 'out': null}).draws) / 20,
      };
    case 'wait':
      return <String, Object?>{'wait': scheduleWait(entry.input['seconds'], entry.draws) / 20};
    default:
      return <String, Object?>{'at': placeJson(facingPlace(entry.place('from'), entry.number('yaw'), entry.number('pitch')))};
  }
}

void main() {
  test('should send an NPC where the plugin sends it', () => comparePreview('schedule', _answer));
}
