import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/rig_view.dart' show trimmedNumber;

/// How long the server takes for one tick, in milliseconds.
const double millisecondsPerTick = 50;

const List<double> playSpeeds = <double>[.25, .5, 1, 2];

/// What a mark on the time line stands for.
enum PlayTone { event, wait, speech }

final class PlayMark {
  const PlayMark(this.tick, this.words, this.tone, {this.until});

  final double tick;

  /// The end of what takes a while; it is drawn as a stretch of the line.
  final double? until;
  final String words;
  final PlayTone tone;
}

/// The clock of one stage, in ticks. What is drawn follows from [tick] and
/// [seed] alone, so any moment can be shown again.
final class Playback {
  Playback({
    double? length,
    bool loops = false,
    double back = 0,
    bool turns = false,
    List<PlayMark> marks = const <PlayMark>[],
    this.rolls = false,
    this._seed = 1,
  }) {
    refit(length: length, loops: loops, back: back, turns: turns, marks: marks);
  }

  /// A longer pause between two frames means that the page was out of sight.
  static const int _awayMilliseconds = 1000;

  /// Whether something in it is random, so that another seed shows another run.
  bool rolls;

  double? _length;
  bool _loops = false, _turns = false, _backwards = false, _playing = false, _seen = true;
  List<PlayMark> _marks = const <PlayMark>[];
  double _tick = 0, _speed = 1, _back = 0, _past = 0, _stall = 0;
  int _seed, _jumps = 0;
  PageWindow? _window;
  VoidCallback? _stop;
  final List<VoidCallback> _listeners = <VoidCallback>[];

  /// In ticks; null for what has no end, such as standing around.
  double? get length => _length;

  /// Begins again after the end.
  bool get loops => _loops;

  /// Runs back from the end to the start, and so on.
  bool get turns => _turns;
  List<PlayMark> get marks => _marks;

  double get tick => _tick;

  /// The ticks played since the last jump, on past the end of a loop, and
  /// where that began.
  double get run => _past + _tick;

  /// How often somebody jumped to a tick.
  int get jumps => _jumps;

  /// Holds the playhead for [ticks] while the time goes on.
  void stall(double ticks) => _stall = math.max(_stall, ticks);

  void _jump(double tick) {
    _tick = tick;
    _past = _stall = 0;
    _jumps++;
  }

  /// What is drawn from it has changed, though the time has not.
  void touch() => _changed();

  bool get backwards => _backwards;
  bool get playing => _playing;
  int get seed => _seed;

  double get speed => _speed;
  set speed(double next) {
    if (next == _speed) return;
    _speed = next;
    _changed();
  }

  /// Takes what plays after an edit; the playhead stays where it is. A loop
  /// begins again at [back].
  void refit({double? length, bool loops = false, double back = 0, bool turns = false, List<PlayMark> marks = const <PlayMark>[]}) {
    _length = length;
    _loops = loops;
    _back = back;
    _turns = turns;
    _marks = marks;
    if (!turns) _backwards = false;
    if (length != null && _tick > length) _tick = length;
    _changed();
  }

  /// Plays, unless the person asked for less motion.
  void open(PageWindow window, {required bool still}) {
    if (!still) play(window);
  }

  void toggle(PageWindow window) => _playing ? pause() : play(window);

  void play(PageWindow window) {
    _window = window;
    if (_playing) return;
    if (_length case final double length when !_loops && !_turns && _tick >= length) _jump(0);
    _playing = true;
    _follow();
    _changed();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    _follow();
    _changed();
  }

  /// Holds at [tick].
  void seek(double tick) {
    _playing = false;
    _follow();
    _jump(math.max(0, math.min(tick, _length ?? double.infinity)));
    _changed();
  }

  /// Plays from the start with the same seed.
  void again(PageWindow window) {
    _jump(0);
    _backwards = false;
    _playing = false;
    play(window);
  }

  /// Plays from the start with another seed.
  void roll(PageWindow window) {
    _seed++;
    again(window);
  }

  /// False while nobody sees what plays: it holds, and asks for no frames.
  set seen(bool next) {
    if (next == _seen) return;
    _seen = next;
    _follow();
  }

