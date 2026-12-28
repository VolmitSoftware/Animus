import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/stage/stage.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_state.dart';
import '../../state/workspace_repository.dart';
import 'npc_figure.dart';
import 'npc_subject.dart';

/// The figure of one NPC without tools. Its workspace may not be open; it is
/// only read then.
class FigureView extends StatefulWidget {
  const FigureView({required this.npcId, required this.workspaceId, this.files, this.speech, this.onOpen, super.key});

  final String npcId, workspaceId;

  /// What it says, in a bubble over it.
  final String? speech;

  /// Runs for a press on the figure, which looks at the pointer then.
  final VoidCallback? onOpen;

  /// The files, when this browser stores no workspace of that id.
  final WorkspaceSnapshot? files;

  @override
  State<FigureView> createState() => _FigureViewState();
}

class _FigureViewState extends State<FigureView> {
  Editor? _editor;
  NpcFigure? _figure;
  WorkspaceSnapshot? _files;
  StageState? _state;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _leave();
    _editor = editor;
    _figure = NpcFigure(editor, _redraw, alone: true, attentive: widget.onOpen != null);
    _figure!.stage.addListener(_look);
    editor.models.addListener(_look);
    editor.store.addListener(_show);
    unawaited(_read());
  }

  void _leave() {
    _editor?.store.removeListener(_show);
    _editor?.models.removeListener(_look);
    _figure?.stage.removeListener(_look);
    _figure?.dispose();
  }

  @override
  void didUpdateWidget(FigureView oldWidget) {
    if (oldWidget.workspaceId != widget.workspaceId) {
      _files = null;
      unawaited(_read());
    }
    _show();
  }

  @override
  void dispose() => _leave();

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// The view turns many times a second, which changes nothing here.
  void _look() {
    final StageState now = stageStateOf(_figure!.stage);
    if (mounted && now != _state) setState(() => _state = now);
  }

  Future<void> _read() async {
    final String id = widget.workspaceId;
    if (widget.files case final WorkspaceSnapshot files) {
      _files = files;
    } else if (_editor!.store.workspace?.id != id) {
      final WorkspaceSnapshot? files = await _editor!.store.loadWorkspace(id);
      if (!mounted || id != widget.workspaceId) return;
      _files = files;
    }
    _show();
    _redraw();
  }

  void _show() {
    _figure!.say(widget.speech);
    final WorkspaceSnapshot? open = _editor!.store.workspace;
    final WorkspaceSnapshot? files = open?.id == widget.workspaceId ? open : _files;
    final AnimusDocument? npc = files?.document(DocumentKind.npc, widget.npcId);
    if (npc != null) _figure!.show(NpcSubject(npc.id, asMap(npc.json), files));
  }

  bool _point(StagePoint? point) {
    final NpcFigure figure = _figure!;
    figure.pointer = point;
    figure.stage.touch();
    return point != null && figure.isAt(point);
  }

  void _pick(StagePoint point) {
    if (_figure!.isAt(point)) widget.onOpen!();
  }

  static const BoxStyle _box = BoxStyle(position: BoxPosition.relative, display: BoxDisplay.flex, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) {
    final StageController stage = _figure!.stage;
    final StageState state = _state ??= stageStateOf(stage);
    final NpcSubject? npc = _figure!.npc;
    final String name = npc == null ? '' : guiPlainText(asString(npc.json['name']) ?? '').trim();
    return StyledBox(styles: const <BoxStyle>[
      _box
    ], children: <Widget>[
      Stage(StageView(stage, label: name.isEmpty ? 'Character' : name, onPick: widget.onOpen == null ? null : _pick, onPoint: widget.onOpen == null ? null : _point)),
      if (state != StageState.ready) StageCover(stage, state, still: npc == null ? null : Face(skin: npc.look.skin, body: npc.look.type, uuid: npc.uuid, size: 96)),
    ]);
  }
}
