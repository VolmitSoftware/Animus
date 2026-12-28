import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/look_close.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

(double, double) _pair(Object? json) => switch (json) {
  [final num a, final num b] => (a.toDouble(), b.toDouble()),
  _ => throw FormatException('No pair: $json'),
};

Map<String, Object?>? _facing(Facing? facing) => facing == null ? null : <String, Object?>{'yaw': facing.yaw, 'pitch': facing.pitch};

Map<String, Object?>? _settings(LookClose? look) => look == null
    ? null
    : <String, Object?>{
        'range': look.range,
        'lineOfSight': look.lineOfSight,
        'whileNavigating': look.whileNavigating,
        'npcs': look.npcs,
        'headOnly': look.headOnly,
        'perPlayer': look.perPlayer,
        'permissions': look.permissions,
        'switchTicks': look.switchTicks,
        'turnRate': switch (look.turnRate) {
          (yaw: final double yaw, pitch: final double pitch) => <double>[yaw, pitch],
          null => null,
        },
        'random': switch (look.randomLook) {
          final RandomLook random => <String, Object?>{
            'active': random.active,
            'delayTicks': random.delayTicks,
            'yaw': <double>[random.yaw.$1, random.yaw.$2],
            'pitch': <double>[random.pitch.$1, random.pitch.$2],
          },
          null => null,
        },
      };

Object? _answer(PreviewCase entry) {
  switch (entry.input['do']) {
    case 'facing':
      return _facing(facingFrom(entry.place('eye'), entry.place('target')));
    case 'eye':
      return <String, Object?>{'eye': placeJson(eyeOf(entry.place('feet'), entry.number('height')))};
    case 'turn':
      final (double yaw, double pitch) = _pair(entry.input['target']);
      return _facing(
        turnToward(
          (yaw: entry.number('yaw'), pitch: entry.number('pitch')),
          (yaw: yaw, pitch: pitch),
          rate: entry.input['rate'] == null ? null : (yaw: _pair(entry.input['rate']).$1, pitch: _pair(entry.input['rate']).$2),
          ticks: entry.integer('ticks'),
        ),
      );
    case 'random':
      final Facing facing = RandomLook(yaw: _pair(entry.input['yaw']), pitch: _pair(entry.input['pitch'])).pick(entry.draws);
      return <String, Object?>{'facing': _facing(facing), 'used': entry.draws.used};
    case 'choose':
      final String? player = LookClose(switchTicks: entry.integer('switchTicks'))
          .choose<String>(jsonStrings(entry.input['ranked']), current: asString(entry.input['current']), due: entry.flag('due'), random: entry.draws);
      return <String, Object?>{'player': player, 'used': entry.draws.used};
    case 'ranked':
      final List<LookCandidate<String>> order = LookClose(range: entry.number('range')).ranked<String>(entry.place('eye'), <LookCandidate<String>>[
        for (final Object? one in asList(entry.input['candidates']))
          (who: asMap(one)['name']! as String, eye: placeOf(asMap(one)['eye'])!, viewing: asMap(one)['viewing'] == true),
      ]);
      return <String, Object?>{
        'order': <String>[for (final LookCandidate<String> one in order) one.who],
      };
    default:
      return _settings(
        LookClose.of(<String, Object?>{
          'modules': <String, Object?>{lookCloseModule: entry.input['module']},
        }),
      );
  }
}

void main() {
  test('should look and turn as the plugin does', () => comparePreview('look', _answer));

  test('should not look at anybody without the module', () => expect(LookClose.of(const <String, Object?>{}), isNull));

  test('should be looked at only with every permission', () {
    const LookClose look = LookClose(permissions: <String>['town.friend', 'town.guest']);
    expect(look.admits((String permission) => permission == 'town.friend'), isFalse);
    expect(look.admits((String permission) => true), isTrue);
  });

  test('should have the eye above the feet', () => expect(eyeOf(Place.zero, 1.8).y, closeTo(1.44, 1e-9)));
}