  void _follow() {
    if (_playing && _seen) {
      Duration? last;
      _stop ??= _window!.everyFrame((Duration now) {
        final int passed = last == null ? 0 : (now - last!).inMicroseconds;
        last = now;
        if (passed <= 0 || passed > _awayMilliseconds * 1000) return;
        _advance(passed / 1000 / millisecondsPerTick * _speed);
      });
    } else {
      _stop?.call();
      _stop = null;
    }
  }

  void _advance(double passed) {
    final double held = math.min(passed, _stall), ticks = passed - held;
    _stall -= held;
    _past += held;
    final double? length = _length;
    if (length == null) {
      _tick += ticks;
    } else if (length <= 0) {
      return pause();
    } else if (_turns) {
      // Unrolled, the way there and the way back are one loop.
      final double round = ((_backwards ? 2 * length - _tick : _tick) + ticks) % (2 * length);
      _backwards = round > length;
      _tick = _backwards ? 2 * length - round : round;
    } else if (_loops) {
      final double round = length - _back, over = _tick + ticks - length;
      final double laps = over < 0 || round <= 0 ? 0 : (over / round).floorToDouble() + 1;
      _past += laps * round;
      _tick += ticks - laps * round;
    } else {
      _tick = math.min(_tick + ticks, length);
      if (_tick >= length) return pause();
    }
    _changed();
  }

  /// Space plays. The arrows go by a tick, with Shift by a second, Home and
  /// End to the ends. True when it used the key.
  bool key(KeyPress press, PageWindow window) {
    if (press.control || press.meta || press.alt || press.typing) return false;
    final double step = press.shift ? 1000 / millisecondsPerTick : 1;
    switch (press.key) {
      case BoxKey.space:
        toggle(window);
      case BoxKey.arrowLeft when _length != null:
        seek(_tick - step);
      case BoxKey.arrowRight when _length != null:
        seek(_tick + step);
      case BoxKey.home when _length != null:
        seek(0);
      case BoxKey.end when _length != null:
        seek(_length!);
      default:
        return false;
    }
    return true;
  }

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  void _changed() {
    for (final VoidCallback each in <VoidCallback>[..._listeners]) {
      each();
    }
  }

  void dispose() {
    _playing = false;
    _follow();
    _listeners.clear();
  }
}

/// Builds again when what [read] finds in the playback is new.
class AtTick<T extends Object> extends StatefulWidget {
  const AtTick(this.playback, {required this.read, required this.builder, super.key});

  final Playback playback;
  final T Function(Playback playback) read;
  final Widget Function(BuildContext context, T now) builder;

  @override
  State<AtTick<T>> createState() => _AtTickState<T>();
}

class _AtTickState<T extends Object> extends State<AtTick<T>> {
  late T _now = widget.read(widget.playback);

  @override
  void initState() => widget.playback.addListener(_look);

  @override
  void didUpdateWidget(AtTick<T> oldWidget) {
    if (!identical(oldWidget.playback, widget.playback)) {
      oldWidget.playback.removeListener(_look);
      widget.playback.addListener(_look);
    }
    _now = widget.read(widget.playback);
  }

  @override
  void dispose() => widget.playback.removeListener(_look);

