import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import '../../logic/offline/stage_event.dart';
import '../../mc/gui/screen/hud_screen.dart';
import '../../mc/gui/screen/hud_state.dart';
import '../../mc/gui/screen/screen_sheet.dart';
import '../../mc/gui/screen/window_place.dart';
import '../../services/screen_pack.dart';
import '../stage/playback.dart';
import 'head_skins.dart';
import 'screen_controller.dart';

/// Title, action bar, boss bars and sidebar over a picture, in the letters of
/// the game. It fills the box around it and lets the pointer through.
class HudView extends StatefulWidget {
  const HudView({required this.events, required this.clock, this.player, this.shade, this.top = 0, super.key});

  /// Those until now; the picture follows from them and the time of [clock].
  final List<StageEvent> Function() events;
  final Playback clock;
  final String? player;

  /// Two colors behind it, from the top to the foot.
  final (int, int)? shade;

  /// Pixels at the top that something else covers.
  final double top;

  @override
  State<HudView> createState() => _HudViewState();
}

class _HudViewState extends State<HudView> {
  ScreenController? _screen;
  Object? _shown;

  @override
  void initState() => widget.clock.addListener(_look);

  @override
  void didUpdateWidget(HudView oldWidget) {
    if (identical(oldWidget.clock, widget.clock)) return;
    oldWidget.clock.removeListener(_look);
    widget.clock.addListener(_look);
  }

  @override
  void dispose() => widget.clock.removeListener(_look);

  HudState get _state => HudState.of(widget.events(), widget.clock.tick, player: widget.player);

  /// Paints only while something of it shows.
  void _look() {
    final HudState state = _state;
    if (state.empty && _shown == null) return;
    _shown = state.empty ? null : state;
    _screen?.repaint();
  }

  void _draw(ScreenSheet sheet) => hudScreen(sheet, _state);

  static const BoxStyle _over = BoxStyle(
    position: BoxPosition.absolute,
    right: Length.zero,
    bottom: Length.zero,
    left: Length.zero,
    catchesPointer: false,
  );

  @override
  Widget build(BuildContext context) {
    final ScreenPack pack = ScreenPack.of(EditorScope.of(context).host);
    if (!identical(pack, _screen?.pack)) {
      _screen = ScreenController(pack)
        ..fit = WindowPlace.screen
        ..draw = _draw;
    }
    final ScreenController screen = _screen!
      ..shade = widget.shade?.$1
      ..shadeBelow = widget.shade?.$2
      ..repaint();
    return StyledBox(
      semantics: BoxSemantics.decoration,
      styles: <BoxStyle>[_over, BoxStyle(top: Length.px(widget.top))],
      children: <Widget>[
        PlatformSlot<ScreenView>(
          screenSlot,
          ScreenView(screen, EditorScope.of(context).models, HeadSkins.of(EditorScope.of(context))),
          fallback: const StyledBox(),
        ),
      ],
    );
  }
}
