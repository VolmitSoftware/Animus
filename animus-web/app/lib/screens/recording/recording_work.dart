import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart' show BoxKey, KeyPress, PageWindow, VoidCallback;

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/recording/recording_edit.dart';
import '../../logic/recording/recording_facts.dart';
import '../../logic/recording/recording_model.dart';
import '../../parts/map/map_camera.dart';

/// What the map, the bar under it and the events of one recording share: where
/// the playback stands, and which part a trim keeps. It stays while the page
/// is open.
final class RecordingWork {
  RecordingWork._();

  static final Expando<RecordingWork> _kept = Expando<RecordingWork>();

  static RecordingWork of(FileContext file) => (_kept[file.state] ??= RecordingWork._()).._take(file);

  final MapCamera camera = MapCamera();

  bool _flat = false;

  /// Whether the map shows in place of the stage.
  bool get flat => _flat;
  set flat(bool value) {
    _flat = value;
    _changed();
  }

  Object? _json;
  late FileContext _file;
  Recording? _recording;
  List<int> _ticks = const <int>[];
  double _tick = 0, _speed = 1, _rate = 1;
  int? _from, _to;
  (int, int, RecordingTrim)? _trimmed;
  VoidCallback? _stop;

  /// Null for a file that is no object.
  Recording? get recording => _recording;

  /// The ticks that have a frame.
  List<int> get ticks => _ticks;
  int get length => _recording?.durationTicks ?? 0;
  int get _last => _ticks.isEmpty ? 0 : _ticks.last;

  double get tick => _tick;
  bool get playing => _stop != null;

  /// How fast the preview runs, against the speed of the recording.
  double get rate => _rate;

  int get from => _from ?? 0;
  int get to => _to ?? _last;

  /// Whether a trim would take something away.
  bool get cuts => from != 0 || to != _last;

  final List<void Function()> _followers = <void Function()>[];

  void follow(void Function() listener) => _followers.add(listener);
  void leave(void Function() listener) => _followers.remove(listener);

  void _changed() {
    for (final void Function() each in <void Function()>[..._followers]) {
      each();
    }
  }

  void _take(FileContext file) {
    _file = file;
    final Object? json = file.document.json;
    if (identical(json, _json)) return;
    _json = json;
    _recording = Recording.parse(json);
    _ticks = <int>[for (final RecordingFrame frame in _recording?.frames ?? const <RecordingFrame>[]) frame.tick];
    _speed = RecordingDetails.read(asMap(json)).speed;
    _tick = math.min(_tick, length.toDouble());
    if (_from case final int from when !_ticks.contains(from)) _from = null;
    if (_to case final int to when !_ticks.contains(to)) _to = null;
    _trimmed = null;
  }

  // Playback.

  void toggle(PageWindow window) => playing ? pause() : _play(window);

  void _play(PageWindow window) {
    if (length <= 0) return;
    if (_tick >= length) _tick = 0;
    Duration? last;
    _stop = window.everyFrame((Duration now) {
      final Duration? before = last;
      last = now;
      if (before == null) return;
      _tick = advanceRecordingTick(_tick, (now - before).inMicroseconds / 1000, _speed * _rate, length);
      if (_tick >= length) _halt();
      _changed();
    });
    _changed();
  }

  void _halt() {
    _stop?.call();
    _stop = null;
  }

  void pause() {
    if (!playing) return;
    _halt();
    _changed();
  }

  /// The page of the recording is gone.
  void close() => _halt();

  void setRate(double next) {
    _rate = next;
    _changed();
  }

  void seek(double tick) {
    _halt();
    _tick = tick.roundToDouble().clamp(0, length.toDouble());
    _changed();
  }

  /// Space plays; the arrows go by a tick, with Shift by a second.
  bool key(KeyPress press, PageWindow window) {
    if (press.control || press.meta || press.alt || _ticks.isEmpty) return false;
    if (press.key == BoxKey.space) {
      toggle(window);
      return true;
    }
    return walk(press);
  }

  bool walk(KeyPress press) {
    if (press.control || press.meta || press.alt || press.typing || _ticks.isEmpty) return false;
    final int step = press.shift ? recordingTicksPerSecond : 1;
    switch (press.key) {
      case BoxKey.arrowLeft:
        seek(_tick - step);
      case BoxKey.arrowRight:
        seek(_tick + step);
      case BoxKey.home:
        seek(0);
      case BoxKey.end:
        seek(length.toDouble());
      default:
        return false;
    }
    return true;
  }

  // The part that a trim keeps.

  /// The frame that the playback stands at.
  int get _here => snapRecordingTick(_ticks, _tick);

  bool get startsHere => _ticks.length > 1 && _here < to && _here != from;
  bool get endsHere => _ticks.length > 1 && _here > from && _here != to;

  void setStart() {
    _from = _here == 0 ? null : _here;
    _changed();
  }

  void setEnd() {
    _to = _here == _last ? null : _here;
    _changed();
  }

  void reset() {
    _from = null;
    _to = null;
    _changed();
  }

  /// The recording after the trim, or why it cannot be. Null while everything
  /// stays.
  RecordingTrim? get trimmed {
    if (!cuts) return null;
    final (int, int, RecordingTrim)? kept = _trimmed;
    if (kept != null && kept.$1 == from && kept.$2 == to) return kept.$3;
    final RecordingTrim next = trimRecording(asMap(_json), from, to);
    _trimmed = (from, to, next);
    return next;
  }

  void trim() {
    final JsonMap? next = trimmed?.json;
    if (next == null) return;
    final String length = lengthText(to - from);
    _halt();
    _tick = 0;
    _from = null;
    _to = null;
    _file.latest.edit(r'$', next, step: 'trim the recording');
    _file.editor.toasts.undoable('Trimmed to $length');
    _changed();
  }
}
