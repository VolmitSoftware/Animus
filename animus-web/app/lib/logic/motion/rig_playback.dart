import 'dart:math' as math;

import '../rig_sampler.dart';
import 'bone_transform.dart';
import 'place.dart';
import 'seat.dart';

const int rigLayers = 4;

/// The shortest segment a server draws unless its settings say otherwise.
const int rigSampleTicks = 2;
const int _longestSegment = 20, _longestFade = 40, _eventsPerTick = 16;
const double _slowest = .25, _fastest = 4;
const double _placeTolerance = .01;
final double _turnTolerance = math.sin(.5 * math.pi / 180);

/// A played clip that reached its end: a once clip stopped, a hold clip stands
/// on its last frame.
typedef FinishedClip = ({String animation, int layer});

/// An event of a clip that came due.
typedef FiredClipEvent = ({String animation, int layer, ClipEvent event});

/// What the bones are sent from [start] on: where each is [ticks] later, in the
/// order of [RigPlayback.bones].
final class RigFrame {
  const RigFrame(this.sequence, this.start, this.ticks, this.targets, this.durations, this.revisions);

  final int sequence, start, ticks;
  final List<BoneTransform> targets;

  /// How long each bone takes; 0 where it appears or goes.
  final List<int> durations;

  /// The frame that last changed each bone. The others are not sent again.
  final List<int> revisions;
}

final class _Playing {
  _Playing(this.clip, this.speed, this.loop, this.start, {required this.explicit}) : evented = start - 1;

  final Clip clip;
  final double speed;
  final LoopMode? loop;
  final int start;

  /// Played by somebody, not idle or walk by itself.
  final bool explicit;
  int? fadeStart;
  int fadeTicks = 0;
  bool reported = false;

  /// The last tick whose events ran.
  int evented;

  LoopMode get mode => loop ?? clip.loop;

  _Playing copy() => _Playing(clip, speed, loop, start, explicit: explicit)
    ..fadeStart = fadeStart
    ..fadeTicks = fadeTicks
    ..reported = reported
    ..evented = evented;

  Layer at(int tick) {
    final int? fading = fadeStart;
    final double weight = fading == null
        ? 1
        : fadeTicks == 0
        ? 0
        : 1 - (tick - fading) / fadeTicks;
    return Layer(clip, speed: speed, start: start.toDouble(), loop: loop, weight: weight.clamp(0, 1).toDouble());
  }

  bool fadedBy(int tick) => fadeStart != null && tick >= fadeStart! + fadeTicks;
}

/// What plays on one rig, as `RigPlayback`: four layers, the rig's idle and
/// walk clips on layer 0 while nothing else plays there, and the segments that
/// go to the client. Ticks only go on; `RigShow` can go back.
final class RigPlayback {
  RigPlayback(this.rig, this._clip, {this.seat = const Seat(0, 0, 0), this.scale = 1, int now = 0}) {
    if (!(scale > 0) || !scale.isFinite) throw ArgumentError.value(scale, 'scale', 'A rig has a size above 0');
    _ambient(now);
  }

  RigPlayback._of(RigPlayback other) : rig = other.rig, _clip = other._clip, seat = other.seat, scale = other.scale {
    for (int at = 0; at < rigLayers; at++) {
      _layers[at] = other._layers[at]?.copy();
    }
    _finished.addAll(other._finished);
    _moving = other._moving;
    _changed = other._changed;
    _frame = other._frame;
    _plannedYaw = other._plannedYaw;
    _sequence = other._sequence;
  }

  final Rig rig;
  Clip? Function(String id) _clip;

  /// The point of the body that carries the bones; they are placed from there.
  final Seat seat;
  final double scale;

  final List<_Playing?> _layers = List<_Playing?>.filled(rigLayers, null);
  final List<FinishedClip> _finished = <FinishedClip>[];
  bool _moving = false, _changed = true;
  RigFrame? _frame;
  double _plannedYaw = 0;
  int _sequence = 0;

  /// The bones that show something, then the bone of each socket.
  late final List<({String bone, String? socket})> bones = <({String bone, String? socket})>[
    for (final Bone bone in rig.bones)
      if (bone.visual != null) (bone: bone.id, socket: null),
    for (final MapEntry<String, String> socket in rig.sockets.entries)
      if (rig.bones.any((Bone bone) => bone.id == socket.value)) (bone: socket.value, socket: socket.key),
  ];

  RigFrame? get frame => _frame;

  /// The same state, to go on from twice.
  RigPlayback copy() => RigPlayback._of(this);

  /// The layers as they play at [tick], for `sampleRig`.
  List<Layer> layersAt(int tick) => <Layer>[
    for (final _Playing? playing in _layers)
      if (playing != null) playing.at(tick),
  ];

