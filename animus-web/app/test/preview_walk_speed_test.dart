import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/motion_check.dart';
import 'package:animus_editor/logic/motion/movement.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/mc/npc/npc_look.dart' show NpcPose;
import 'package:test/test.dart';

import 'support/preview.dart';

List<String> _look(GaitLook look) => <String>[look.pose.name, look.gait.name];

Map<String, Object?> _leg(PreviewCase entry) {
  final JsonMap definition = asMap(entry.input['definition']);
  final MovementProfile walk = MovementProfile.onRoute(definition['type']! as String, entry.number('width'), entry.number('height'), PathMode.walk);
  final double slow = entry.number('slow'), quick = entry.number('quick');
  final StyledLeg leg = StyledLeg(MovementSettings.of(definition), walk, definition['type']! as String, style: MovementStyle.named(entry.input['style']));
  final List<Object?> seen = <Object?>[
    <String, Object?>{'reach': leg.reach(slow), 'look': _look(leg.resting(NpcPose.sitting))},
  ];
  for (final Object? step in asList(entry.input['steps'])) {
    final bool water = asMap(step)['water'] == true, low = asMap(step)['low'] == true;
    seen.add(<String, Object?>{
      'look': _look(leg.moved(NpcPose.standing, medium: water ? MotionMedium.water : MotionMedium.ground, onGround: asMap(step)['ground'] == true, low: low)),
      'resting': _look(leg.resting(NpcPose.standing, inWater: water, low: low)),
      'finished': _look(leg.finished(NpcPose.standing, low: low)),
      'reach': leg.reach(slow, inWater: water),
      'fast': leg.reach(quick, inWater: water),
    });
  }
  return <String, Object?>{
    'height': leg.profile.height,
    'crawls': leg.crawls,
    'modes': <String>[for (final PathMode mode in leg.profile.modes) mode.name]..sort(),
    'seen': seen,
  };
}

Object? _bodies(PreviewCase entry) {
  final JsonMap definition = asMap(entry.input['definition']);
  final String type = definition['type']! as String;
  final MovementProfile route = MovementProfile.onRoute(
    type,
    entry.number('width'),
    entry.number('height'),
    PathMode.values.byName(entry.input['mode']! as String),
  );
  return <String, Object?>{
    for (final MovementStyle style in MovementStyle.values) style.name: _body(StyledLeg(MovementSettings.of(definition), route, type, style: style).profile),
  };
}

JsonMap _body(MovementProfile body) => <String, Object?>{
  'modes': <String>[for (final PathMode mode in body.modes) mode.name]..sort(),
  'height': body.height,
  'step': body.stepHeight,
  'jump': body.jumpHeight,
  'fall': body.maximumFall,
  'climbs': body.climbs,
  'doors': body.opensDoors,
};

Object? _answer(PreviewCase entry) {
  switch (entry.input['do']) {
    case 'speed':
      return <String, Object?>{'speed': walkSpeed(entry.number('attribute'), player: entry.flag('player'))};
    case 'jump':
      return <String, Object?>{'height': jumpReach(entry.number('strength'), entry.number('gravity'))};
    case 'step':
      return <String, Object?>{'distance': stepDistance(entry.number('perTick'), entry.integer('elapsed'))};
    case 'arrived':
      return <String, Object?>{
        'arrived': MovementSettings(arrivalMargin: entry.numberOrNull('margin')).arrived(Place(entry.number('distance'), 0, 0), Place.zero),
      };
    case 'stuck':
      return <String, Object?>{'stuck': MovementSettings(stuckTicks: entry.integer('afterTicks')).stuck(entry.integer('idle'))};
    case 'leg':
      return _leg(entry);
    case 'bodies':
      return _bodies(entry);
    default:
      final MovementSettings of = MovementSettings.of(asMap(entry.input['definition']));
      return <String, Object?>{
        'speed': of.speed,
        'avoidWater': of.avoidWater,
        'openDoors': of.openDoors,
        'stepHeight': of.stepHeight,
        'maximumFall': of.maximumFall,
        'pathRange': of.pathRange,
        'arrivalMargin': of.arrivalMargin,
        'stuck': of.stuckTicks == null ? null : <String, Object?>{'afterTicks': of.stuckTicks, 'teleport': of.stuckTeleports},
        'jumpHeight': of.jumpHeight,
        'gravity': of.gravity,
        'style': of.style.name,
        'onLand': of.landAvoided ? 'avoid' : 'walk',
        'autoSwim': of.autoSwim,
        'autoCrawl': of.autoCrawl,
      };
  }
}

void main() {
  test('should walk as fast and in the same pose as the plugin', () => comparePreview('walk-speed', _answer));

  test('should know the styles a route offers', () {
    expect(<String>[for (final MovementStyle style in MovementStyle.values) style.name], movementStyles);
    expect(<String>{
      for (final MovementStyle style in MovementStyle.values)
        if (style.flies) style.name,
    }, flyingStyles);
  });

  test('should take the speed of the route before the one of the NPC', () {
    expect(const MovementSettings(speed: 3).routeSpeed(1.5), 1.5);
    expect(const MovementSettings(speed: 3).routeSpeed(null), 3);
    expect(const MovementSettings().routeSpeed(null), 2);
  });
}