  void _look() {
    final T now = widget.read(widget.playback);
    if (mounted && now != _now) setState(() => _now = now);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// The row under a stage: play, the time line with its marks, the time, the
/// speed, and once more from the start.
class PlayRow extends StatelessWidget {
  const PlayRow(this.playback, {required this.id, super.key});

  final Playback playback;
  final String id;

  static const BoxStyle _row = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(6),
    padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)),
    minWidth: Length.zero,
    shrink: 0,
  );
  static const BoxStyle _figures = BoxStyle(tabularFigures: true, whiteSpace: WhiteSpace.nowrap, shrink: 0);

  @override
  Widget build(BuildContext context) => AtTick<(bool, double, double?, bool)>(
    playback,
    read: (Playback playback) => (playback.playing, playback.speed, playback.length, playback.rolls),
    builder: _build,
  );

  Widget _build(BuildContext context, (bool, double, double?, bool) now) {
    final (bool playing, double speed, double? length, bool rolls) = now;
    final PageWindow window = PageWindow.of(context);
    final String rate = '${trimmedNumber(speed)}x', unit = window.width > WorkSize.narrow ? ' ticks' : '';
    return StyledBox(
      semantics: const BoxSemantics(role: BoxRole.group, label: 'Playback'),
      styles: const <BoxStyle>[_row],
      children: <Widget>[
        IconButton(
          id: '$id-play',
          icon: playing ? ArcaneIcon.pause(size: IconSize.sm) : ArcaneIcon.play(size: IconSize.sm),
          tooltip: playing ? 'Pause' : 'Play',
          size: ButtonSize.iconSm,
          disabled: length != null && length <= 0,
          onPressed: () => playback.toggle(window),
        ),
        if (length != null) ...<Widget>[
          _TimeLine(playback, id: '$id-time'),
          AtTick<int>(
            playback,
            read: (Playback playback) => playback.tick.floor(),
            builder: (BuildContext context, int tick) => StyledBox.text('$tick / ${trimmedNumber(length)}$unit', styles: const <BoxStyle>[_figures]),
          ),
        ],
        ArcaneDropdownMenu(
          menuLabel: 'Speed',
          alignment: DropdownAlignment.right,
          trigger: Button.ghost(
            label: rate,
            semanticLabel: 'Speed, $rate',
            icon: ArcaneIcon.chevronDown(size: IconSize.sm),
            iconPosition: ButtonIconPosition.trailing,
            size: ButtonSize.sm,
          ),
          items: <ArcaneMenuItem>[
            for (final double each in playSpeeds)
              MenuItemRadio(
                label: '${trimmedNumber(each)}x',
                group: 'speed',
                value: '$each',
                selected: each == speed,
                onChanged: (String next) => playback.speed = double.parse(next),
              ),
          ],
        ),
        IconButton(
          id: '$id-again',
          icon: ArcaneIcon.rotateCcw(size: IconSize.sm),
          tooltip: 'Again',
          size: ButtonSize.iconSm,
          onPressed: () => playback.again(window),
        ),
        if (rolls)
          IconButton(
            id: '$id-roll',
            icon: ArcaneIcon.dices(size: IconSize.sm),
            tooltip: 'New roll',
            size: ButtonSize.iconSm,
            onPressed: () => playback.roll(window),
          ),
      ],
    );
  }
}

/// The time line. A press jumps, a drag goes along whole ticks.
class _TimeLine extends StatefulWidget {
  const _TimeLine(this.playback, {required this.id});

  final Playback playback;
  final String id;

  @override
  State<_TimeLine> createState() => _TimeLineState();
}

class _TimeLineState extends State<_TimeLine> {
  /// Half of the grip, which stays inside of the line at both ends.
  static const double _half = 7;

  late final BoxDrag _drag = BoxDrag(slack: 0, along: Axis.horizontal, onPress: _to, onMove: _to);

  void _to(PointerSpot spot) {
    final BoxArea? box = PageWindow.of(context).areaOf(widget.id);
    final double? length = widget.playback.length;
    if (box == null || length == null || box.width <= _half * 2) return;
    widget.playback.seek((((spot.x - box.left - _half) / (box.width - _half * 2)).clamp(0, 1) * length).roundToDouble());
  }

