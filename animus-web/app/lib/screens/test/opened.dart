import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/play/window_visit.dart';
import '../../logic/gui/text_animation.dart' show workspaceAnimations;
import '../../mc/gui/screen/hud_state.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/hud_view.dart';
import '../../parts/gui/tried_window.dart';
import '../../parts/gui/world_stage_view.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage.dart' show restsMotion;
import '../menu/menu_stage.dart';

/// A shop or a chest GUI that a behavior opened, to be used as a player does.
class OpenedWindow extends StatefulWidget {
  const OpenedWindow(this.kind, this.document, this.json, {required this.npc, required this.name, required this.height, required this.focuses, required this.onClosed, super.key});

  /// Of its boxes on the page.
  final String name;
  final DocumentKind kind;
  final String document;
  final JsonMap json;

  /// The one that opened it.
  final JsonMap npc;
  final double height;
  final bool focuses;
  final VoidCallback onClosed;

  @override
  State<OpenedWindow> createState() => _OpenedWindowState();
}

class _OpenedWindowState extends State<OpenedWindow> {
  late final WindowVisit _visit = widget.kind == DocumentKind.shop
      ? WindowVisit.shop(widget.document, widget.json, find: windowsOf(EditorScope.of(context)), npc: widget.npc)
      : WindowVisit.gui(widget.document, widget.json, find: windowsOf(EditorScope.of(context)), npc: widget.npc);
  final Playback _clock = Playback();

  @override
  void initState() => _clock.addListener(_pass);

  @override
  void dispose() => _clock.dispose();

  void _pass() {
    if (!_clock.playing) return;
    if (_visit.passTo(_clock.tick.floor())) _shown();
    if (_visit.idle && !HudState.of(_visit.events, _clock.tick).moving) _clock.pause();
  }

  void _press(void Function() work) {
    work();
    _shown();
    if (_visit.open) _clock.play(PageWindow.of(context));
  }

  void _shown() {
    if (!mounted) return;
    _visit.open ? setState(() {}) : widget.onClosed();
  }

  static const BoxStyle _all = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, layer: 3);

  @override
  Widget build(BuildContext context) => StyledBox(
    styles: const <BoxStyle>[_all],
    children: <Widget>[
      HudView(events: () => _visit.events, clock: _clock),
      OverWindow(id: widget.name, visit: _visit, press: _press, height: widget.height, focuses: widget.focuses),
    ],
  );
}

/// A floating menu that a behavior opened, in place of the NPC.
class OpenedMenu extends StatefulWidget {
  const OpenedMenu(this.document, this.json, {required this.name, required this.onClosed, super.key});

  /// Of its boxes on the page.
  final String name;
  final String document;
  final JsonMap json;
  final VoidCallback onClosed;

  @override
  State<OpenedMenu> createState() => _OpenedMenuState();
}

class _OpenedMenuState extends State<OpenedMenu> {
  MenuStage? _stage;

  @override
  void didChangeDependencies() {
    if (_stage != null) return;
    final Editor editor = EditorScope.of(context);
    _stage = MenuStage(editor, _look, still: restsMotion(context))
      ..open(widget.document, widget.json, animations: workspaceAnimations(editor.store.workspace?.documents ?? const <AnimusDocument>[]));
  }

  void _look() {
    if (!mounted) return;
    _stage!.visit.open || _stage!.visit.window != null ? setState(() {}) : widget.onClosed();
  }

  @override
  void dispose() => _stage?.dispose();

  @override
  Widget build(BuildContext context) => WorldStageView(
    _stage!,
    id: widget.name,
    label: EditorScope.of(context).actions.nameOf(DocumentKind.menu, _stage!.visit.id),
    plays: true,
    tools: <Widget>[WorkToolButton(WorkTool('Close', id: '${widget.name}-close', icon: ArcaneIcon.x, words: true, onPressed: widget.onClosed))],
  );
}
