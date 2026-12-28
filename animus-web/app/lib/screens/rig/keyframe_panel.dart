import 'package:arcane_ui/arcane_ui.dart' hide Easing;
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart' show asMap, asString, childPath;
import '../../logic/inspect/inspect_schemas.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/rig_edit.dart';
import '../../logic/rig_sampler.dart';
import '../../logic/rig_view.dart' show blendLabels, easingLabels, secondsLabel, trackLabel, trimmedNumber;
import '../../logic/suggest/field_profiles.dart' show argumentProfile;
import '../../parts/form/choice_field.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import 'commit_text.dart';
import 'event_words.dart';
import 'number_list_row.dart';
import 'rig_edits.dart';
import 'rig_open.dart';
import 'rig_stage.dart' show AtPlayhead;
import 'rig_work.dart';
import 'timeline_scale.dart';

/// What is picked on the timeline: a keyframe with its track, a track alone,
/// or an event.
class KeyframePanel extends StatelessWidget {
  const KeyframePanel(this.open, this.picks, {super.key});

  final RigOpen open;
  final RigPicks picks;

  @override
  Widget build(BuildContext context) {
    final FileContext? file = open.animation;
    if (file == null) return const WorkEmpty(title: 'No animation is open', icon: ArcaneIcon.film);
    final RigEdits edits = RigEdits(open);
    final JsonMap json = open.animationJson!;
    final int? track = picks.track, event = picks.event;
    if (event != null && event < eventsOf(json).length) {
      return WorkScroll(id: 'rig-keyframe', key: ValueKey<String>('event $event'), child: _EventForm(edits, file, eventsOf(json)[event], event));
    }
    if (track == null || track >= tracksOf(json).length) {
      return const WorkEmpty(title: 'Nothing is picked', reason: 'Pick a keyframe, a track or an event on the timeline', icon: ArcaneIcon.diamond);
    }
    final int? key = picks.key?.$1 == track ? picks.key!.$2 : null;
    final JsonMap entry = tracksOf(json)[track];
    return WorkScroll(
      id: 'rig-keyframe',
      key: ValueKey<String>('track $track $key'),
      child: StyledBox(children: <Widget>[
        if (key != null && key < keyframesOf(entry).length) _KeyframeForm(edits, file, entry, track, key),
        _TrackForm(edits, file, entry, track),
      ]),
    );
  }
}

const BoxStyle _head = BoxStyle(padding: Insets.only(left: Length.px(4), right: Length.px(4), top: Length.px(WorkSize.gap)));

Widget _heading(String text, {List<Widget> actions = const <Widget>[]}) => StyledBox(styles: const <BoxStyle>[_head], children: <Widget>[WorkHeading(text, actions: actions)]);

/// One value at one tick.
class _KeyframeForm extends StatefulWidget {
  const _KeyframeForm(this.edits, this.file, this.track, this.at, this.keyAt);

  final RigEdits edits;
  final FileContext file;
  final JsonMap track;
  final int at, keyAt;

  @override
  State<_KeyframeForm> createState() => _KeyframeFormState();
}

class _KeyframeFormState extends State<_KeyframeForm> {
  String? _fault;

  /// What a curve starts as, that of the web's plain `ease`.
  static const String _curve = 'bezier(0.25,0.1,0.25,1)';

  void _easing(String next) => widget.edits.editAnimation('change easing', (JsonMap json) => setKeyframeEasing(json, widget.at, widget.keyAt, next));

  void _move(double? to) {
    if (to == null || to == tickOf(keyframesOf(widget.track)[widget.keyAt])) return;
    final bool moved = widget.edits.moveKey(widget.at, widget.keyAt, to) != null;
    if (mounted) setState(() => _fault = moved ? null : 'Tick ${trimmedNumber(to)} has a keyframe already');
  }

