import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/text_animation.dart';
import '../../logic/terrain/terrain_access.dart' show TerrainFacts, TerrainLine, terrainLine;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/world_stage_view.dart';
import '../../parts/stage/stage.dart' show restsMotion;
import '../../parts/stage/stage_frame.dart';
import '../../services/terrain/terrain_link.dart';
import '../../state/workspace_repository.dart';
import '../preview/npc_figure.dart' show StageLayers;
import 'hologram_stage.dart';
import 'hologram_view.dart';

/// A hologram as it hangs in the world, to be tried.
class HologramPreview extends StatelessWidget {
  const HologramPreview(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(WorkspaceSnapshot?, int?, int?)>(
    read: (Editor editor) => (editor.store.workspace, file.state.shownPage, file.state.shownVariant),
    also: (file.key, file.document),
    builder: (BuildContext context, Editor editor, (WorkspaceSnapshot?, int?, int?) now) =>
        _HologramPicture(file, files: now.$1, page: now.$2, variant: now.$3),
  );
}

class _HologramPicture extends StatefulWidget {
  const _HologramPicture(this.file, {required this.files, required this.page, required this.variant});

  final FileContext file;
  final WorkspaceSnapshot? files;
  final int? page, variant;

  @override
  State<_HologramPicture> createState() => _HologramPictureState();
}

class _HologramPictureState extends State<_HologramPicture> {
  Editor? _editor;
  HologramStage? _stage;
  Object? _shown;
  bool _plays = true;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _stage?.dispose();
    _editor = editor;
    _stage = HologramStage(editor, _redraw, still: restsMotion(context));
    _shown = null;
    _show();
  }

  @override
  void didUpdateWidget(_HologramPicture oldWidget) => _show();

  @override
  void dispose() => _stage?.dispose();

  void _redraw() {
    if (mounted) setState(() {});
  }

  JsonMap get _json => asMap(widget.file.document.json);

  /// The lines that the form shows, which may be gone by now.
  ShownPart get _part {
    final List<Object?> pages = asList(_json['pages']);
    final int? variant = widget.variant != null && widget.variant! < asList(_json['variants']).length ? widget.variant : null;
    return (page: widget.page == null ? null : asString(asMap(pages.elementAtOrNull(widget.page!))['id']), variant: variant);
  }

  /// What somebody tried stays until the file or its neighbours change.
  void _show() {
    final Object now = (widget.file.document, widget.files?.documents, _part);
    if (now == _shown) return;
    _shown = now;
    _stage!.open(widget.file.id, _json, part: _part, animations: workspaceAnimations(widget.files?.documents ?? const <AnimusDocument>[]), files: widget.files);
  }

  /// Opens the row of the line that was pressed.
  void _pick(StagePoint point) {
    final int? line = _stage!.lineAt(point);
    if (line == null) return;
    final FileContext file = widget.file.latest;
    final HologramView view = HologramView.of(file);
    // The player may have turned to another page.
    final int turned = asList(_json['pages']).indexWhere((Object? each) => asMap(each)['id'] == _stage!.visit.pageId);
    final String lines = view.variant != null && !view.takesLines || turned < 0 ? view.lines : childPath(indexPath(pagesPath, turned), 'lines');
    final String? row = file.state.lists.of(lines, asList(file.at(lines))).elementAtOrNull(line);
    if (row != null) file.state.open[row] = true;
    _editor!.actions.openAt(file.kind, file.id, indexPath(lines, line));
  }

  List<ArcaneMenuItem> get _menu {
    final HologramStage stage = _stage!;
    final bool paired = TerrainLink.client != null || TerrainLink.absence.isNotEmpty;
    final String? none = TerrainLink.client != null ? null : terrainLine(TerrainFacts(absence: TerrainLink.absence))?.line ?? 'The server shares no terrain';
    return <ArcaneMenuItem>[
      MenuItemCheckbox(label: 'Player beside', checked: stage.playerBeside, onChanged: (bool value) => stage.playerBeside = value),
      if (paired)
        MenuItemCheckbox(
          label: 'Terrain',
          checked: none == null && stage.terrain.on,
          disabled: none != null,
          description: none,
          onChanged: (bool value) {
            StageLayers.of(_editor!).terrain = value;
            stage.terrain.toggle(value);
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final HologramStage stage = _stage!;
    final List<String> notes = stage.notes;
    final TerrainLine? land = stage.terrain.line(near: 'this hologram');
    final bool failed = land?.line == 'Terrain did not load';
    return WorldStageView(
      stage,
      id: 'hologram-stage',
      label: 'Preview of ${_editor!.actions.nameOf(DocumentKind.hologram, widget.file.id)}',
      plays: _plays,
      onPlays: (bool plays) => setState(() => _plays = plays),
      onPick: _pick,
      canPick: (StagePoint point) => stage.lineAt(point) != null,
      menu: _menu,
      captions: <Widget>[
        if (land?.line case final String line)
          StageCaption(line, tone: failed ? WorkTone.warning : WorkTone.neutral, act: failed ? ('Retry', stage.terrain.retry) : null),
        if (!stage.visit.shows) const StageCaption('Hidden from the player', tone: WorkTone.warning),
        if (notes.isNotEmpty) StageCaption(notes.length == 1 ? notes.single : '${notes.length} notes'),
      ],
      tip: <String>[?land?.detail, if (notes.length > 1) ...notes].join(' '),
    );
  }
}
