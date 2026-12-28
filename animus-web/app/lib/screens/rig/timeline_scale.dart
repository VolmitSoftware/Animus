import '../../logic/rig_edit.dart';
import '../../logic/rig_sampler.dart' show LoopMode, TrackTarget;
import '../../logic/words.dart';

const List<double> playbackSpeeds = <double>[0.25, 0.5, 1, 2, 4];

final Map<LoopMode, String> loopNames = <LoopMode, String>{for (final LoopMode mode in LoopMode.values) mode: playbackWords[mode.name]!};

/// A channel beside the name of its bone where the room is short.
const Map<TrackTarget, String> shortChannels = <TrackTarget, String>{
  TrackTarget.rotation: 'Rot',
  TrackTarget.translation: 'Pos',
  TrackTarget.scale: 'Scale',
  TrackTarget.visible: 'Vis',
};

/// A mark moves by quarters of a tick with the pointer.
const double tickSnap = 0.25;

/// The ticks between two numbers of the ruler: the smallest step with at most
/// [most] steps in [span].
int rulerStep(double span, {int most = 10}) {
  for (final int step in const <int>[1, 2, 5, 10, 20, 50, 100, 200, 500]) {
    if (span / step <= most) return step;
  }
  return 500;
}

double tickOf(JsonMap entry) => switch (entry['tick']) { final num tick => tick.toDouble(), _ => 0 };

/// Where [tick] is on a line of [span] ticks, in percent.
double placeOf(double tick, double span) => (tick / span * 100).clamp(0, 100).toDouble();

/// The tick at [x] on a line that starts at [left] and is [width] wide.
double tickAt(double x, double left, double width, double span, {double snap = tickSnap}) {
  if (width <= 0) return 0;
  final double tick = (x - left) / width * span;
  return ((tick / snap).roundToDouble() * snap).clamp(0, span).toDouble();
}

/// The spans in which a track of the channel Visible hides its bone. The first
/// keyframe counts from the start.
List<(double, double)> hiddenSpans(List<JsonMap> keys, double span) => <(double, double)>[
      for (final (int at, JsonMap key) in keys.indexed)
        if (key['value'] == false) (at == 0 ? 0 : tickOf(key), at + 1 < keys.length ? tickOf(keys[at + 1]) : span),
    ];
