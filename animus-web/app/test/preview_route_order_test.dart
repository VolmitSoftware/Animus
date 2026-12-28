import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/route_order.dart';
import 'package:test/test.dart';

import 'support/draws.dart';
import 'support/preview.dart';

Map<String, Object?>? _leg(RouteState state, RouteOrder route, PreviewCase entry) => switch (state.leg) {
  final RouteLeg leg => <String, Object?>{
    'goal': placeJson(leg.goal),
    'point': placeJson(leg.point),
    'arrival': leg.arrival,
    'wait': leg.wait,
    'speed': state.speed ?? route.speed,
    'style': route.styleTo(leg.arrival)?.name,
    'step': leg.step == null
        ? null
        : <String, Object?>{'recording': leg.step!.recording, 'from': leg.step!.fromTick, 'end': leg.step!.toTick ?? asInt(entry.input['recordingTicks'])},
  },
  null => null,
};

/// Follows the script of a case: a arrives, f fails, e asks for the exact
/// point, r resumes after a pause.
Map<String, Object?> _answer(PreviewCase entry) {
  final RouteOrder route = RouteOrder(asMap(entry.input['route']), home: entry.place('home'));
  Place at = entry.place('start');
  RouteState state = route.start(const RouteState(), at, entry.draws);
  final List<Object?> legs = <Object?>[_leg(state, route, entry)];
  for (final String act in (entry.input['script']! as String).split('')) {
    final RouteLeg? now = state.leg;
    if (now == null) {
      legs.add(_leg(route.start(state, at, entry.draws), route, entry));
      break;
    }
    if (act == 'a') at = now.goal ?? at;
    final RouteState? next = switch (act) {
      'a' => now.pause ? route.resume(state, at, entry.draws) : route.arrived(state, at, entry.draws),
      'f' => route.failed(state),
      'e' => route.exact(state),
      _ => route.resume(state, at, entry.draws),
    };
    legs.add(next == null ? null : _leg(next, route, entry));
    state = next ?? state;
  }
  return <String, Object?>{'legs': legs, 'complete': state.complete, 'endless': route.endless, 'used': entry.draws.used};
}

void main() {
  test('should lead a route to the same points as the plugin', () => comparePreview('route-order', _answer));

  test('should go back to an earlier state unchanged', () {
    final RouteOrder route = RouteOrder(const <String, Object?>{
      'loop': true,
      'points': <Object?>[
        <String, Object?>{'x': 0, 'y': 64, 'z': 0},
        <String, Object?>{'x': 5, 'y': 64, 'z': 0},
      ],
    });
    final Draws none = Draws(const <double>[]);
    final RouteState first = route.start(const RouteState(), Place.zero, none);
    final RouteState second = route.arrived(first, Place.zero, none);
    expect(route.arrived(first, Place.zero, none).leg!.arrival, second.leg!.arrival);
    expect(first.leg!.arrival, 0);
  });

  test('should call a sequence endless that a junction traps', () {
    Map<String, Object?> point(double x, [int? to]) => <String, Object?>{
      'x': x,
      'y': 64,
      'z': 0,
      if (to != null)
        'next': <Object?>[
          <String, Object?>{'to': to},
        ],
    };
    expect(
      RouteOrder(<String, Object?>{
        'points': <Object?>[point(0, 1), point(1, 0), point(2)],
      }).endless,
      isTrue,
    );
    expect(
      RouteOrder(<String, Object?>{
        'points': <Object?>[point(0, 2), point(1, 0), point(2)],
      }).endless,
      isFalse,
    );
  });
}
