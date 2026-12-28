import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/route_pause.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Map<String, Object?> _answer(PreviewCase entry) {
  final RoutePause settings = RoutePause.fromJson(asMap(entry.input['pause']));
  final Set<int> asked = <int>{for (final Object? tick in asList(entry.input['asked'])) asInt(tick)!};
  PauseClock clock = const PauseClock();
  final List<List<int>> each = <List<int>>[];
  for (int tick = 0; tick < entry.integer('ticks'); tick++) {
    final bool due = !clock.paused(tick) && clock.checkDue(tick);
    if (due) clock = clock.checked(tick);
    final PauseClock after = asked.contains(tick) ? clock.pause(settings, tick) : clock;
    final bool stopped = !identical(after, clock);
    clock = after;
    each.add(<int>[due ? 1 : 0, stopped ? 1 : 0, clock.paused(tick) ? 1 : 0]);
  }
  return <String, Object?>{
    'range': settings.playerRange,
    'onClick': settings.onClick,
    'stands': settings.ticks,
    'lockout': settings.lockoutTicks,
    'each': each,
  };
}

void main() {
  test('should stop a route as long and as often as the plugin', () => comparePreview('route-pause', _answer));
}
