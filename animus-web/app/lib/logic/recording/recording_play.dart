import 'dart:math' as math;

import '../../mc/npc/npc_look.dart' show NpcPose;
import '../gui/gui_json.dart';
import '../motion/body_motion.dart';
import 'recording_model.dart';

/// How a recording repeats: `once` stops on the last frame, `pingpong` plays
/// it forth and back.
enum RecordingMode {
  once,
  loop,
  pingpong;

  /// The mode [asked] for by an NPC or an action, else the recording's [own].
  static RecordingMode of(Object? asked, [Object? own]) =>
      values.where((RecordingMode mode) => mode.name == asked).firstOrNull ?? values.where((RecordingMode mode) => mode.name == own).firstOrNull ?? loop;
}

/// The walk to the first frame, in blocks a second, and how near counts as
/// being there.
const double recordingWalkSpeed = 4, recordingArrived = .25;

/// A longer step in one tick is refused; the NPC then walks to the pose
/// [recordingCatchUpTicks] ahead.
const double recordingLongestStep = 8;
const int recordingCatchUpTicks = 40;

const int recordingEventsPerTick = 8;

/// A recording played tick by tick, as `RecordingPlayback`.
final class RecordingPlayback {
  /// From [start] on; with [end] only that part, once.
  RecordingPlayback(this.recording, {required this.mode, int start = 0, int? end})
    : end = end ?? recording.durationTicks,
      _hundredths = (recording.speed * 100).round(),
      _cursor = start,
      _placesAt = <int, List<int>>{} {
    for (int at = 0; at < recording.events.length; at++) {
      (_placesAt[recording.events[at].tick] ??= <int>[]).add(at);
    }
    if (start < 0 || start > this.end || this.end > recording.durationTicks) {
      throw RangeError('$start to ${this.end} is not within 0 to ${recording.durationTicks}');
    }
    if (end != null && (mode != RecordingMode.once || start == end)) throw ArgumentError('A part is played once and has a length');
    _queue(_cursor, _pending);
  }

  RecordingPlayback._of(RecordingPlayback other)
    : recording = other.recording,
      mode = other.mode,
      end = other.end,
      _hundredths = other._hundredths,
      _placesAt = other._placesAt,
      _cursor = other._cursor,
      _backward = other._backward;

  final Recording recording;
  final RecordingMode mode;

  /// The tick a [RecordingMode.once] stops at.
  final int end;
  final int _hundredths;

  /// The places of the events of each tick.
  final Map<int, List<int>> _placesAt;

  int _cursor;
  bool _backward = false;

  /// Hundredths of a recorded tick past the cursor.
  int _carry = 0;
  final List<RecordingEvent> _pending = <RecordingEvent>[];

  /// The recorded tick it stands at.
  int get cursor => _cursor;
  bool get backward => _backward;

  /// It stands at its end and has told all events. Only once does.
  bool get finished => mode == RecordingMode.once && _cursor == end && _pending.isEmpty;

  RecordingPose get pose => recording.poseAt(_cursor);

  /// The same playback on another thread of the server: what is due and a
  /// begun tick are left behind.
  RecordingPlayback resumed() => RecordingPlayback._of(this);

  RecordingPlayback copy() => RecordingPlayback._of(this)
    .._carry = _carry
    .._pending.addAll(_pending);

  /// One tick of the game.
  void advance() {
    _carry += _hundredths;
    while (_carry >= 100) {
      _carry -= 100;
      if (!_step()) {
        _carry = 0;
        return;
      }
      _queue(_cursor, _pending);
    }
  }

  /// Leaves out [ticks] recorded ticks. Of their events only the last item of
  /// each slot is kept.
  void skip(int ticks) {
    RangeError.checkNotNegative(ticks, 'ticks');
    final int duration = recording.durationTicks;
    final int left = switch (mode) {
      RecordingMode.once => math.min(ticks, end - _cursor),
      RecordingMode.loop => ticks % (duration + 1),
      RecordingMode.pingpong => ticks % (2 * duration),
    };
    final Map<String?, RecordingEvent> dressed = <String?, RecordingEvent>{};
    for (int step = 0; step < left && _step(); step++) {
      final List<RecordingEvent> crossed = <RecordingEvent>[];
      _queue(_cursor, crossed);
      for (final RecordingEvent event in crossed) {
        if (event.type != 'equipment') continue;
        dressed.remove(event.slot);
        dressed[event.slot] = event;
      }
    }
    _pending.addAll(dressed.values);
  }

