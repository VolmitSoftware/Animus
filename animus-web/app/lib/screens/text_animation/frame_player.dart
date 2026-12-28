import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/play/animation_round.dart';
import '../../logic/gui/text_animation.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/game_colors.dart';
import '../../parts/game_text.dart';
import '../../parts/mono.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage.dart' show restsMotion;

/// The running animation, large, with the time line of one round of it.
class FramePlayer extends StatefulWidget {
  const FramePlayer(this.file, {super.key});

  final FileContext file;

  @override
  State<FramePlayer> createState() => _FramePlayerState();
}

class _FramePlayerState extends State<FramePlayer> {
  Playback? _clock;
  Object? _shown;

  /// More marks than this would only be a bar.
  static const int _mostMarks = 40;

  JsonMap get _json => asMap(widget.file.document.json);
  AnimationRound _round(int seed) => AnimationRound(widget.file.id, _json, seed: seed);

  @override
  void didChangeDependencies() => _fit();

  @override
  void didUpdateWidget(FramePlayer oldWidget) => _fit();

  @override
  void dispose() => _clock?.dispose();

  void _fit() {
    final Object shown = (widget.file.key, widget.file.document.json);
    if (shown == _shown) return;
    _shown = shown;
    final AnimationRound round = _round(_clock?.seed ?? 1);
    final bool plays = _clock?.playing ?? !restsMotion(context);
    if (_clock?.rolls != round.rolls) {
      _clock?.dispose();
      _clock = Playback(rolls: round.rolls);
    }
    final Playback clock = _clock!
      ..refit(
        length: round.length,
        loops: true,
        marks: <PlayMark>[
          if (round.frames > 1 && round.steps <= _mostMarks)
            for (int i = 0; i < round.steps; i++) PlayMark(round.startOf(i), _wordsOf(round.frameAt(round.startOf(i))), PlayTone.event),
        ],
      );
    if (!plays || round.length <= 0) return clock.pause();
    final PageWindow window = PageWindow.of(context);
    window.afterBuild(() {
      if (mounted && identical(clock, _clock)) clock.play(window);
    });
  }

  String _wordsOf(int frame) {
    final Object? text = asList(_json['frames'])[frame];
    final String words = text is String ? guiPlainText(text).trim() : '';
    return words.isEmpty ? 'Frame ${frame + 1}' : 'Frame ${frame + 1}: $words';
  }

  void _step(int by) {
    final Playback clock = _clock!;
    final AnimationRound round = _round(clock.seed);
    clock.seek(round.startOf((round.stepAt(clock.tick) + by) % round.steps));
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _picture = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    justify: BoxAlign.center,
    textAlign: TextAlign.center,
    grow: 1,
    minHeight: Length.px(120),
    minWidth: Length.zero,
    padding: Insets.all(Length.px(16)),
    overflowX: BoxOverflow.hidden,
    overflowY: BoxOverflow.auto,
    background: GameColors.backdrop,
  );
  static const BoxStyle _quiet = BoxStyle(color: GameColors.bright, fontSize: Length.px(13));
  static const BoxStyle _token = BoxStyle(minWidth: Length.zero, grow: 1, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, fontSize: Length.px(12));

  Widget _atFrame(Widget Function(int frame) builder) => AtTick<int>(
    _clock!,
    read: (Playback clock) => _round(clock.seed).frameAt(clock.tick),
    builder: (BuildContext context, int frame) => builder(frame),
  );

  @override
  Widget build(BuildContext context) {
    final List<Object?> frames = asList(_json['frames']);
    final bool hidden = _json.containsKey('show') && !sampleCondition(_json['show']), steps = frames.length > 1;
    final String token = '|animation.${widget.file.id}|';
    return StyledBox(
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        StyledBox(
          semantics: const BoxSemantics(role: BoxRole.group, label: 'Running text'),
          styles: const <BoxStyle>[_picture],
          children: <Widget>[
            if (frames.isEmpty)
              StyledBox.text('No frames yet', styles: const <BoxStyle>[_quiet])
            else if (hidden)
              StyledBox.text('Hidden for the sample viewer', styles: const <BoxStyle>[_quiet])
            else
              _atFrame((int at) => GameText(textAnimationPreviewText(frames.elementAtOrNull(at) is String ? frames[at]! as String : ''), size: 24, asInGame: true)),
          ],
        ),
        if (steps) PlayRow(_clock!, id: 'frames-clock'),
        if (steps)
          WorkBar.footer(
            label: 'Frame',
            start: <Widget>[
              IconButton(icon: ArcaneIcon.skipBack(size: IconSize.sm), tooltip: 'Previous frame', size: ButtonSize.iconSm, onPressed: () => _step(-1)),
              _atFrame((int at) => MutedLine('Frame ${at + 1} of ${frames.length}')),
              IconButton(icon: ArcaneIcon.skipForward(size: IconSize.sm), tooltip: 'Next frame', size: ButtonSize.iconSm, onPressed: () => _step(1)),
            ],
          ),
        WorkBar.footer(
          label: 'Token',
          middle: StyledBox.text(token, title: token, styles: <BoxStyle>[_token, monoOf(WorkColors.of(context))]),
          end: <Widget>[
            const WorkTip('Shows the animation where it stands in a text of a menu or a hologram. Chest GUIs do not run it.'),
            Button.ghost(
              label: 'Copy',
              semanticLabel: 'Copy the token',
              icon: ArcaneIcon.copy(size: IconSize.sm),
              size: ButtonSize.sm,
              onPressed: () => unawaited(widget.file.editor.actions.copyText(token, 'Copied $token')),
            ),
          ],
        ),
      ],
    );
  }
}
