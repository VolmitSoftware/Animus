import 'package:block_stage/block_stage.dart' show StageThing, Vector3;

import '../../logic/gui/gui_json.dart' show asDouble;
import '../../logic/motion/effect_place.dart';
import '../../logic/motion/place.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/rig_sampler.dart' hide Vector3;
import '../../mc/npc/npc_picture.dart' show vectorOf;
import '../../mc/rig/clip_show.dart';
import '../../mc/theatre/event_effects.dart';
import 'playback.dart';

/// The clip of a playhead on a stage. While it plays, the bones move as the
/// client moves them and the events happen. While it stands, the bones are
/// where the file has them, so that keyframes and handles fit.
final class ClipPlay {
  ClipPlay(this._player);

  final Playback _player;

  Rig? _rig;
  Clip? _clip, _before;
  ClipShow? _show, _ends;

  /// Where the playhead was when its events last happened, while it plays.
  ClipMoment? _stood, _stepped;
  double _last = 0;

  /// It has come round since it took over from the clip before.
  bool _round = false;

  final List<({int until, List<StageThing> things})> _left = <({int until, List<StageThing> things})>[];
  int _count = 0;

  /// The bones of [rig] at the playhead of [clip], ahead with a yaw of 0.
  /// [idle] is what the rig does without it. After [before], which played
  /// once, [clip] takes over where that one ended.
  Map<String, BonePose> poses(Rig rig, Clip? clip, {Clip? idle, Clip? before}) {
    if (clip == null || !_player.playing) {
      // The last tick of a loop is its first otherwise.
      final double tick = clip?.loop == LoopMode.loop && _player.tick >= clip!.durationTicks ? _player.tick - 1e-6 : _player.tick;
      return sampleRig(rig, <Layer>[if (clip != null) Layer(clip)], 0, tick);
    }
    if (!identical(rig, _rig) || !identical(clip, _clip) || !identical(before, _before)) {
      _rig = rig;
      _clip = clip;
      _before = before;
      _show = ClipShow(rig, clip, idle: idle);
      _ends = before == null ? null : ClipShow(rig, before, idle: clip);
      _round = false;
      _last = 0;
      _stood = null;
    }
    if (_player.tick < _last) _round = true;
    _last = _player.tick;
    return _round || _ends == null ? _show!.at(_player.tick, backwards: _player.backwards) : _ends!.after(_player.tick);
  }

  /// Ticks that have gone by since the last call, while it plays.
  double step() {
    final ClipMoment? from = _stepped;
    final ClipMoment here = (tick: _player.tick, backwards: _player.backwards);
    _stepped = _player.playing ? here : null;
    if (from == null || !_player.playing) return 0;
    final double length = _player.length ?? 0;
    double at(ClipMoment moment) => moment.backwards ? 2 * length - moment.tick : moment.tick;
    final double gone = at(here) - at(from);
    return gone < 0 ? gone + (_player.turns ? 2 * length : length) : gone;
  }

  /// Lets the events happen that the playhead has passed since the last look,
  /// at a body [tall] blocks high with its feet at [feet]. [now] is the clock
  /// of the stage.
  void pass(double now, {required Vector3 feet, required double tall}) {
    if (!_player.playing || _show == null) {
      _stood = null;
      return;
    }
    final ClipMoment here = (tick: _player.tick, backwards: _player.backwards), from = _stood ?? here;
    for (final ClipEvent each in _show!.fires(from, here, starts: _stood == null)) {
      final StageEvent event = StageEvent(now.floor(), '', each.capability.replaceFirst('animus:', ''), each.arguments);
      final Vector3 at = vectorOf(effectPlace(Place(feet.x, feet.y, feet.z), tall, height: asDouble(each.arguments['height'])));
      final int count = _count++;
      _left.add((until: event.tick + effectLength(event), things: eventEffects(event, key: 'events/$count', at: at, seed: count)));
    }
    _stood = here;
  }

  /// What the events have left at [now].
  List<StageThing> left(double now) {
    // A clock that went back has lost what was there.
    _left.removeWhere((({int until, List<StageThing> things}) each) => each.until <= now || each.until - now > effectTicks + 1);
    return <StageThing>[for (final ({int until, List<StageThing> things}) each in _left) ...each.things];
  }

  /// Forgets the clip, for another file.
  void clear() {
    _rig = null;
    _clip = null;
    _before = null;
    _show = null;
    _ends = null;
    _stood = null;
    _left.clear();
  }
}
