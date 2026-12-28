import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import 'stage_controller.dart';

/// Whether the person asked for less motion.
bool restsMotion(BuildContext context) => context.dependOnInheritedWidgetOfExactType<EditorScope>()?.editor.host.page.reducedMotion ?? false;

/// The keys that [StageController.key] knows, by the press of one.
String? stageKeyOf(KeyPress press) => press.control || press.meta || press.alt
    ? null
    : switch (press.key) {
        BoxKey.arrowLeft => 'ArrowLeft',
        BoxKey.arrowRight => 'ArrowRight',
        BoxKey.arrowUp => 'ArrowUp',
        BoxKey.arrowDown => 'ArrowDown',
        _ => press.character,
      };

/// How to look around, for the words behind the (i).
String stageControls(PageWindow window, {bool walks = false}) => walks
    ? (window.hovers
          ? 'W, A, S and D or the arrow keys walk, twice W runs, Space jumps, Shift sneaks and gets off. Drag to look around. Press somebody to click, with the right button to hit.'
          : 'The left thumb walks, the right one looks around. Tap somebody to click, hold to hit.')
    : window.hovers
    ? 'Drag to turn. Hold Shift to move, ${window.isApple ? 'Cmd' : 'Ctrl'} and the wheel to zoom. The arrow keys, + and - do the same, 0 resets the view.'
    : 'Drag sideways to turn. Two fingers move and zoom.';

/// The 3D stage itself. It fills the box around it and takes the keys that
/// turn the view.
class Stage extends StatefulWidget {
  const Stage(this.view, {this.id, super.key});

  final StageView view;

  /// Of the box that takes the focus.
  final String? id;

  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> {
  static const BoxStyle _box = BoxStyle(
    position: BoxPosition.relative,
    display: BoxDisplay.flex,
    grow: 1,
    width: Length.full,
    height: Length.full,
    minWidth: Length.zero,
    minHeight: Length.zero,
    layer: 0,
  );

  /// Under the ring of the focus, which the box around it draws.
  static const BoxStyle _picture = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, display: BoxDisplay.flex, layer: -1);

  static final Expando<BoxStyle> _looks = Expando<BoxStyle>('stage');

  static BoxStyle _look(WorkColors c) => _looks[c] ??= BoxStyle(
        background: c.inset,
        outline: BoxLine.none,
        on: <BoxOn>[BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: -2))],
      );

  @override
  void didChangeDependencies() => _rest();

  @override
  void didUpdateWidget(Stage oldWidget) => _rest();

  void _rest() => widget.view.controller.calm = restsMotion(context);

  bool _key(KeyPress press) {
    if (widget.view.onKey?.call(press) ?? false) return true;
    final String? key = stageKeyOf(press);
    if (widget.view.onWalk != null && key != '0') return false;
    return key != null && widget.view.controller.key(key, shift: press.shift);
  }

  @override
  Widget build(BuildContext context) => StyledBox(
        id: widget.id,
        semantics: BoxSemantics(role: BoxRole.img, label: widget.view.label),
        tabIndex: 0,
        onKey: _key,
        styles: <BoxStyle>[_box, _look(WorkColors.of(context))],
        children: <Widget>[
          StyledBox(styles: const <BoxStyle>[_picture], children: <Widget>[PlatformSlot<StageView>(stageSlot, widget.view, fallback: const StyledBox())]),
        ],
      );
}
