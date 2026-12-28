/// How fast and in what pose an NPC moves, as `MovementSettings`,
/// `MovementStyle` and `StyledLeg` on the server decide it.
library;

import 'dart:math' as math;

import '../../mc/npc/npc_look.dart' show NpcPose;
import '../gui/gui_json.dart';
import '../npc/npc_attributes.dart' show attributesField, attributeNamespace;
import 'body_motion.dart' show Gait;
import 'motion_check.dart';
import 'movement_profile.dart';
import 'place.dart';

/// The way an NPC goes along a leg; [ratio] is its speed against a walk.
enum MovementStyle {
  walk(1),
  sneak(0.3),
  sprint(1.3),
  swim(1.3),
  crawl(0.3),
  fly(1),
  glide(2);

  const MovementStyle(this.ratio);

  final double ratio;

  static MovementStyle? named(Object? name) => name is String ? values.asNameMap()[name] : null;

  bool get flies => this == fly || this == glide;

  /// Swimming is faster only in water.
  double ratioIn({required bool water}) => this == swim && !water ? 1 : ratio;
}

/// The slowest and fastest an NPC moves, in blocks per second.
const double minimumSpeed = 1, maximumSpeed = 10;

/// The height of a crawling or swimming player.
const double crawlHeight = 0.6;

/// Blocks per second for the attribute `movement_speed`.
double walkSpeed(double attribute, {required bool player}) => (player ? 43.17 * attribute : 44.05 * attribute * attribute).clamp(minimumSpeed, maximumSpeed);

/// The highest point of a jump, at most three blocks.
double jumpReach(double strength, double gravity) {
  double height = 0, speed = strength;
  for (int tick = 0; tick < 200 && speed > 0 && height < 3; tick++) {
    height += speed;
    speed = (speed - gravity) * 0.98;
  }
  return math.min(3, height);
}

/// The length of a step when the last one was [elapsed] ticks ago.
double stepDistance(double perTick, int elapsed) => elapsed <= 1 ? perTick : math.max(perTick, math.min(1, perTick * elapsed));

/// The `movement` of a definition; its `attributes` fill what that leaves out.
final class MovementSettings {
  const MovementSettings({
    this.speed,
    this.avoidWater = true,
    this.openDoors = false,
    this.stepHeight,
    this.maximumFall,
    this.pathRange,
    this.arrivalMargin,
    this.stuckTicks,
    this.stuckTeleports = true,
    this.jumpHeight,
    this.gravity = 0.08,
    this.style = MovementStyle.walk,
    this.landAvoided = false,
    this.autoSwim = true,
    this.autoCrawl = false,
  });

  factory MovementSettings.of(JsonMap definition) {
    final JsonMap movement = asMap(definition['movement']), auto = asMap(movement['auto']), attributes = asMap(definition[attributesField]);
    double? attribute(String id) => asDouble(attributes[id] ?? attributes['$attributeNamespace$id']);
    final JsonMap? stuck = movement['stuck'] is JsonMap ? asMap(movement['stuck']) : null;
    final double? speed = attribute('movement_speed'), step = attribute('step_height'), fall = attribute('safe_fall_distance');
    final double? strength = attribute('jump_strength'), gravity = attribute('gravity');
    return MovementSettings(
      speed: asDouble(movement['speed']) ?? (speed == null ? null : walkSpeed(speed, player: definition['type'] == 'minecraft:player')),
      avoidWater: movement['avoidWater'] != false,
      openDoors: movement['openDoors'] == true,
      stepHeight: asDouble(movement['stepHeight']) ?? (step == null ? null : math.min(1.5, step)),
      maximumFall: asInt(movement['maximumFall']) ?? fall?.floor().clamp(0, 16),
      pathRange: asDouble(movement['pathRange']),
      arrivalMargin: asDouble(movement['arrivalMargin']),
      stuckTicks: stuck == null ? null : asInt(stuck['afterTicks']) ?? 100,
      stuckTeleports: stuck?['teleport'] != false,
      jumpHeight: strength == null && gravity == null ? null : jumpReach(strength ?? 0.42, gravity ?? 0.08),
      gravity: gravity ?? 0.08,
      style: MovementStyle.named(movement['style']) ?? MovementStyle.walk,
      landAvoided: movement['onLand'] == 'avoid',
      autoSwim: auto['swim'] != false,
      autoCrawl: auto['crawl'] == true,
    );
  }

  final double? speed, stepHeight, pathRange, arrivalMargin, jumpHeight;
  final bool avoidWater, openDoors;
  final int? maximumFall;

  /// How long without coming nearer counts as stuck, and whether the NPC is
  /// then moved to its goal; null never counts.
  final int? stuckTicks;
  final bool stuckTeleports;
  final double gravity;
  final MovementStyle style;

  /// Whether a swimming NPC keeps to water.
  final bool landAvoided;
  final bool autoSwim, autoCrawl;