  @override
  Widget build(BuildContext context) {
    final RigEdits edits = widget.edits;
    final FileContext file = widget.file;
    final JsonMap entry = keyframesOf(widget.track)[widget.keyAt];
    final String base = '\$.tracks[${widget.at}].keyframes[${widget.keyAt}]';
    final double tick = tickOf(entry);
    final String easing = asString(entry['easing']) ?? 'linear';
    final bool curve = easing.startsWith('bezier');
    final double length = edits.work.length;
    final Object? value = entry['value'];
    return StyledBox(id: fieldId(base), semantics: const BoxSemantics(role: BoxRole.group, label: 'Keyframe'), children: <Widget>[
      _heading('Keyframe at tick ${trimmedNumber(tick)}'),
      WorkProperties(children: <Widget>[
        SettingRow(
          file,
          '$base.tick',
          fault: _fault,
          note: secondsLabel(tick),
          control: (String id) => NumberField(
            id: id,
            value: tick,
            min: 0,
            max: length,
            required: true,
            live: false,
            onChanged: _move,
          ),
        ),
        if (value is bool)
          SettingRow(
            file,
            '$base.value',
            label: 'Bone',
            control: (String id) => WorkChoice<bool>(
              id: id,
              label: 'Bone',
              value: value,
              options: const <WorkOption<bool>>[WorkOption<bool>(true, 'Shown'), WorkOption<bool>(false, 'Hidden')],
              onChanged: (bool next) => file.edit('$base.value', next, step: 'change keyframe'),
            ),
          )
        else
          NumberListRow(file, '$base.value', step: _step),
        SettingRow(
          file,
          '$base.easing',
          control: (String id) => ChoiceField<String>(
            id: id,
            label: 'Easing',
            value: curve ? 'bezier' : easing,
            options: <Pick<String>>[for (final MapEntry<String, String> each in easingLabels.entries) Pick<String>(each.key, each.value)],
            onChanged: (String next) => _easing(next == 'bezier' ? _curve : next),
          ),
        ),
        if (curve)
          WorkProperty(
            label: 'Curve',
            control: CommitText(
              id: 'rig-curve',
              value: easing,
              label: 'Curve',
              code: true,
              onCommit: (String text) {
                final String next = text.replaceAll(' ', '');
                try {
                  Easing.parse(next);
                } on FormatException catch (refused) {
                  return refused.message;
                }
                _easing(next);
                return null;
              },
            ),
          ),
      ]),
      GroupActs(<Widget>[
        AtPlayhead<double>(
          edits.work,
          read: () => (edits.work.time * 1000).roundToDouble() / 1000,
          builder: (BuildContext context, double now) => Button.outline(
            label: 'Copy to tick ${trimmedNumber(edits.work.player.playing ? now.floorToDouble() : now)}',
            icon: ArcaneIcon.copy(size: IconSize.sm),
            size: ButtonSize.sm,
            disabled: edits.work.player.playing || now == tick || now > length,
            onPressed: () => edits.copyKey(widget.at, widget.keyAt, now),
          ),
        ),
        Button.ghost(label: 'Delete keyframe', icon: ArcaneIcon.trash2(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => edits.removeKey(widget.at, widget.keyAt)),
      ]),
    ]);
  }

  double get _step => switch (widget.track['target']) { 'rotation' => 5, 'scale' => 0.05, _ => 1 / 16 };
}

/// What the keyframes of a track do with those of the tracks over it.
class _TrackForm extends StatelessWidget {
  const _TrackForm(this.edits, this.file, this.track, this.at);

  final RigEdits edits;
  final FileContext file;
  final JsonMap track;
  final int at;

