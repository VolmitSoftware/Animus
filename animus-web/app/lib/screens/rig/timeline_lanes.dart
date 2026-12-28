import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/reveal.dart' show fieldId;
import '../../logic/rig_edit.dart';
import '../../logic/rig_sampler.dart' show TrackTarget;
import '../../logic/rig_view.dart' show channelLabels, secondsLabel, trackLabel, trimmedNumber;
import 'event_words.dart';
import 'rig_edits.dart';
import 'rig_stage.dart';
import 'rig_work.dart';
import 'timeline_marks.dart';
import 'timeline_scale.dart';

/// The ruler, a lane for each track, and one for the events, with the
/// playhead over all of them.
class TimelineLanes extends StatelessWidget {
  const TimelineLanes(this.edits, this.animation, this.picks, {required this.phone, super.key});

  final RigEdits edits;
  final JsonMap animation;
  final RigPicks picks;
  final bool phone;

  static const BoxStyle _scroll = BoxStyle(grow: 1, basis: Length.zero, minHeight: Length.zero, overflowY: BoxOverflow.auto, overflowX: BoxOverflow.hidden);
  static const BoxStyle _sheet = BoxStyle(position: BoxPosition.relative, minHeight: Length.percent(100), textPicking: TextPicking.none);
  static const BoxStyle _over = BoxStyle(position: BoxPosition.absolute, top: Length.zero, bottom: Length.zero, right: Length.px(_edge), catchesPointer: false, layer: 2);
  static const BoxStyle _line = BoxStyle(position: BoxPosition.absolute, top: Length.zero, bottom: Length.zero, width: Length.px(2), margin: Insets.only(left: Length.px(-1)));
  static const BoxStyle _none = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));

  @override
  Widget build(BuildContext context) {
    final RigWork work = edits.work;
    final double span = math.max(1, switch (animation['durationTicks']) { final num ticks => ticks.toDouble(), _ => 1 });
    final List<JsonMap> tracks = tracksOf(animation);
    final _Room room = _Room(phone: phone);
    final WorkColors c = WorkColors.of(context);
    return StyledBox(id: 'rig-lanes', styles: const <BoxStyle>[
      _scroll
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _sheet
      ], children: <Widget>[
        _Ruler(work, span, room),
        for (final (int at, JsonMap track) in tracks.indexed)
          WorkMemo(
            key: ValueKey<int>(at),
            inputs: (identityHashCode(track), span, phone, c, picks.track == at, picks.key?.$1 == at ? picks.key!.$2 : null, track['bone'] == picks.bone, identityHashCode(work)),
            builder: () => _Lane(edits, track, at, span, room, picks),
          ),
        if (tracks.isEmpty) StyledBox.text('No tracks yet', styles: <BoxStyle>[_none, BoxStyle(color: c.muted)]),
        _Events(edits, eventsOf(animation), span, room, picks),
        StyledBox(
          semantics: BoxSemantics.decoration,
          styles: <BoxStyle>[_over, BoxStyle(left: Length.px(room.name + _edge))],
          children: <Widget>[
            AtPlayhead<double>(
              work,
              read: () => placeOf(work.time, span),
              builder: (BuildContext context, double place) => StyledBox(styles: <BoxStyle>[_line, BoxStyle(background: c.accent)], moving: BoxStyle(left: Length.percent(place))),
            ),
          ],
        ),
      ]),
    ]);
  }
}

/// Room at both ends of a line, so that a mark for a finger is whole there.
const double _edge = 16;

/// How large the parts of the lanes are.
class _Room {
  const _Room({required bool phone})
      : name = phone ? 116 : 188,
        lane = phone ? 44 : 28,
        ruler = phone ? 44 : 30,
        short = phone;

  final double name, lane, ruler;
  final bool short;
}

