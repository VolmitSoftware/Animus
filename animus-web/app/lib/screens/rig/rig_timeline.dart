import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../frame/toasts.dart' show timelineId;
import '../../logic/diagnostic_text.dart' show rowSentence;
import '../../logic/gui/gui_json.dart' show asDouble;
import '../../logic/rig_edit.dart';
import '../../logic/rig_sampler.dart';
import '../../logic/rig_view.dart' show channelLabels, trimmedNumber;
import '../../parts/form/json_field.dart' show FaultLine;
import '../../model/animus_document.dart';
import '../../parts/form/number_field.dart';
import 'rig_edits.dart';
import 'rig_open.dart';
import 'rig_stage.dart';
import 'rig_work.dart';
import 'timeline_lanes.dart';
import 'timeline_scale.dart';

/// The open animation over time: how it plays, the keyframes of every bone,
/// and what happens on the way.
class RigTimeline extends StatelessWidget {
  const RigTimeline(this.open, this.picks, {super.key});

  final RigOpen open;
  final RigPicks picks;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) {
    final RigEdits edits = RigEdits(open);
    return StyledBox(
      id: timelineId,
      semantics: const BoxSemantics(role: BoxRole.region, label: 'Timeline'),
      styles: <BoxStyle>[_fill, BoxStyle(background: WorkColors.of(context).editor)],
      children: <Widget>[
        _Playback(edits, open.animation!, picks),
        _Keys(edits, open.animation!, picks),
        TimelineLanes(edits, open.animationJson!, picks, phone: open.file.phone),
      ],
    );
  }
}

const BoxStyle _figures = BoxStyle(tabularFigures: true, whiteSpace: WhiteSpace.nowrap, padding: Insets.symmetric(horizontal: Length.px(6)));
const BoxStyle _name = BoxStyle(fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap);
const BoxStyle _inLine = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), minWidth: Length.zero);

/// Play, its speed, what comes after the end, and the length.
class _Playback extends StatefulWidget {
  const _Playback(this.edits, this.file, this.picks);

  final RigEdits edits;
  final FileContext file;
  final RigPicks picks;

  @override
  State<_Playback> createState() => _PlaybackState();
}

class _PlaybackState extends State<_Playback> with HearsFields<_Playback> {
  static const List<String> _paths = <String>[r'$.durationTicks', r'$.loop'];