  /// The events since the last call, [recordingEventsPerTick] at most. The
  /// rest come with the next.
  List<RecordingEvent> due() {
    final int count = math.min(recordingEventsPerTick, _pending.length);
    final List<RecordingEvent> result = _pending.sublist(0, count);
    _pending.removeRange(0, count);
    return result;
  }

  bool _step() {
    final int duration = recording.durationTicks;
    switch (mode) {
      case RecordingMode.once:
        if (_cursor == end) return false;
        _cursor++;
      case RecordingMode.loop:
        _cursor = _cursor == duration ? 0 : _cursor + 1;
      case RecordingMode.pingpong:
        if (_cursor == (_backward ? 0 : duration)) _backward = !_backward;
        _cursor += _backward ? -1 : 1;
    }
    return true;
  }

  /// Backwards an item change gives back what the slot held before it, and
  /// nothing when that is not recorded.
  void _queue(int tick, List<RecordingEvent> into) {
    final List<RecordingEvent> events = recording.events;
    final List<int> places = _placesAt[tick] ?? const <int>[];
    if (!_backward) {
      into.addAll(<RecordingEvent>[for (final int at in places) events[at]]);
      return;
    }
    for (final int at in places.reversed) {
      final RecordingEvent event = events[at];
      if (event.type != 'equipment') {
        into.add(event);
        continue;
      }
      final RecordingEvent? before = events.take(at).where((RecordingEvent each) => each.type == 'equipment' && each.slot == event.slot).lastOrNull;
      if (before != null) into.add(RecordingEvent(tick, event.type, <String, Object?>{...event.json, 'item': before.json['item']}));
    }
  }
}

/// How a body shows the flags of a frame, as `RecordingSteps`: a player takes
/// a pose, any other body keeps [declared].
({NpcPose pose, bool sneaking, bool sprinting, bool gliding}) recordingLook(int flags, NpcPose declared, {required bool player}) {
  bool has(String name) => recordingFlags.any(((int, String) flag) => flag.$2 == name && flags & flag.$1 != 0);
  if (!player) return (pose: declared, sneaking: has('sneaking'), sprinting: has('sprinting'), gliding: false);
  return (
    pose: has('swimming')
        ? NpcPose.swimming
        : has('sneaking')
        ? NpcPose.sneaking
        : declared == NpcPose.sneaking || declared == NpcPose.swimming
        ? NpcPose.standing
        : declared,
    sneaking: false,
    sprinting: has('sprinting'),
    gliding: has('gliding'),
  );
}

/// The gait of [recordingLook].
Gait recordingGait(({NpcPose pose, bool sneaking, bool sprinting, bool gliding}) look) => look.gliding
    ? Gait.gliding
    : look.sprinting
    ? Gait.sprinting
    : look.sneaking
    ? Gait.sneaking
    : Gait.plain;

/// The items that a recording puts on an NPC, over those of its file.
final class RecordedItems {
  (JsonMap, Map<String, JsonMap?>, JsonMap)? _last;

  /// [file] with [items] on; the same object for as long as both stay.
  JsonMap on(JsonMap file, Map<String, JsonMap?> items) {
    if (items.isEmpty) return file;
    if (_last case (final JsonMap of, final Map<String, JsonMap?> those, final JsonMap made) when identical(of, file) && identical(those, items)) return made;
    final JsonMap worn = <String, Object?>{...asMap(file['equipment']), ...items}..removeWhere((String _, Object? item) => item == null);
    final JsonMap made = <String, Object?>{...file, 'equipment': worn};
    _last = (file, items, made);
    return made;
  }
}

