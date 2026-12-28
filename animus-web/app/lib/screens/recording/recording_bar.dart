import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/recording/recording_facts.dart';
import '../../logic/recording/recording_model.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import 'recording_follow.dart';
import 'recording_work.dart';
import 'scrub_bar.dart';

const BoxStyle _bar = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(5)), minWidth: Length.zero, shrink: 0);
const BoxStyle _space = BoxStyle(grow: 1, basis: Length.zero);
const BoxStyle _figures = BoxStyle(tabularFigures: true, whiteSpace: WhiteSpace.nowrap);

/// Play, the time and how fast.
class PlayBar extends StatelessWidget {
  const PlayBar(this.work, {this.low = false, super.key});

  final RecordingWork work;

  /// The scrub gets a line of its own, over the buttons.
  final bool low;

  static const String playId = 'recording-play';
  static const List<double> _rates = <double>[.5, 1, 2];
  static const BoxStyle _whole = BoxStyle(display: BoxDisplay.flex, basis: Length.percent(100), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => RecordingFollow(work, builder: _build);

  Widget _build(BuildContext context) {
    final PageWindow window = PageWindow.of(context);
    final Recording recording = work.recording!;
    final int length = work.length;
    final bool still = length <= 0 || work.ticks.isEmpty;
    final String status = playbackStatus(work.tick, length);
    final List<String> moves = <String>[for (final String each in recordingFlagNames(recording.poseAt(work.tick).flags)) if (each != 'on ground') each];
    final Widget scrub = ScrubBar(
      id: 'recording-scrub',
      value: work.tick,
      max: length.toDouble(),
      from: work.from.toDouble(),
      to: work.to.toDouble(),
      says: <String>[status, ...moves].join(', '),
      onChanged: work.seek,
      onKey: (KeyPress press) => work.key(press, window),
    );
    return StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Playback'), styles: const <BoxStyle>[
      _bar
    ], children: <Widget>[
      if (low && !still) StyledBox(styles: const <BoxStyle>[_whole], children: <Widget>[scrub]),
      IconButton(
        id: playId,
        icon: work.playing ? ArcaneIcon.pause(size: IconSize.sm) : ArcaneIcon.play(size: IconSize.sm),
        tooltip: work.playing ? 'Pause' : 'Play',
        size: ButtonSize.iconSm,
        disabled: still,
        onPressed: () => work.toggle(window),
      ),
      if (!low && !still) scrub,
      StyledBox.text(status, styles: const <BoxStyle>[_figures]),
      if (low || still) const StyledBox(styles: <BoxStyle>[_space]),
      WorkChoice<double>(
        id: 'recording-rate',
        label: 'Preview speed',
        options: <WorkOption<double>>[for (final double rate in _rates) WorkOption<double>(rate, '${rate == rate.roundToDouble() ? rate.round() : rate}x')],
        value: work.rate,
        onChanged: work.setRate,
      ),
    ]);
  }
}

/// Which part stays, and the buttons that set it to where the playback stands.
class TrimBar extends StatelessWidget {
  const TrimBar(this.work, {super.key});

  final RecordingWork work;

  /// The next one of these takes the focus when a button rests after its press.
  static const String _start = 'recording-start', _end = 'recording-end', _trim = 'recording-trim';

  static Widget _button(BuildContext context, String id, String label, bool on, VoidCallback act, List<String> next) => Button.outline(
        id: id,
        label: label,
        size: ButtonSize.sm,
        disabled: !on,
        onPressed: () {
          act();
          EditorScope.of(context).moveOn(next);
        },
      );

  @override
  Widget build(BuildContext context) => RecordingFollow(
        work,
        read: () => (work.from, work.to, work.startsHere, work.endsHere),
        builder: (BuildContext context) {
          final String? refused = work.trimmed?.problem;
          return StyledBox(children: <Widget>[
            StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Trim'), styles: const <BoxStyle>[
              _bar
            ], children: <Widget>[
              StyledBox.text(
                'Keep ${clockText(work.from.toDouble())} to ${clockText(work.to.toDouble())}',
                id: 'recording-range',
                semantics: const BoxSemantics(live: BoxLive.polite),
                styles: <BoxStyle>[_figures, BoxStyle(color: work.cuts ? null : WorkColors.of(context).muted)],
              ),
              _button(context, _start, 'Set start', work.startsHere, work.setStart, const <String>[_start, _end, _trim, PlayBar.playId]),
              _button(context, _end, 'Set end', work.endsHere, work.setEnd, const <String>[_end, _trim, PlayBar.playId]),
              if (work.cuts) Button.ghost(
                  label: 'Reset',
                  size: ButtonSize.sm,
                  onPressed: () {
                    work.reset();
                    EditorScope.of(context).moveOn(const <String>[_start, _end, PlayBar.playId]);
                  },
                ),
              const StyledBox(styles: <BoxStyle>[_space]),
              _button(context, _trim, 'Trim', work.trimmed?.json != null, work.trim, const <String>[_trim, PlayBar.playId]),
            ]),
            if (refused != null) StyledBox(semantics: const BoxSemantics(role: BoxRole.alert), children: <Widget>[FaultLine(refused)]),
          ]);
        },
      );
}