  /// What a layer plays, or null.
  ({String animation, bool ambient, bool fading})? playing(int layer) => switch (_layers[layer]) {
    final _Playing playing => (animation: playing.clip.id, ambient: !playing.explicit, fading: playing.fadeStart != null),
    null => null,
  };

  /// The clips changed: later plays and the idle and walk clips take the new
  /// ones.
  void clips(Clip? Function(String id) find, int now) {
    _clip = find;
    if (_layers[0]?.explicit == false) _layers[0] = null;
    if (_layers[0] == null) _ambient(now);
    _changed = true;
  }

  /// Throws where the server refuses to play it.
  void play(String animation, int now, {double speed = 1, LoopMode? loop, int layer = 0}) {
    if (layer < 0 || layer >= rigLayers) throw RangeError.range(layer, 0, rigLayers - 1, 'layer');
    if (!(speed >= _slowest && speed <= _fastest)) throw ArgumentError.value(speed, 'speed', 'A clip plays $_slowest to $_fastest times as fast');
    final Clip clip = _clip(animation) ?? (throw ArgumentError.value(animation, 'animation', 'There is no such animation'));
    if (clip.rig != rig.id) throw ArgumentError.value(animation, 'animation', 'It animates ${clip.rig}, not ${rig.id}');
    _layers[layer] = _Playing(clip, speed, loop, now, explicit: true);
    _changed = true;
  }

  /// Stops one layer or, without [layer], all that were played.
  void stop(int now, {int? layer, int fadeTicks = 0}) {
    RangeError.checkValueInInterval(fadeTicks, 0, _longestFade, 'fadeTicks');
    if (layer != null) RangeError.checkValueInInterval(layer, 0, rigLayers - 1, 'layer');
    for (int at = 0; at < rigLayers; at++) {
      final _Playing? playing = _layers[at];
      if (layer != null && layer != at || playing == null || !playing.explicit) continue;
      if (fadeTicks == 0) {
        _clear(at, now);
      } else if (playing.fadeStart == null) {
        playing.fadeStart = now;
        playing.fadeTicks = fadeTicks;
      }
    }
    _changed = true;
  }

  /// Whether the body walks a route: layer 0 changes between idle and walk
  /// when it is free.
  void moving(bool walking, int now) {
    if (walking == _moving) return;
    _moving = walking;
    if (_layers[0]?.explicit != true) _ambient(now);
  }

  void _clear(int layer, int now) {
    _layers[layer] = null;
    if (layer == 0) _ambient(now);
  }

  void _ambient(int now) {
    final String? name = (_moving ? rig.animations['walk'] : null) ?? rig.animations['idle'];
    Clip? clip = name == null ? null : _clip(name);
    if (clip?.rig != rig.id) clip = null;
    final _Playing? current = _layers[0];
    if (clip != null && current != null && !current.explicit && current.clip.id == clip.id) return;
    _layers[0] = clip == null ? null : _Playing(clip, 1, null, now, explicit: false);
    _changed = true;
  }

  /// Takes away what ended or faded by [now]; a played clip that ended is
  /// told once.
  List<FinishedClip> drainFinished(int now) {
    for (int at = 0; at < rigLayers; at++) {
      final _Playing? playing = _layers[at];
      if (playing == null) continue;
      if (playing.fadedBy(now)) {
        _clear(at, now);
        _changed = true;
        continue;
      }
      if (!playing.explicit || playing.fadeStart != null || playing.reported || !playing.at(now).endedBy(now.toDouble())) continue;
      playing.reported = true;
      _finished.add((animation: playing.clip.id, layer: at));
      if (playing.mode == LoopMode.once) {
        _clear(at, now);
        _changed = true;
      }
    }
    final List<FinishedClip> result = List<FinishedClip>.of(_finished);
    _finished.clear();
    return result;
  }

  /// The events since the last call, by layer. A fading clip has none, and a
  /// gap longer than a round has each event of a loop once.
  List<FiredClipEvent> events(int now) {
    final List<FiredClipEvent> fired = <FiredClipEvent>[];
    for (int at = 0; at < rigLayers; at++) {
      final _Playing? playing = _layers[at];
      if (playing == null) continue;
      final int from = playing.evented;
      playing.evented = math.max(from, now);
      if (playing.fadeStart != null || now <= from) continue;
      final double duration = playing.clip.durationTicks, until = (now - playing.start) * playing.speed;
      final double period = switch (playing.mode) {
        LoopMode.loop => duration,
        LoopMode.pingpong => 2 * duration,
        LoopMode.once || LoopMode.hold => double.infinity,
      };
      final double after = math.max((from - playing.start) * playing.speed, until - period);
      for (final ClipEvent event in playing.clip.events) {
        final double tick = event.tick.toDouble();
        int times = _passes(tick, period, after, until);
        if (playing.mode == LoopMode.pingpong && tick != 0 && tick != duration) times += _passes(period - tick, period, after, until);
        for (int time = 0; time < times; time++) {
          if (fired.length >= _eventsPerTick) return fired;
          fired.add((animation: playing.clip.id, layer: at, event: event));
        }
      }
    }
    return fired;
  }

