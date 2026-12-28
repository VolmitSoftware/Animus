import 'dart:math' as math;

import '../rig_sampler.dart';
import 'bone_transform.dart';
import 'rig_playback.dart';

/// Something asked of a rig at a tick, such as `play`.
typedef RigOrder = ({int tick, void Function(RigPlayback playback) give});

/// One tick of a rig: what ran, what ended and what plays.
final class RigTick {
  const RigTick(this.fired, this.finished, this.layers);

  final List<FiredClipEvent> fired;
  final List<FinishedClip> finished;
  final List<Layer> layers;
}

/// A display entity on its way to its last transform.
final class _Shown {
  const _Shown(this.from, this.to, this.start, this.ticks);

  final BoneTransform from, to;
  final int start, ticks;

  BoneTransform at(double tick) => ticks == 0 ? to : from.toward(to, ((tick - start) / ticks).clamp(0, 1).toDouble());
}

/// A rig as a player sees it from tick 0 on: the server's segments and the
/// client's way through them. Any tick can be asked in any order.
final class RigShow {
  RigShow(this.rig, this.clip, {this.orders = const <RigOrder>[], this.yaw = _ahead, this.walking = _stands, this.sampleTicks = rigSampleTicks, this.keeps = true});

  /// One clip on layer 0 over whatever the rig does by itself.
  RigShow.clip(Rig rig, Clip? Function(String id) clip, String animation, {double speed = 1, LoopMode? loop})
    : this(
        rig,
        clip,
        orders: <RigOrder>[(tick: 0, give: (RigPlayback playback) => playback.play(animation, 0, speed: speed, loop: loop))],
      );

  static double _ahead(int tick) => 0;
  static bool _stands(int tick) => false;

  final Rig rig;
  final Clip? Function(String id) clip;
  final List<RigOrder> orders;

  /// The body's yaw, and whether it walks a route.
  final double Function(int tick) yaw;
  final bool Function(int tick) walking;
  final int sampleTicks;

  /// Whether earlier ticks can be asked for. One that runs for hours only
  /// goes on.
  final bool keeps;

  static const int _kept = 64;
  final List<_RigState> _states = <_RigState>[];
  _RigState? _last;

  /// The bones at [tick]: visuals and sockets where the client has them, the
  /// other bones where the clips put them.
  Map<String, BonePose> posesAt(double tick) {
    final _RigState state = _at(tick.floor());
    final double yawNow = yaw(state.tick);
    final Map<String, BonePose> poses = sampleRig(rig, state.playback.layersAt(state.tick), yawNow, tick);
    for (int at = 0; at < state.playback.bones.length; at++) {
      final ({String bone, String? socket}) shown = state.playback.bones[at];
      final BoneTransform transform = state.shown[at].at(tick);
      final BonePose pose = poses[shown.bone]!;
      final Affine matrix = transform.matrix;
      poses[shown.bone] = BonePose(
        rotation: pose.rotation,
        translation: pose.translation,
        scale: pose.scale,
        visible: !transform.isHidden,
        ownVisible: pose.ownVisible,
        model: shown.socket == null ? pose.model : matrix,
        visual: shown.socket == null ? matrix : pose.visual,
      );
    }
    return poses;
  }

  RigTick tickAt(int tick) {
    final _RigState state = _at(tick);
    return RigTick(state.fired, state.finished, state.playback.layersAt(state.tick));
  }

  _RigState _at(int asked) {
    final int tick = math.max(0, asked);
    if (_states.isEmpty) _states.add(_RigState.first(this));
    final _RigState kept = _states[math.min(tick ~/ _kept, _states.length - 1)];
    final _RigState? last = _last;
    _RigState state = last != null && last.tick <= tick && last.tick > kept.tick ? last : kept.copy();
    while (state.tick < tick) {
      state = state..step(this);
      if (keeps && state.tick == _states.length * _kept) _states.add(state.copy());
    }
    return _last = state;
  }
}

final class _RigState {
  _RigState(this.playback, this.shown, this.tick, this.fired, this.finished);

  factory _RigState.first(RigShow show) =>
      _RigState(RigPlayback(show.rig, show.clip), <_Shown>[], -1, const <FiredClipEvent>[], const <FinishedClip>[])..step(show);

  final RigPlayback playback;
  final List<_Shown> shown;
  int tick;
  List<FiredClipEvent> fired;
  List<FinishedClip> finished;

  _RigState copy() => _RigState(playback.copy(), List<_Shown>.of(shown), tick, fired, finished);

  void step(RigShow show) {
    tick++;
    for (final RigOrder order in show.orders) {
      if (order.tick == tick) order.give(playback);
    }
    playback.moving(show.walking(tick), tick);
    fired = playback.events(tick);
    finished = playback.drainFinished(tick);
    final RigFrame? frame = playback.plan(tick, show.yaw(tick), sampleTicks: show.sampleTicks);
    if (frame == null) return;
    for (int at = 0; at < frame.targets.length; at++) {
      final BoneTransform to = frame.targets[at];
      if (shown.length <= at) {
        shown.add(_Shown(to, to, tick, 0));
      } else if (frame.revisions[at] == frame.sequence) {
        final BoneTransform from = shown[at].at(tick.toDouble());
        shown[at] = _Shown(from, to.alongside(from), tick, frame.durations[at]);
      }
    }
  }
}