const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.stretch);
const BoxStyle _marks = BoxStyle(position: BoxPosition.relative, grow: 1, minWidth: Length.zero, margin: Insets.symmetric(horizontal: Length.px(_edge)));
const BoxStyle _named = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), shrink: 0, padding: Insets.only(left: Length.px(12), right: Length.px(8)), minWidth: Length.zero);
const BoxStyle _bone = BoxStyle(grow: 1, minWidth: Length.zero, ellipsis: true, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden);
const BoxStyle _what = BoxStyle(fontSize: Length.px(12), shrink: 0, whiteSpace: WhiteSpace.nowrap);

/// The numbers of the ticks. Its slider is the playhead.
class _Ruler extends StatelessWidget {
  const _Ruler(this.work, this.span, this.room);

  final RigWork work;
  final double span;
  final _Room room;

  static const String _id = 'rig-ruler';
  static const BoxStyle _sticks = BoxStyle(position: BoxPosition.sticky, top: Length.zero, layer: 3);
  static const BoxStyle _slider = BoxStyle(position: BoxPosition.relative, grow: 1, minWidth: Length.zero, cursor: BoxCursor.resizeColumn, touchPanning: TouchPanning.none, outline: BoxLine.none, padding: Insets.symmetric(horizontal: Length.px(_edge)));
  static const BoxStyle _inner = BoxStyle(position: BoxPosition.relative, height: Length.percent(100));
  static const BoxStyle _number = BoxStyle(position: BoxPosition.absolute, top: Length.px(4), fontSize: Length.px(11), leading: 1.2, tabularFigures: true, whiteSpace: WhiteSpace.nowrap, transform: <BoxTransform>[Shift(x: Length.percent(-50))]);
  static const BoxStyle _stroke = BoxStyle(position: BoxPosition.absolute, bottom: Length.zero, width: Length.px(1), height: Length.px(5));
  static const BoxStyle _head = BoxStyle(position: BoxPosition.absolute, bottom: Length.zero, width: Length.px(10), height: Length.px(10), corners: BoxCorners.all(Length.px(5)), margin: Insets.only(left: Length.px(-5)));

  void _seek(PointerSpot spot) {
    final BoxArea? area = work.window.areaOf(_id);
    if (area != null) work.seek(tickAt(spot.x, area.left + _edge, area.width - _edge * 2, span));
  }

  bool _key(KeyPress press) {
    if (press.control || press.meta || press.alt) return false;
    final double step = press.shift ? tickSnap : 1;
    final double? to = switch (press.key) {
      BoxKey.arrowLeft || BoxKey.arrowDown => work.time - step,
      BoxKey.arrowRight || BoxKey.arrowUp => work.time + step,
      BoxKey.pageDown => work.time - rulerStep(span),
      BoxKey.pageUp => work.time + rulerStep(span),
      BoxKey.home => 0,
      BoxKey.end => span,
      _ => null,
    };
    if (to == null) {
      if (press.key != BoxKey.space) return false;
      work.toggle();
      return true;
    }
    work.seek(to);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final int step = rulerStep(span, most: room.short ? 5 : 10);
    final List<Widget> numbers = <Widget>[
      for (int tick = 0; tick <= span; tick += step) ...<Widget>[
        StyledBox(styles: const <BoxStyle>[_number], moving: _at(tick.toDouble(), span), children: <Widget>[TextRun('$tick')]),
        StyledBox(styles: <BoxStyle>[_stroke, BoxStyle(background: c.divider)], moving: _at(tick.toDouble(), span)),
      ],
    ];
    return StyledBox(styles: <BoxStyle>[
      _row,
      _sticks,
      BoxStyle(height: Length.px(room.ruler), background: c.panel, border: BoxLines.only(top: BoxLine(1, c.border), bottom: BoxLine(1, c.border))),
    ], children: <Widget>[
      StyledBox(styles: <BoxStyle>[_named, BoxStyle(width: Length.px(room.name))], children: <Widget>[StyledBox.text('Tick', semantics: BoxSemantics.decoration, styles: <BoxStyle>[_what, BoxStyle(color: c.muted)])]),
      AtPlayhead<double>(
        work,
        read: () => work.player.playing ? work.time.floorToDouble() : work.time,
        builder: (BuildContext context, double now) => StyledBox(
          id: _id,
          semantics: BoxSemantics(
            role: BoxRole.slider,
            label: 'Playhead',
            range: BoxRange(now.clamp(0, span).toDouble(), min: 0, max: span, text: 'Tick ${trimmedNumber(now)}, ${secondsLabel(now)}'),
          ),
          tabIndex: 0,
          drag: BoxDrag(slack: 0, onPress: _seek, onMove: _seek),
          onKey: _key,
          styles: <BoxStyle>[_slider, BoxStyle(color: c.muted, on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2))])],
          children: <Widget>[
            StyledBox(semantics: BoxSemantics.decoration, styles: const <BoxStyle>[
              _inner
            ], children: <Widget>[
              ...numbers,
              StyledBox(styles: <BoxStyle>[_head, BoxStyle(background: c.accent)], moving: _at(now, span)),
            ]),
          ],
        ),
      ),
    ]);
  }
}

