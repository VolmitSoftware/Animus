import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/reveal.dart' show fieldId;
import '../../host/slots.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../logic/rig_gizmo_edit.dart';
import '../../parts/stage/stage_controller.dart' show StageSide;
import '../../parts/stage/stage_frame.dart';
import 'rig_edits.dart';
import 'rig_handles.dart';
import 'rig_open.dart';
import 'rig_work.dart';

/// The bodies a rig may stand in for on its page.
const List<String> _bodies = <String>[
  'minecraft:player', 'minecraft:armor_stand', 'minecraft:horse', 'minecraft:turtle', 'minecraft:frog', 'minecraft:llama', 'minecraft:armadillo', //
  'minecraft:ender_dragon',
];

/// The rig in 3D with handles on the picked bone.
class RigStage extends StatelessWidget {
  const RigStage(this.open, this.picks, {this.low = false, super.key});

  final RigOpen open;
  final RigPicks picks;

  /// Over the timeline of a phone, where the tools have no room.
  final bool low;

  static const BoxStyle _name = BoxStyle(fontSize: Length.px(12), padding: Insets.only(left: Length.px(6)), whiteSpace: WhiteSpace.nowrap);

  String get _tip => <String>[
        open.animation == null ? "A handle changes the pivot, the rest rotation or the visual's scale of the picked bone." : 'A handle keys the picked bone at the playhead.',
        'With the arrow keys a handle moves by a step, with Shift by a quarter of one.',
        picks.notes,
      ].where((String each) => each.isNotEmpty).join(' ');

  void _pick(StagePoint point) {
    final RigWork work = open.work;
    final String? joint = jointAt(work, point.x, point.y), bone = joint ?? work.drawnAt(point.x, point.y);
    if (bone == null) return;
    open.animation != null && joint == null ? work.again() : work.press(bone);
  }

  bool _key(KeyPress press) {
    if (press.key == BoxKey.space && open.animation != null && open.work.clip != null) {
      open.work.toggle();
      return true;
    }
    if (press.control || press.meta || press.alt) return false;
    final int at = const <String>['1', '2', '3'].indexOf(press.character ?? '');
    if (at < 0) return false;
    open.work.stage.side = StageSide.values[at];
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final RigWork work = open.work;
    final RigEdits edits = RigEdits(open);
    final bool body = open.rigJson['body'] == 'shown';
    final WorkColors c = WorkColors.of(context);
    return StageFrame(
      id: 'rig-stage',
      view: StageView(
        work.stage,
        label: '${open.name}${picks.bone == null ? '' : ', bone ${picks.bone} picked'}',
        onPick: _pick,
        onPoint: (StagePoint? point) {
          final String? under = point == null ? null : jointAt(work, point.x, point.y) ?? work.drawnAt(point.x, point.y);
          work.point(under);
          return under != null;
        },
        onKey: _key,
      ),
      sides: true,
      tools: low
          ? const <Widget>[]
          : <Widget>[
              WorkChoice<GizmoMode>(
                id: 'rig-mode',
                label: 'Handles',
                options: <WorkOption<GizmoMode>>[for (final GizmoMode each in GizmoMode.values) WorkOption<GizmoMode>(each, each.label)],
                value: picks.mode,
                onChanged: work.setMode,
              ),
              if (!open.file.phone) ...<Widget>[
                StyledBox.text('Body', styles: <BoxStyle>[_name, BoxStyle(color: c.muted)]),
                StyledBox(id: fieldId(r'$.body'), children: <Widget>[
                  WorkChoice<bool>(
                    id: 'rig-body',
                    label: 'Body',
                    options: const <WorkOption<bool>>[WorkOption<bool>(false, 'Rig only'), WorkOption<bool>(true, 'With body')],
                    value: body,
                    onChanged: (bool shown) => edits.setBody(shown: shown),
                  ),
                ]),
              ],
            ],
      menu: <ArcaneMenuItem>[
        if (open.file.phone && !low) ...<ArcaneMenuItem>[
          const MenuItemLabel(label: 'Body'),
          MenuItemRadio(label: 'Rig only', group: 'body', value: 'hidden', selected: !body, onChanged: (String _) => edits.setBody(shown: false)),
          MenuItemRadio(label: 'With body', group: 'body', value: 'shown', selected: body, onChanged: (String _) => edits.setBody(shown: true)),
        ],
        if (body) ...<ArcaneMenuItem>[
          const MenuItemLabel(label: 'Preview on'),
          for (final String each in _bodies) MenuItemRadio(label: bodyLabel(each), group: 'preview', value: each, selected: picks.body == each, onChanged: work.setBody),
        ],
      ],
      captions: <Widget>[
        if (picks.fault case final String fault) StageCaption(fault, tone: WorkTone.problem),
        if (picks.idle) const StageCaption('Playing idle'),
        if (picks.alone case final String alone) StageCaption('Only $alone', act: ('Show all', () => work.isolate(null))),
      ],
      tip: _tip,
      overlay: <Widget>[RigHandles(edits)],
    );
  }
}

/// Follows the playhead and draws again when what it [read]s is new.
class AtPlayhead<T extends Object> extends StatefulWidget {
  const AtPlayhead(this.work, {required this.read, required this.builder, super.key});

  final RigWork work;
  final T Function() read;
  final Widget Function(BuildContext context, T now) builder;

  @override
  State<AtPlayhead<T>> createState() => _AtPlayheadState<T>();
}

class _AtPlayheadState<T extends Object> extends State<AtPlayhead<T>> {
  late T _now = widget.read();

  @override
  void initState() => widget.work.follow(_look);

  @override
  void didUpdateWidget(AtPlayhead<T> oldWidget) {
    if (!identical(oldWidget.work, widget.work)) {
      oldWidget.work.leave(_look);
      widget.work.follow(_look);
    }
    _now = widget.read();
  }

  @override
  void dispose() => widget.work.leave(_look);

  void _look() {
    final T now = widget.read();
    if (mounted && now != _now) setState(() => _now = now);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}
