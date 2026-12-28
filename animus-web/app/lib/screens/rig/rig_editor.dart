import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/toasts.dart' show timelineId;
import '../../logic/page/setting_index.dart';
import '../../model/document_kind.dart';
import '../../state/live_session.dart';
import 'bone_panel.dart';
import 'bones_panel.dart';
import 'keyframe_panel.dart';
import 'rig_edits.dart';
import 'rig_files.dart';
import 'rig_open.dart';
import 'rig_settings.dart';
import 'rig_stage.dart';
import 'rig_timeline.dart';
import 'rig_work.dart';

/// A rig with its bones, or an animation, which opens on the same stage with
/// its timeline.
final class RigEditor extends FileEditor {
  const RigEditor(this.kind);

  /// [DocumentKind.rig] or [DocumentKind.animation].
  final DocumentKind kind;

  bool get _moves => kind == DocumentKind.animation;

  @override
  List<FileTab> tabs(FileContext file) => <FileTab>[
        const FileTab('stage', 'Stage', fills: true),
        if (file.phone && _moves) const FileTab('timeline', 'Timeline', fills: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => <DockTab>[
        const DockTab('bones', 'Bones', keeps: true),
        const DockTab('bone', 'Bone', keeps: true),
        DockTab('keyframe', 'Keyframe', disabledBecause: _moves ? null : 'Pick an animation first'),
      ];

  @override
  List<SettingEntry> get settings => _moves ? animationSettings : rigSettings;

  @override
  List<Widget> headerTools(FileContext file) => <Widget>[AnimationChoice(file)];

  @override
  List<ArcaneMenuItem> menu(FileContext file) => rigFileItems(file.editor, RigOpen(file).rigId);

  @override
  Widget body(FileContext file, String tab) => _RigPage(file, timeline: tab == 'timeline');

  @override
  Widget dockBody(FileContext file, String dockTab) => RigWatch(
        file,
        builder: (BuildContext context, RigOpen open, RigPicks picks) => open.rig == null
            ? const WorkEmpty(title: 'The rig is not here')
            : switch (dockTab) {
                'bone' => BonePanel(open, picks),
                'keyframe' => KeyframePanel(open, picks),
                _ => BonesPanel(open, picks),
              },
      );
}

/// The stage with the timeline under it. An animation plays as long as this
/// is on the page.
class _RigPage extends StatefulWidget {
  const _RigPage(this.file, {required this.timeline});

  final FileContext file;

  /// The page with the timeline of a phone.
  final bool timeline;

  @override
  State<_RigPage> createState() => _RigPageState();
}

class _RigPageState extends State<_RigPage> {
  late RigWork _work = RigOpen(widget.file).work;

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _low = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(220), shrink: 0);

  @override
  void initState() {
    _work.attach();
    _read();
  }

  @override
  void didUpdateWidget(_RigPage oldWidget) {
    final RigWork work = RigOpen(widget.file).work;
    if (identical(work, _work)) return;
    _work.detach();
    _work = work..attach();
    _read();
  }

  @override
  void dispose() => _work.detach();

  /// A paired server has the rig and its animations as files that are read
  /// when somebody needs them.
  void _read() {
    final List<DocumentRef> missing = RigOpen(widget.file).missing;
    if (missing.isNotEmpty) unawaited(widget.file.editor.session?.ensureLoaded(missing));
  }

  @override
  Widget build(BuildContext context) => RigWatch(widget.file, builder: _page);

  Widget _page(BuildContext context, RigOpen open, RigPicks picks) {
    if (open.rig == null) return _absent(open);
    if (widget.timeline) {
      return StyledBox(styles: const <BoxStyle>[
        _fill
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[_low], children: <Widget>[RigStage(open, picks, low: true)]),
        RigTimeline(open, picks),
      ]);
    }
    final Widget stage = RigStage(open, picks);
    if (open.animation == null || open.file.phone) {
      return StyledBox(styles: const <BoxStyle>[
        _fill
      ], children: <Widget>[
        stage,
        if (open.animations.isEmpty && open.animation == null)
          StyledBox(id: timelineId, children: <Widget>[
            WorkBar(
              label: 'Animations',
              middle: const StyledBox(children: <Widget>[Text('No animations yet')]),
              end: <Widget>[Button.outline(label: 'New animation', icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.sm, onPressed: RigEdits(open).newOne)],
            ),
          ]),
      ]);
    }
    return WorkSplit(
      label: 'Timeline',
      rows: true,
      sizesSecond: true,
      size: 260,
      min: 140,
      max: 620,
      first: stage,
      second: RigTimeline(open, picks),
    );
  }

  Widget _absent(RigOpen open) {
    final Editor editor = open.editor;
    if (open.missing.isNotEmpty && editor.session != null) return WorkLoading('Reading ${open.name}');
    return WorkEmpty(
      title: open.rigId.isEmpty ? 'This animation names no rig' : '${open.name} is not in this workspace',
      actions: <Widget>[Button.outline(label: 'Show rigs', size: ButtonSize.sm, onPressed: () => editor.actions.showList(DocumentKind.rig))],
    );
  }
}
