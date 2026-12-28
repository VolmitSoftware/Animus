import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/seat.dart';
import 'package:test/test.dart';

import 'support/preview.dart';
import 'support/preview_room.dart';

Seat _seat(Object? json) => switch (<double>[for (final Object? part in asList(json)) asDouble(part)!]) {
  [final double x, final double y, final double z, final double attachment] => Seat(x, y, z, attachment: attachment),
  _ => throw FormatException('No seat: $json'),
};

Object? _answer(PreviewCase entry) {
  switch (entry.input['do']) {
    case 'seat':
      return <String, Object?>{'at': placeJson(_seat(entry.input['seat']).passenger(entry.place('at'), entry.number('yaw'), entry.number('attachment')))};
    case 'height':
      return <String, Object?>{'height': _seat(entry.input['seat']).heightWith(entry.number('height'), entry.number('attachment'), entry.number('rider'))};
    case 'off':
      return <String, Object?>{
        'places': <Object?>[for (final Object? place in dismountPlaces(entry.place('at'), entry.number('yaw'), entry.number('half')).map(placeJson)) place],
      };
    case 'reach':
      return <String, Object?>{
        'reaches': dismountReaches(
          entry.place('from'),
          entry.place('to'),
          entry.number('width'),
          entry.number('height'),
          PreviewRoom(entry.input['blocks']).at,
        ),
      };
    case 'reaches':
      final PreviewRoom room = PreviewRoom(entry.input['blocks']);
      return <String, Object?>{
        'reached': <bool>[
          for (final Object? off in asList(entry.input['offs']))
            dismountReaches(placeOf(asList(off)[0])!, placeOf(asList(off)[1])!, entry.number('width'), asDouble(asList(off)[2])!, room.at),
        ],
      };
    case 'steps':
      final PreviewRoom room = PreviewRoom(entry.input['blocks']);
      final List<MovementProfile> bodies = <MovementProfile>[for (final Object? body in asList(entry.input['bodies'])) _body(asMap(body))];
      return <String, Object?>{
        'found': <Object?>[
          for (final Object? step in asList(entry.input['steps']))
            switch (RideSteering(bodies[asInt(asList(step)[2])!], room.at).step(placeOf(asList(step)[0])!, placeOf(asList(step)[1])!)) {
              final RideStep made => <Object?>[_outcome(made), placeJson(made.place), made.grounded],
            },
        ],
      };
    default:
      final RideStep step = RideSteering(
        _body(entry.input),
        PreviewRoom(entry.input['blocks'], missing: entry.flag('missing')).at,
      ).step(entry.place('from'), entry.place('to'));
      return <String, Object?>{'outcome': _outcome(step), 'at': placeJson(step.place), 'grounded': step.grounded};
  }
}

String _outcome(RideStep step) => step.outcome == RideOutcome.unknown ? 'terrain_unavailable' : step.outcome.name;

MovementProfile _body(JsonMap json) => MovementProfile(
  modes: <PathMode>{for (final String mode in jsonStrings(json['modes'])) PathMode.values.byName(mode)},
  width: asDouble(json['width'])!,
  height: asDouble(json['height'])!,
  stepHeight: asDouble(json['step'])!,
  jumpHeight: asDouble(json['jump'])!,
  maximumFall: 3,
);

void main() {
  test('should seat, move and set down a rider as the plugin does', () => comparePreview('ride', _answer));
}
