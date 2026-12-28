import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart';
import '../../logic/terrain/terrain_access.dart' show TerrainLine;
import '../../parts/stage/stage_frame.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../state/workspace_repository.dart';
import '../preview/npc_subject.dart';
import 'recording_scene.dart';
import 'recording_work.dart';

/// The recording in three dimensions, played by the NPC that uses it.
class RecordingStage extends StatefulWidget {
  const RecordingStage(this.file, this.work, {required this.views, super.key});

  final FileContext file;
  final RecordingWork work;

  /// Goes to the map.
  final Widget views;

  @override
  State<RecordingStage> createState() => _RecordingStageState();
}

class _RecordingStageState extends State<RecordingStage> {
  late final RecordingScene _scene = RecordingScene(widget.file.editor, widget.work, landed: _landed);
  (WorkspaceSnapshot?, NpcSubject)? _player;

  StageTerrain get _terrain => _scene.terrain;

  @override
  void didChangeDependencies() => _show();

  @override
  void didUpdateWidget(RecordingStage oldWidget) => _show();

  @override
  void dispose() => _scene.dispose();

  void _landed() {
    if (mounted) setState(_show);
  }

  void _show() => _scene.show(widget.work.recording!, _who(widget.file.editor), colour: WorkColors.of(context).link.value);

  NpcSubject _who(Editor editor) {
    final WorkspaceSnapshot? files = editor.store.workspace;
    if (_player case (final WorkspaceSnapshot? of, final NpcSubject npc) when identical(of, files)) return npc;
    final NpcSubject npc = recordingPlayer(files, widget.file.id);
    _player = (files, npc);
    return npc;
  }

  void _pick(StagePoint point) {
    final int? tick = _scene.tickAt(point);
    if (tick == null) return;
    widget.work.seek(tick.toDouble());
    if (!widget.file.editor.host.page.reducedMotion) widget.work.toggle(PageWindow.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final TerrainLine? terrain = _terrain.line(near: 'this recording');
    final bool follows = _scene.view.follows;
    return StageFrame(
      id: 'recording-3d',
      view: StageView(
        _scene.stage,
        label: 'Recording in 3D',
        onPick: _pick,
        onPoint: (StagePoint? point) => point != null && _scene.tickAt(point) != null,
        onKey: (KeyPress press) => press.key == BoxKey.space && widget.work.key(press, PageWindow.of(context)),
      ),
      tools: <Widget>[
        widget.views,
        WorkToolButton(
          WorkTool(
            'Follow',
            id: 'recording-follow',
            icon: ArcaneIcon.video,
            words: true,
            pressed: follows,
            onPressed: () => setState(() => _scene.view.follows = !follows),
          ),
        ),
      ],
      menu: <ArcaneMenuItem>[if (_terrain.available) MenuItemCheckbox(label: 'Terrain', checked: _terrain.on, onChanged: (bool on) => _terrain.toggle(on))],
      tip: terrain?.detail,
      captions: <Widget>[
        if (terrain?.line case final String line) StageCaption(line),
        if (terrain?.line == 'Terrain did not load') Button.ghost(label: 'Retry terrain', size: ButtonSize.sm, onPressed: _terrain.retry),
      ],
    );
  }
}
