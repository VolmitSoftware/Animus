import '../../mc/npc/npc_look.dart' show NpcPose;
import 'place.dart';

enum SwingHand { main, off }

/// An arm swing, [share] of the way through its six ticks.
final class ArmSwing {
  const ArmSwing(this.share, {this.hand = SwingHand.main});

  static const int ticks = 6;

  final double share;
  final SwingHand hand;

  @override
  bool operator ==(Object other) => other is ArmSwing && other.share == share && other.hand == hand;

  @override
  int get hashCode => Object.hash(share, hand);
}

/// An item held up for use since [ticks] ticks.
final class ItemUse {
  const ItemUse(this.ticks, {this.hand = SwingHand.main});

  final double ticks;
  final SwingHand hand;

  @override
  bool operator ==(Object other) => other is ItemUse && other.ticks == ticks && other.hand == hand;

  @override
  int get hashCode => Object.hash(ticks, hand);
}

/// What the client shows of a body beside its pose.
enum Gait { plain, sneaking, sprinting, gliding }

/// Everything about a body that changes from tick to tick. Yaws are absolute
/// and in Minecraft degrees: 0 looks south, 90 west.
final class BodyMotion {
  const BodyMotion({
    this.place = Place.zero,
    this.bodyYaw = 0,
    double? headYaw,
    this.headPitch = 0,
    this.walkPhase = 0,
    this.walkSpeed = 0,
    this.pose = NpcPose.standing,
    this.gait = Gait.plain,
    this.swing,
    this.hurt = 0,
    this.death = 0,
    this.using,
    this.speech,
  }) : headYaw = headYaw ?? bodyYaw;

  /// How long a hit shows red, and how long a body falls over.
  static const int hurtTicks = 10, deathTicks = 20;

  final Place place;
  final double bodyYaw, headYaw, headPitch;

  /// `WalkAnimationState.position` and `speed`; the legs follow from both.
  final double walkPhase, walkSpeed;
  final NpcPose pose;
  final Gait gait;
  final ArmSwing? swing;

  /// Ticks a hit still shows, from [hurtTicks] down to 0.
  final double hurt;

  /// Ticks since the body died, 0 while it lives.
  final double death;
  final ItemUse? using;

  /// The row above the name, with colour codes.
  final String? speech;

  static const Object _kept = Object();

  /// Pass null for [swing], [using] or [speech] to end them.
  BodyMotion copyWith({
    Place? place,
    double? bodyYaw,
    double? headYaw,
    double? headPitch,
    double? walkPhase,
    double? walkSpeed,
    NpcPose? pose,
    Gait? gait,
    Object? swing = _kept,
    double? hurt,
    double? death,
    Object? using = _kept,
    Object? speech = _kept,
  }) => BodyMotion(
    place: place ?? this.place,
    bodyYaw: bodyYaw ?? this.bodyYaw,
    headYaw: headYaw ?? this.headYaw,
    headPitch: headPitch ?? this.headPitch,
    walkPhase: walkPhase ?? this.walkPhase,
    walkSpeed: walkSpeed ?? this.walkSpeed,
    pose: pose ?? this.pose,
    gait: gait ?? this.gait,
    swing: identical(swing, _kept) ? this.swing : swing as ArmSwing?,
    hurt: hurt ?? this.hurt,
    death: death ?? this.death,
    using: identical(using, _kept) ? this.using : using as ItemUse?,
    speech: identical(speech, _kept) ? this.speech : speech as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is BodyMotion &&
      other.place == place &&
      other.bodyYaw == bodyYaw &&
      other.headYaw == headYaw &&
      other.headPitch == headPitch &&
      other.walkPhase == walkPhase &&
      other.walkSpeed == walkSpeed &&
      other.pose == pose &&
      other.gait == gait &&
      other.swing == swing &&
      other.hurt == hurt &&
      other.death == death &&
      other.using == using &&
      other.speech == speech;

  @override
  int get hashCode => Object.hash(place, bodyYaw, headYaw, headPitch, walkPhase, walkSpeed, pose, gait, swing, hurt, death, using, speech);
}
