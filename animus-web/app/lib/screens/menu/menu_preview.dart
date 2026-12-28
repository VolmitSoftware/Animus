import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/menu_layout.dart' show MenuPart;
import '../../logic/gui/text_animation.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/world_stage_view.dart';
import '../../parts/stage/stage.dart' show restsMotion;
import '../../parts/stage/stage_frame.dart';
import 'components_tab.dart' show componentsPath;
import 'menu_stage.dart';

/// A floating menu as the player who opened it sees it, to be tried.
class MenuPreview extends StatelessWidget {
  const MenuPreview(this.file, {super.key});

  final FileContext file;

  /// The components whose rows are open, by index.
  static List<int> _open(FileContext file) {
    final List<Object?> parts = asList(file.at(componentsPath));
    final List<String> names = file.state.lists.of(componentsPath, parts);
    return <int>[
      for (int at = 0; at < parts.length; at++)
        if (file.state.open[names[at]] ?? false) at,
    ];
  }

  @override
  Widget build(BuildContext context) => Watch<(List<AnimusDocument>?, String)>(
    read: (Editor editor) => (editor.store.workspace?.documents, _open(file).join(',')),
    also: (file.key, file.document),
    builder: (BuildContext context, Editor editor, (List<AnimusDocument>?, String) now) =>
        _MenuPicture(file, open: _open(file), animations: workspaceAnimations(now.$1 ?? const <AnimusDocument>[])),
  );
}

class _MenuPicture extends StatefulWidget {
  const _MenuPicture(this.file, {required this.open, required this.animations});

  final FileContext file;
  final List<int> open;
  final Map<String, JsonMap> animations;

  @override
  State<_MenuPicture> createState() => _MenuPictureState();
}

class _MenuPictureState extends State<_MenuPicture> {
  Editor? _editor;
  MenuStage? _stage;
  AnimusDocument? _document;
  bool _plays = true;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _stage?.dispose();
    _editor = editor;
    _stage = MenuStage(editor, _redraw, still: restsMotion(context));
    _document = null;
    _show();
  }

  @override
  void didUpdateWidget(_MenuPicture oldWidget) => _show(animations: oldWidget.animations.length != widget.animations.length);

  @override
  void dispose() => _stage?.dispose();

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// What somebody tried stays until the file changes.
  void _show({bool animations = false}) {
    if (identical(_document, widget.file.document) && !animations) return;
    _document = widget.file.document;
    _stage!.open(widget.file.id, asMap(widget.file.document.json), animations: widget.animations);
  }

  /// Opens the row of the component that was pressed, in the file it is of.
  void _pick(StagePoint point) {
    final MenuPart? part = _stage!.partAt(point);
    if (part == null) return;
    final String id = _stage!.visit.id;
    final int index = asList(_stage!.visit.json['components']).indexWhere((Object? each) => identical(each, part.component));
    if (index < 0) return;
    final FileContext file = widget.file.latest;
    if (id == file.id) file.state.open[file.state.lists.of(componentsPath, asList(file.at(componentsPath)))[index]] = true;
    _editor!.actions.openAt(DocumentKind.menu, id, indexPath(componentsPath, index));
  }

  @override
  Widget build(BuildContext context) {
    final MenuStage stage = _stage!;
    final List<String> notes = stage.notes;
    final bool own = stage.visit.id == widget.file.id;
    return WorldStageView(
      stage,
      id: 'menu-stage',
      label: 'Preview of ${_editor!.actions.nameOf(DocumentKind.menu, stage.visit.id)}',
      plays: _plays,
      onPlays: (bool plays) => setState(() => _plays = plays),
      tools: <Widget>[
        if (_plays && stage.visit.open)
          WorkToolButton(WorkTool('Walk away', id: 'menu-walk', icon: ArcaneIcon.footprints, words: true, onPressed: stage.walkAway)),
      ],
      onPick: _pick,
      canPick: (StagePoint point) => stage.partAt(point) != null,
      rings: own ? () => stage.ringsOf(widget.open) : null,
      captions: <Widget>[
        if (!own) StageCaption(_editor!.actions.nameOf(DocumentKind.menu, stage.visit.id)),
        if (notes.isNotEmpty) StageCaption(notes.length == 1 ? notes.single : '${notes.length} notes'),
      ],
      tip: notes.length > 1 ? notes.join(' ') : null,
      onReopen: stage.reopen,
    );
  }
}