  static const BoxStyle _bar = BoxStyle(
    position: BoxPosition.relative,
    height: Length.px(WorkSize.row),
    grow: 1,
    basis: Length.px(80),
    minWidth: Length.zero,
    cursor: BoxCursor.pointer,
    touchPanning: TouchPanning.vertical,
    corners: BoxCorners.all(Length.px(6)),
    textPicking: TextPicking.none,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(height: Length.px(44)))],
  );
  static const BoxStyle _inside = BoxStyle(
    position: BoxPosition.absolute,
    left: Length.px(_half),
    right: Length.px(_half),
    top: Length.zero,
    bottom: Length.zero,
  );
  static const BoxStyle _track = BoxStyle(
    position: BoxPosition.absolute,
    left: Length.zero,
    right: Length.zero,
    top: Length.percent(50),
    height: Length.px(4),
    margin: Insets.only(top: Length.px(-2)),
    corners: BoxCorners.all(Length.px(2)),
  );
  static const BoxStyle _mark = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.percent(50),
    width: Length.px(3),
    height: Length.px(14),
    margin: Insets.only(left: Length.px(-1.5), top: Length.px(-7)),
    corners: BoxCorners.all(Length.px(1.5)),
  );
  static const BoxStyle _grip = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.percent(50),
    width: Length.px(12),
    height: Length.px(12),
    margin: Insets.only(left: Length.px(-6), top: Length.px(-6)),
    corners: BoxCorners.all(Length.px(6)),
  );

  static const BoxStyle _stretch = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.percent(50),
    height: Length.px(4),
    margin: Insets.only(top: Length.px(-2)),
    corners: BoxCorners.all(Length.px(1)),
  );
  static const BoxStyle _all = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero);

  @override
  Widget build(BuildContext context) => AtTick<(double, double?, List<PlayMark>)>(
    widget.playback,
    read: (Playback playback) => (playback.tick, playback.length, playback.marks),
    builder: _build,
  );

  static double _percent(double tick, double length) => length <= 0 ? 0 : (tick / length * 100).clamp(0, 100);

  static bool _holds(PlayMark mark, int tick) => switch (mark.until) {
    null => mark.tick.floor() == tick,
    final double until => mark.tick <= tick && tick < until,
  };

  static Widget _marks(WorkColors c, List<PlayMark> marks, double length) => StyledBox(
    styles: const <BoxStyle>[_all],
    children: <Widget>[
      for (final PlayMark each in marks)
        StyledBox(
          title: each.words,
          styles: <BoxStyle>[
            each.until == null ? _mark : _stretch,
            BoxStyle(
              background: switch (each.tone) {
                PlayTone.event => c.link,
                PlayTone.wait => c.muted,
                PlayTone.speech => c.success,
              },
            ),
          ],
          moving: BoxStyle(
            left: Length.percent(_percent(each.tick, length)),
            right: each.until == null ? null : Length.percent(100 - _percent(each.until!, length)),
          ),
        ),
    ],
  );

  Widget _build(BuildContext context, (double, double?, List<PlayMark>) now) {
    final WorkColors c = WorkColors.of(context);
    final Playback playback = widget.playback;
    final (double tick, double? whole, List<PlayMark> marks) = now;
    final double length = whole ?? 0;
    final List<String> here = <String>[
      for (final PlayMark each in marks)
        if (_holds(each, tick.floor())) each.words,
    ];
    return StyledBox(
      id: widget.id,
      tabIndex: 0,
      semantics: BoxSemantics(
        role: BoxRole.slider,
        label: 'Time',
        axis: Axis.horizontal,
        range: BoxRange(
          tick.floorToDouble(),
          max: length <= 0 ? 1 : length,
          text: <String>['${tick.floor()} of ${trimmedNumber(length)} ticks', ...here].join(', '),
        ),
      ),
      drag: _drag,
      onKey: (KeyPress press) => playback.key(press, PageWindow.of(context)),
      styles: <BoxStyle>[
        _bar,
        BoxStyle(on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring)))]),
      ],
      children: <Widget>[
        StyledBox(
          styles: const <BoxStyle>[_inside],
          children: <Widget>[
            StyledBox(
              styles: <BoxStyle>[
                _track,
                BoxStyle(background: c.muted.withOpacity(.4)),
              ],
            ),
            WorkMemo(inputs: (marks, length, c), builder: () => _marks(c, marks, length)),
            StyledBox(
              styles: <BoxStyle>[
                _grip,
                BoxStyle(background: c.ink, border: BoxLines.all(BoxLine(2, c.panel)), catchesPointer: false),
              ],
              moving: BoxStyle(left: Length.percent(_percent(tick, length))),
            ),
          ],
        ),
      ],
    );
  }
}