  @override
  Widget build(BuildContext context) {
    final int count = tracksOf(edits.animation ?? const <String, Object?>{}).length;
    final bool visible = track['target'] == 'visible';
    final String path = '\$.tracks[$at].blend';
    return StyledBox(id: fieldId('\$.tracks[$at]'), semantics: const BoxSemantics(role: BoxRole.group, label: 'Track'), children: <Widget>[
      _heading('Track ${at + 1} of $count, ${trackLabel(track)}', actions: <Widget>[
        IconButton(icon: ArcaneIcon.arrowUp(size: IconSize.sm), tooltip: 'Move track up', size: ButtonSize.iconSm, disabled: at == 0, onPressed: () => edits.turnTrack(at, at - 1)),
        IconButton(icon: ArcaneIcon.arrowDown(size: IconSize.sm), tooltip: 'Move track down', size: ButtonSize.iconSm, disabled: at + 1 >= count, onPressed: () => edits.turnTrack(at, at + 1)),
      ]),
      WorkProperties(children: <Widget>[
        ChoiceRow<String>(
          file,
          path,
          tip: visible ? 'Visible only replaces.' : 'Replace covers the tracks above. Add and Multiply build on them.',
          standard: 'replace',
          disabled: visible,
          options: <Pick<String>>[for (final MapEntry<String, String> each in blendLabels.entries) Pick<String>(each.key, each.value)],
          onChanged: (String next) => edits.editAnimation('change blend', (JsonMap json) => setTrackBlend(json, at, Blend.values.byName(next))),
        ),
      ]),
      GroupActs(<Widget>[Button.ghost(label: 'Delete track', icon: ArcaneIcon.trash2(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => edits.removeWholeTrack(at))]),
    ]);
  }
}

/// A sound or particles at one tick.
class _EventForm extends StatelessWidget {
  const _EventForm(this.edits, this.file, this.event, this.at);

  final RigEdits edits;
  final FileContext file;
  final JsonMap event;
  final int at;

  @override
  Widget build(BuildContext context) {
    final String capability = '${event['capability']}', base = '\$.events[$at]';
    final double tick = tickOf(event);
    final JsonMap set = asMap(event['arguments']);
    final List<FieldSpec> fields = <FieldSpec>[
      for (final FieldSpec each in InspectSchemas.embedded.catalog.capability(capability)?.arguments ?? const <FieldSpec>[])
        if (!playerArguments.contains(each.key) || set.containsKey(each.key)) each,
    ];
    return StyledBox(id: fieldId(base), semantics: const BoxSemantics(role: BoxRole.group, label: 'Event'), children: <Widget>[
      _heading('Event at tick ${tick.round()}'),
      WorkProperties(children: <Widget>[
        SettingRow(
          file,
          '$base.tick',
          note: secondsLabel(tick),
          control: (String id) => NumberField(
            id: id,
            value: tick,
            min: 0,
            max: edits.work.length,
            whole: true,
            required: true,
            live: false,
            onChanged: (double? next) {
              if (next != null && next != tick) edits.changeEvent(at, tick: next.round(), step: 'move event');
            },
          ),
        ),
        ChoiceRow<String>(
          file,
          '$base.capability',
          beside: true,
          options: <Pick<String>>[for (final String each in eventCapabilities) Pick<String>(each, capabilityLabel(each))],
          onChanged: (String next) {
            if (next != capability) edits.changeEvent(at, capability: next, arguments: starterArguments(next));
          },
        ),
        for (final FieldSpec field in fields) _argument(file, childPath('$base.arguments', field.key), field, capability),
      ]),
      GroupActs(<Widget>[Button.ghost(label: 'Delete event', icon: ArcaneIcon.trash2(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => edits.removeEventAt(at))]),
    ]);
  }

  static Widget _argument(FileContext file, String path, FieldSpec field, String capability) => SettingRow(
        file,
        path,
        key: ValueKey<String>('$capability ${field.key}'),
        label: fieldLabel(field),
        tip: fieldTip(field, advanced: file.advanced),
        control: (String id) => SchemaControl(file, path, id: id, field: field, view: file.schema, label: fieldLabel(field), profileOf: (String _, FieldSpec each) => argumentProfile(capability, each.key)),
      );
}