  bool arrived(Place at, Place goal) => arrivalMargin != null && at.distance(goal) <= arrivalMargin!;
  bool stuck(int idleTicks) => stuckTicks != null && idleTicks > stuckTicks!;
  bool get teleportsWhenStuck => stuckTicks != null && stuckTeleports;

  /// How a leg goes on a route of mode [route], in [style] or its own.
  PathMode legMode(PathMode route, MovementStyle? style) => (style ?? this.style).flies ? PathMode.fly : route;

  /// The speed of a route: its own, otherwise the NPC's, otherwise the
  /// default of routes.
  double routeSpeed(double? route) => route ?? speed ?? 2;

  /// [profile] with this NPC's climb, drop, water and doors.
  MovementProfile apply(MovementProfile profile, String type, MovementStyle style) {
    final Set<PathMode> modes = style.flies
        ? const <PathMode>{PathMode.fly}
        : !avoidWater && profile.walks && !profile.swims && !profile.flies && !bodySinks(type)
        ? const <PathMode>{PathMode.walk, PathMode.swim}
        : profile.modes;
    final bool walks = modes.contains(PathMode.walk);
    return profile.copyWith(
      modes: modes,
      stepHeight: stepHeight,
      jumpHeight: jumpHeight,
      maximumFall: maximumFall,
      climbs: profile.climbs && walks,
      opensDoors: openDoors && walks || profile.opensDoors,
    );
  }
}

/// A pose and gait an NPC shows while it moves.
typedef GaitLook = ({NpcPose pose, Gait gait});

/// One leg of a route walked in a style.
final class StyledLeg {
  StyledLeg._(this.style, this.profile, this._player, this._autoSwim, this._standingHeight);

  /// [style] is the point's or route's own, otherwise the NPC's. [route] is
  /// the body on a route of its mode, before [movement].
  factory StyledLeg(MovementSettings movement, MovementProfile route, String type, {MovementStyle? style}) {
    final MovementStyle own = style ?? movement.style;
    final bool player = type == 'minecraft:player';
    final MovementProfile base = movement.apply(route, type, own);
    Set<PathMode> modes = base.modes;
    if (own == MovementStyle.swim && !bodySinks(type) && !base.flies) {
      modes = movement.landAvoided ? const <PathMode>{PathMode.swim} : const <PathMode>{PathMode.walk, PathMode.swim};
    }
    final bool walks = modes.contains(PathMode.walk), low = player && walks && (own == MovementStyle.crawl || movement.autoCrawl);
    return StyledLeg._(
      own,
      base.copyWith(modes: modes, height: low ? math.min(base.height, crawlHeight) : null, climbs: base.climbs && walks, opensDoors: base.opensDoors && walks),
      player,
      movement.autoSwim,
      base.height,
    );
  }

  final MovementStyle style;
  final MovementProfile profile;
  final bool _player, _autoSwim;
  final double _standingHeight;

  /// Whether each step looks for room to stand up.
  bool get crawls => profile.height < _standingHeight;

  /// The distance of the next tick at [speed] blocks per second.
  double reach(double speed, {bool inWater = false}) => math.min(maximumSpeed, speed * style.ratioIn(water: inWater)) / 20;

  /// The look after a step through [medium]; [low] when a body standing there
  /// would hit a block.
  GaitLook moved(NpcPose declared, {required MotionMedium medium, required bool onGround, bool low = false}) =>
      _look(declared, moving: true, airborne: !onGround, inWater: medium == MotionMedium.water, low: crawls && low);

  /// The look while the NPC waits between legs.
  GaitLook resting(NpcPose declared, {bool inWater = false, bool low = false}) =>
      _look(declared, moving: false, airborne: false, inWater: inWater, low: crawls && low);

  /// The look once the route has ended.
  GaitLook finished(NpcPose declared, {bool low = false}) => (pose: _player && crawls && low ? NpcPose.crawling : declared, gait: Gait.plain);

  GaitLook _look(NpcPose declared, {required bool moving, required bool airborne, required bool inWater, required bool low}) {
    if (!_player) {
      return (
        pose: declared,
        gait: switch (style) {
          MovementStyle.sneak => Gait.sneaking,
          MovementStyle.sprint when moving => Gait.sprinting,
          _ => Gait.plain,
        },
      );
    }
    if (low || style == MovementStyle.crawl) return (pose: NpcPose.crawling, gait: Gait.plain);
    if (inWater && moving && (style == MovementStyle.swim || _autoSwim)) return (pose: NpcPose.swimming, gait: Gait.sprinting);
    return switch (style) {
      MovementStyle.sneak => (pose: NpcPose.sneaking, gait: Gait.plain),
      MovementStyle.sprint when moving => (pose: declared, gait: Gait.sprinting),
      MovementStyle.glide when moving && airborne => (pose: declared, gait: Gait.gliding),
      _ => (pose: declared, gait: Gait.plain),
    };
  }
}