BoxStyle _at(double tick, double span) => BoxStyle(left: Length.percent(placeOf(tick, span)));
BoxStyle _between(double from, double to, double span) => BoxStyle(left: Length.percent(placeOf(from, span)), right: Length.percent(100 - placeOf(to, span)));

BoxStyle _ground(WorkColors c, {required bool picked, required bool bone}) => BoxStyle(background: picked ? c.selected : (bone ? c.hover : null), border: BoxLines.only(bottom: BoxLine(1, c.divider)));

/// One track: its bone and channel, and its keyframes over the ticks.
class _Lane extends StatelessWidget {
  const _Lane(this.edits, this.track, this.at, this.span, this.room, this.picks);

  final RigEdits edits;
  final JsonMap track;
  final int at;
  final double span;
  final _Room room;
  final RigPicks picks;

  static const BoxStyle _button = BoxStyle(cursor: BoxCursor.pointer, textAlign: TextAlign.left, outline: BoxLine.none);
  static const BoxStyle _reach = BoxStyle(position: BoxPosition.absolute, top: Length.percent(50), height: Length.px(2), margin: Insets.only(top: Length.px(-1)));
  static const BoxStyle _hidden = BoxStyle(position: BoxPosition.absolute, top: Length.px(7), bottom: Length.px(7), corners: BoxCorners.all(Length.px(3)));