/// One tick of a played recording.
final class RecordingMoment {
  const RecordingMoment(
    this.recording, {
    required this.cursor,
    this.backward = false,
    this.finished = false,
    this.due = const <RecordingEvent>[],
    this.equipment = const <String, JsonMap?>{},
    this.swungAt,
  });

  final Recording recording;

  RecordingPose get pose => recording.poseAt(cursor);

  /// The recorded tick, and whether it plays backwards.
  final int cursor;
  final bool backward, finished;
  final List<RecordingEvent> due;

  /// The slots the recording changed, with their item; null for an empty one.
  final Map<String, JsonMap?> equipment;

  /// The tick of the last arm swing.
  final int? swungAt;
}

/// A recording as it is seen from tick 0 on, with the NPC at its first frame.
/// Any tick can be asked in any order.
final class RecordingShow {
  /// From [start] on; with [end] only that part, once.
  RecordingShow(this.recording, {this.mode = RecordingMode.loop, this.start = 0, this.end});

  final Recording recording;
  final RecordingMode mode;
  final int start;
  final int? end;

  /// The ticks of the game that it takes from the start to the end.
  int get length => (((end ?? recording.durationTicks) - start) * 100 / (recording.speed * 100).round()).ceil();

  static const int _kept = 64;
  final List<_ShowState> _states = <_ShowState>[];
  _ShowState? _last;

  RecordingMoment at(int asked) => _at(asked).moment;

  /// The pose [tick] ticks in. The client glides from tick to tick, but not
  /// over the jump from the end to the start.
  RecordingPose poseAt(double tick) {
    final int whole = tick.floor();
    final RecordingMoment from = at(whole);
    if (tick <= whole) return from.pose;
    final RecordingMoment to = at(whole + 1);
    if (mode == RecordingMode.loop && to.cursor < from.cursor) return from.pose;
    return from.pose.toward(to.pose, tick - whole);
  }

  /// The arm swing at [tick], or null.
  ArmSwing? swingAt(double tick) {
    final int? swung = at(tick.floor()).swungAt;
    final double share = swung == null ? 1 : (tick - swung) / ArmSwing.ticks;
    return share < 1 ? ArmSwing(share) : null;
  }

  _ShowState _at(int asked) {
    final int tick = math.max(0, asked);
    if (_states.isEmpty) _states.add(_ShowState.first(this));
    final _ShowState kept = _states[math.min(tick ~/ _kept, _states.length - 1)];
    final _ShowState? last = _last;
    final _ShowState state = last != null && last.tick <= tick && last.tick > kept.tick ? last : kept.copy();
    while (state.tick < tick) {
      state.step();
      if (state.tick == _states.length * _kept) _states.add(state.copy());
    }
    return _last = state;
  }
}

final class _ShowState {
  _ShowState(this.playback, this.moment, this.tick);

  factory _ShowState.first(RecordingShow show) {
    final RecordingPlayback playback = RecordingPlayback(show.recording, mode: show.mode, start: show.start, end: show.end);
    return _ShowState(playback, RecordingMoment(show.recording, cursor: playback.cursor), 0);
  }

  final RecordingPlayback playback;
  RecordingMoment moment;
  int tick;

  _ShowState copy() => _ShowState(playback.copy(), moment, tick);

  void step() {
    tick++;
    playback.advance();
    final List<RecordingEvent> due = playback.due();
    moment = RecordingMoment(
      playback.recording,
      cursor: playback.cursor,
      backward: playback.backward,
      finished: playback.finished,
      due: due,
      equipment: due.every((RecordingEvent event) => event.type != 'equipment')
          ? moment.equipment
          : <String, JsonMap?>{
              ...moment.equipment,
              for (final RecordingEvent event in due)
                if (event.type == 'equipment' && event.slot != null) event.slot!: event.json['item'] is JsonMap ? asMap(event.json['item']) : null,
            },
      swungAt: due.any((RecordingEvent event) => event.type == 'swing') ? tick : moment.swungAt,
    );
  }
}
