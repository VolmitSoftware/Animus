import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/reach.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

PressBody _body(Object? json) => (min: placeOf(asMap(json)['min'])!, max: placeOf(asMap(json)['max'])!, alive: asMap(json)['alive'] == true);

Object? _answer(PreviewCase entry) {
  final Place from = entry.place('from'), along = entry.place('along');
  switch (entry.input['do']) {
    case 'ray':
      return <String, Object?>{'distance': rayDistance(from, along, entry.place('min'), entry.place('max'), entry.number('reach'))};
    case 'aim':
      return <String, Object?>{'aimed': aimedAt(from, along, asList(entry.input['bodies']).map(_body).toList())};
    default:
      final List<Object?> presses = <Object?>[];
      int? last;
      for (final Object? tick in asList(entry.input['ticks'])) {
        final Press done = press(asInt(tick)!, from, along, _body(entry.input['body']), last: last, clear: (Place at) => entry.flag('clear'));
        last = done.last;
        presses.add(<String, Object?>{'refused': done.refusal == null ? null : javaConstant(done.refusal!.name), 'at': placeJson(done.at)});
      }
      return <String, Object?>{'presses': presses};
  }
}

void main() {
  test('should reach the NPC a press of the plugin reaches', () => comparePreview('reach', _answer));
}