  /// Moves the keyframe on, over places that are taken. Answers its new mark.
  String? _step(List<JsonMap> keys, int key, int way, {required bool fine}) {
    final double step = fine ? tickSnap : 1;
    double to = tickOf(keys[key]) + way * step;
    while (keys.indexed.any(((int, JsonMap) each) => each.$1 != key && tickOf(each.$2) == to)) {
      to += way * step;
    }
    if (to < 0 || to > span) return null;
    final int? landed = edits.moveKey(at, key, to, coalesce: 'key-nudge:$at');
    return landed == null ? null : keyMarkId(at, landed);
  }

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final List<JsonMap> keys = keyframesOf(track);
    final TrackTarget? target = TrackTarget.values.where((TrackTarget each) => each.name == track['target']).firstOrNull;
    final bool picked = picks.track == at;
    final Object? blend = track['blend'];
    final String channel = target == null ? '${track['target']}' : (room.short ? shortChannels : channelLabels)[target]!;
    final String name = trackLabel(track);
    return StyledBox(styles: <BoxStyle>[
      _row,
      BoxStyle(height: Length.px(room.lane)),
      _ground(c, picked: picked, bone: track['bone'] == picks.bone),
    ], children: <Widget>[
      StyledBox(
        tag: BoxTag.button,
        id: 'rig-lane-$at',
        title: name,
        semantics: BoxSemantics(label: name, pressed: picked),
        onTap: () => edits.work.pickTrack(picked ? null : at, dock: 'keyframe'),
        styles: <BoxStyle>[_named, _button, BoxStyle(width: Length.px(room.name), color: c.ink, on: <BoxOn>[BoxOn(BoxWhen.hovered, BoxStyle(background: c.hover)), BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2))])],
        children: <Widget>[
          StyledBox.text('${track['bone']}', styles: const <BoxStyle>[_bone]),
          StyledBox.text(blend is String && blend != 'replace' ? '$channel, $blend' : channel, styles: <BoxStyle>[_what, BoxStyle(color: c.muted)]),
        ],
      ),
      StyledBox(id: laneLineId('$at'), styles: const <BoxStyle>[
        _marks
      ], children: <Widget>[
        if (target == TrackTarget.visible)
          for (final (double from, double to) in hiddenSpans(keys, span))
            StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_hidden, BoxStyle(background: c.toggle)], moving: _between(from, to, span)),
        if (keys.length > 1)
          StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_reach, BoxStyle(background: c.border)], moving: _between(tickOf(keys.first), tickOf(keys.last), span)),
        for (final (int key, JsonMap entry) in keys.indexed)
          TimelineMark(
            key: ValueKey<int>(key),
            id: keyMarkId(at, key),
            line: laneLineId('$at'),
            label: '$name keyframe at tick ${trimmedNumber(tickOf(entry))}',
            tick: tickOf(entry),
            span: span,
            snap: tickSnap,
            picked: picks.key == (at, key),
            large: room.short,
            window: edits.work.window,
            onPick: () => edits.work.pickKey(at, key, tick: tickOf(entry), dock: 'keyframe'),
            onDrop: (double to) => edits.moveKey(at, key, to, says: true) != null,
            onStep: (int way, {required bool fine}) => _step(keys, key, way, fine: fine),
            onRemove: () => edits.removeKey(at, key),
            onPlay: edits.work.toggle,
            onLeave: edits.editor.store.endStep,
          ),
      ]),
    ]);
  }
}

/// The sounds and particles of the animation.
class _Events extends StatelessWidget {
  const _Events(this.edits, this.events, this.span, this.room, this.picks);

  final RigEdits edits;
  final List<JsonMap> events;
  final double span;
  final _Room room;
  final RigPicks picks;

  String? _step(int at, int way) {
    final int to = tickOf(events[at]).round() + way;
    if (to < 0 || to > span) return null;
    final int? landed = edits.changeEvent(at, tick: to, step: 'move event', coalesce: 'event-nudge');
    return landed == null ? null : eventMarkId(landed);
  }

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(id: fieldId(r'$.events'), styles: <BoxStyle>[
      _row,
      BoxStyle(height: Length.px(room.lane)),
      _ground(c, picked: false, bone: false),
    ], children: <Widget>[
      StyledBox(styles: <BoxStyle>[_named, BoxStyle(width: Length.px(room.name))], children: <Widget>[StyledBox.text('Events', styles: const <BoxStyle>[_bone])]),
      StyledBox(id: laneLineId('events'), styles: const <BoxStyle>[
        _marks
      ], children: <Widget>[
        for (final (int at, JsonMap event) in events.indexed)
          TimelineMark(
            key: ValueKey<int>(at),
            id: eventMarkId(at),
            line: laneLineId('events'),
            label: '${eventSummary(event)} at tick ${tickOf(event).round()}',
            tick: tickOf(event),
            span: span,
            snap: 1,
            // Events at one tick stand beside each other.
            aside: 6.0 * events.take(at).where((JsonMap each) => tickOf(each) == tickOf(event)).length,
            picked: picks.event == at,
            large: room.short,
            round: true,
            window: edits.work.window,
            onPick: () => edits.work.pickEvent(at, tick: tickOf(event), dock: 'keyframe'),
            onDrop: (double to) => edits.changeEvent(at, tick: to.round(), step: 'move event') != null,
            onStep: (int way, {required bool fine}) => _step(at, way),
            onRemove: () => edits.removeEventAt(at),
            onPlay: edits.work.toggle,
            onLeave: edits.editor.store.endStep,
          ),
      ]),
    ]);
  }
}