  @override
  Widget build(BuildContext context) {
    final RigEdits edits = widget.edits;
    final RigWork work = edits.work;
    final FileContext file = widget.file;
    final bool phone = file.phone, playing = widget.picks.playing;
    final WorkColors c = WorkColors.of(context);
    final double? length = asDouble(file.at(r'$.durationTicks'));
    final Object? loop = file.at(r'$.loop');
    final LoopMode mode = LoopMode.values.where((LoopMode each) => each.name == loop).firstOrNull ?? LoopMode.once;
    final String speed = '${trimmedNumber(widget.picks.speed)}x';
    final List<Diagnostic> problems = <Diagnostic>[for (final String path in _paths) ...file.problemsAt(path)];
    final bool plays = work.clip != null;
    final ArcaneGlyph icon = playing ? ArcaneIcon.pause(size: IconSize.sm) : ArcaneIcon.play(size: IconSize.sm);
    return StyledBox(children: <Widget>[
      WorkBar(
        label: 'Playback',
        start: <Widget>[
          phone
              ? IconButton(icon: icon, tooltip: playing ? 'Pause' : 'Play', size: ButtonSize.iconSm, disabled: !plays, onPressed: work.toggle)
              : Button.ghost(label: playing ? 'Pause' : 'Play', icon: icon, size: ButtonSize.sm, disabled: !plays, onPressed: work.toggle),
          ArcaneDropdownMenu(
            menuLabel: 'Speed',
            trigger: Button.ghost(label: speed, semanticLabel: 'Speed, $speed', icon: ArcaneIcon.chevronDown(size: IconSize.sm), iconPosition: ButtonIconPosition.trailing, size: ButtonSize.sm),
            items: <ArcaneMenuItem>[
              for (final double each in playbackSpeeds)
                MenuItemRadio(label: '${trimmedNumber(each)}x', group: 'speed', value: '$each', selected: each == widget.picks.speed, onChanged: (String next) => work.setSpeed(double.parse(next))),
            ],
          ),
          AtPlayhead<String>(
            work,
            read: () => trimmedNumber(work.player.playing ? work.time.floorToDouble() : work.time),
            builder: (BuildContext context, String now) => StyledBox.text('$now / ${trimmedNumber(length ?? 0)}${phone ? '' : ' ticks'}', styles: const <BoxStyle>[_figures]),
          ),
        ],
        end: <Widget>[
          StyledBox(id: fieldId(r'$.loop'), children: <Widget>[
            ArcaneDropdownMenu(
              menuLabel: 'Loop',
              alignment: DropdownAlignment.right,
              trigger: Button.ghost(label: loopNames[mode]!, semanticLabel: 'After the end, ${loopNames[mode]}', icon: ArcaneIcon.chevronDown(size: IconSize.sm), iconPosition: ButtonIconPosition.trailing, size: ButtonSize.sm),
              items: <ArcaneMenuItem>[
                for (final LoopMode each in LoopMode.values)
                  MenuItemRadio(label: loopNames[each]!, group: 'loop', value: each.name, selected: each == mode, onChanged: (String next) => edits.setLoop(LoopMode.values.byName(next))),
              ],
            ),
          ]),
          StyledBox(id: fieldId(r'$.durationTicks'), styles: const <BoxStyle>[
            _inLine
          ], children: <Widget>[
            if (!phone) StyledBox.text('Length', semantics: BoxSemantics.decoration, styles: <BoxStyle>[_name, BoxStyle(color: c.muted)]),
            hearing(NumberField(
              id: '${fieldId(r'$.durationTicks')}-field',
              label: 'Length in ticks',
              value: length,
              min: 1,
              max: maximumDurationTicks.toDouble(),
              whole: true,
              required: true,
              live: false,
              unit: phone ? null : 'ticks',
              width: phone ? 64 : 108,
              onChanged: (double? next) {
                if (next != null) edits.setLength(next.round());
              },
            )),
          ]),
        ],
      ),
      if (fieldFault ?? fieldLeft ?? problems.map((Diagnostic each) => rowSentence(each, advanced: true)).firstOrNull case final String words) StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[FaultLine('Length: $words')]),
    ]);
  }

  static const BoxStyle _under = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)));
}

/// What a new keyframe of the picked bone holds, and more to add at the
/// playhead.
class _Keys extends StatelessWidget {
  const _Keys(this.edits, this.file, this.picks);

  final RigEdits edits;
  final FileContext file;
  final RigPicks picks;

  static const BoxStyle _select = BoxStyle(width: Length.px(116));

  @override
  Widget build(BuildContext context) {
    final String? noBone = picks.bone == null ? 'Pick a bone' : null;
    final bool visible = picks.channel == TrackTarget.visible;
    final bool full = eventsOf(edits.animation ?? const <String, Object?>{}).length >= maximumEvents;
    WorkTool track(String label, Blend blend, {String? because}) => WorkTool(label, priority: -1, disabledBecause: noBone ?? because, onPressed: () => edits.addKey(track: blend));
    return WorkBar(
      label: 'Keyframes',
      start: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _select
        ], children: <Widget>[
          ArcaneSelect(
            id: 'rig-channel',
            ariaLabel: 'Channel',
            fullWidth: true,
            value: picks.channel.name,
            options: <ArcaneSelectOption>[for (final TrackTarget each in TrackTarget.values) ArcaneSelectOption(label: channelLabels[each]!, value: each.name)],
            onChanged: (String next) => edits.work.setChannel(TrackTarget.values.byName(next)),
          ),
        ]),
        Button.outline(
          label: 'Keyframe',
          semanticLabel: noBone == null ? 'Add keyframe to ${picks.bone}' : 'Add keyframe',
          tooltip: noBone,
          icon: ArcaneIcon.plus(size: IconSize.sm),
          size: ButtonSize.sm,
          disabled: noBone != null,
          onPressed: edits.addKey,
        ),
      ],
      tools: WorkTools(<WorkTool>[
        WorkTool('Event here', icon: ArcaneIcon.plus, words: !file.phone, priority: file.phone ? -1 : 2, disabledBecause: full ? 'At most $maximumEvents events' : null, onPressed: edits.addEventHere),
        track('New track that replaces', Blend.replace),
        track('New track that adds', Blend.add, because: visible ? 'Visible only replaces' : null),
        track('New track that multiplies', Blend.multiply, because: visible ? 'Visible only replaces' : null),
      ]),
    );
  }
}
