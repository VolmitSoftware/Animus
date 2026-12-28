import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/proximity.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  final List<NearCircle> circles = <NearCircle>[
    for (final JsonMap circle in asList(entry.input['circles']).map(asMap))
      (key: circle['key']! as String, leaves: circle['phase'] == 'leave', radius: asDouble(circle['radius'])!),
  ];
  Nearness state = const Nearness();
  final List<Object?> events = <Object?>[];
  for (final (int tick, Object? player) in asList(entry.input['player']).indexed) {
    final List<String> fired;
    (state, fired) = state.step(
      tick,
      circles,
      npc: entry.place('npc'),
      player: placeOf(player)!,
      hidden: asList(entry.input['hidden']).contains(tick),
      every: entry.integer('every'),
      most: entry.integer('tracked'),
    );
    events.add(fired);
  }
  return <String, Object?>{'events': events};
}

void main() {
  test('should notice who comes and goes as the plugin does', () => comparePreview('proximity', _answer));
}
