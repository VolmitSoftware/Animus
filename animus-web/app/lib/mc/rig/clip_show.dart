import '../../logic/motion/rig_playback.dart';
import '../../logic/motion/rig_show.dart';
import '../../logic/rig_sampler.dart';

/// Where a playhead stands in a clip, and whether it is on the way back.
typedef ClipMoment = ({double tick, bool backwards});

/// An open clip as players see it while it plays: the segments the server
/// sends and the client's way through them. A clip that repeats shows a round
/// that has settled, so its end runs into its start.
final class ClipShow {
  /// One that plays once starts from [idle] and goes back to it.
  ClipShow(Rig rig, this.clip, {Clip? idle})
    : _show = RigShow(
        rig,
        (String id) => switch (id) {
          _ when id == clip.id => clip,
          _ when id == idle?.id => idle,
          _ => null,
        },
        orders: <RigOrder>[(tick: _lead, give: (RigPlayback playback) => playback.play(clip.id, _lead))],
      );

  /// Ticks that the rig stands there before the clip begins.
  static const int _lead = rigSampleTicks;

  final Clip clip;
  final RigShow _show;

  /// The bones at [tick] of the clip, ahead with a yaw of 0.
  Map<String, BonePose> at(double tick, {bool backwards = false}) => _show.posesAt(_moment(tick, backwards: backwards));

  /// Where [tick] lies in the round that is shown, and that round.
  double _moment(double tick, {bool backwards = false}) => _begin + (backwards ? 2 * clip.durationTicks - tick : tick);

  double get _begin => _lead + _round;

  double get _round => switch (clip.loop) {
        LoopMode.loop => clip.durationTicks,
        LoopMode.pingpong => 2 * clip.durationTicks,
        LoopMode.once || LoopMode.hold => 0,
      };

  /// What fires on the way to [to] from [from], where it stood before. A
  /// playhead that just started also takes what is where it stands.
  List<ClipEvent> fires(ClipMoment from, ClipMoment to, {bool starts = false}) {
    final double before = _moment(from.tick, backwards: from.backwards), now = _moment(to.tick, backwards: to.backwards);
    return <ClipEvent>[
      if (starts && before == before.floorToDouble()) ..._firedAt(before.toInt()),
      if (now >= before)
        ..._between(before, now)
      else ...<ClipEvent>[
        ..._between(before, _begin + _round),
        ..._between(_begin, now),
      ],
    ];
  }

  Iterable<ClipEvent> _between(double after, double until) sync* {
    for (int tick = after.floor() + 1; tick <= until; tick++) {
      yield* _firedAt(tick);
    }
  }

  Iterable<ClipEvent> _firedAt(int tick) => _show.tickAt(tick).fired.where((FiredClipEvent each) => each.animation == clip.id).map((FiredClipEvent each) => each.event);

  /// The bones [ticks] after a clip that plays once has ended.
  Map<String, BonePose> after(double ticks) => _show.posesAt(_lead + clip.durationTicks + ticks);
}

/// [poses] on a body that is turned to [yaw].
Map<String, BonePose> turnedPoses(Map<String, BonePose> poses, double yaw) {
  if (yaw == 0) return poses;
  final Affine turn = Affine.rotationY(-yaw);
  return poses.map((String bone, BonePose pose) => MapEntry<String, BonePose>(
        bone,
        BonePose(
          rotation: pose.rotation,
          translation: pose.translation,
          scale: pose.scale,
          visible: pose.visible,
          ownVisible: pose.ownVisible,
          model: turn * pose.model,
          visual: pose.visual == null ? null : turn * pose.visual!,
        ),
      ));
}