  /// How often [position] or a round later lies in ([after], [until]].
  static int _passes(double position, double period, double after, double until) {
    if (period.isInfinite) return after < position && position <= until ? 1 : 0;
    final double first = math.max(0, ((after - position) / period).floorToDouble() + 1), last = ((until - position) / period).floorToDouble();
    return math.max(0, last - first + 1).toInt();
  }

  bool due(int now, double yaw) {
    final RigFrame? frame = _frame;
    return frame == null || _changed || yaw != _plannedYaw || now >= frame.start + frame.ticks;
  }

  /// The next segment, or null while the last one still holds. It grows in
  /// steps of [sampleTicks] while every bone moves on a straight line.
  RigFrame? plan(int now, double yaw, {int sampleTicks = rigSampleTicks}) {
    if (!due(now, yaw)) return null;
    final int step = sampleTicks.clamp(1, _longestSegment);
    int limit = now + _longestSegment;
    for (final _Playing? playing in _layers) {
      if (playing == null) continue;
      if (playing.fadeStart case final int fading) limit = math.min(limit, math.max(now + 1, fading + playing.fadeTicks));
      if (playing.explicit && (playing.mode == LoopMode.once || playing.mode == LoopMode.hold)) {
        final int end = playing.start + (playing.clip.durationTicks / playing.speed).ceil();
        if (end > now) limit = math.min(limit, end);
      }
    }
    int length = math.min(step, limit - now);
    final List<_Sample> samples = <_Sample>[_sample(now, yaw), _sample(now + length, yaw)];
    while (length + step <= limit - now) {
      final _Sample next = _sample(now + length + step, yaw);
      if (!next.showsAs(samples.last)) break;
      samples.add(next);
      if (!_straight(samples)) {
        samples.removeLast();
        break;
      }
      length += step;
    }
    final _Sample first = samples.first, last = samples.last;
    final Place point = seat.passenger(const Place(0, 0, 0), yaw, 0);
    final RigFrame? earlier = _frame;
    _sequence++;
    final List<BoneTransform> targets = <BoneTransform>[
      for (int at = 0; at < bones.length; at++)
        (last.visible[at] ? BoneTransform.of(last.matrices[at]) : BoneTransform.hidden(last.matrices[at]))
            .scaled(scale)
            .moved(-point.x * scale, -point.y * scale, -point.z * scale),
    ];
    _plannedYaw = yaw;
    _changed = false;
    return _frame = RigFrame(
      _sequence,
      now,
      length,
      targets,
      <int>[for (int at = 0; at < bones.length; at++) last.visible[at] && first.visible[at] ? length : 0],
      <int>[for (int at = 0; at < bones.length; at++) earlier != null && earlier.targets[at].isSame(targets[at]) ? earlier.revisions[at] : _sequence],
    );
  }

  _Sample _sample(int tick, double yaw) {
    final Map<String, BonePose> poses = sampleRig(rig, layersAt(tick), yaw, tick.toDouble());
    return _Sample(
      <Affine>[for (final ({String bone, String? socket}) shown in bones) shown.socket == null ? poses[shown.bone]!.visual! : poses[shown.bone]!.model],
      <bool>[for (final ({String bone, String? socket}) shown in bones) poses[shown.bone]!.visible],
    );
  }

  static bool _straight(List<_Sample> samples) {
    final int spans = samples.length - 1;
    for (int at = 1; at < spans; at++) {
      final double part = at / spans;
      for (int bone = 0; bone < samples.first.matrices.length; bone++) {
        final List<double> from = samples.first.matrices[bone].m, to = samples.last.matrices[bone].m, between = samples[at].matrices[bone].m;
        for (int entry = 0; entry < 12; entry++) {
          final double off = (from[entry] + (to[entry] - from[entry]) * part - between[entry]).abs();
          if (off > (entry % 4 == 3 ? _placeTolerance : _turnTolerance)) return false;
        }
      }
    }
    return true;
  }
}

final class _Sample {
  const _Sample(this.matrices, this.visible);

  final List<Affine> matrices;
  final List<bool> visible;

  bool showsAs(_Sample other) {
    for (int at = 0; at < visible.length; at++) {
      if (visible[at] != other.visible[at]) return false;
    }
    return true;
  }
}
