import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../host/slots.dart';
import '../../logic/gui/play/action_run.dart' show GuiClick;
import '../../logic/gui/play/window_visit.dart';
import '../../logic/gui/play/world_visit.dart';
import '../stage/playback.dart';
import '../stage/stage_controller.dart';
import '../stage/stage_frame.dart';
import 'happened.dart';
import 'hud_view.dart';
import 'stage_spots.dart';
import 'tried_window.dart';
import 'world_stage.dart';

/// The stage of a hologram or a floating menu with all that goes on in it: the
/// screen of the player over it, the windows it opens, the clock, and what the
/// presses did.
class WorldStageView extends StatelessWidget {
  const WorldStageView(
    this.world, {
    required this.id,
    required this.label,
    required this.plays,
    this.onPlays,
    this.tools = const <Widget>[],
    this.onPick,
    this.canPick,
    this.rings,
    this.menu = const <ArcaneMenuItem>[],
    this.captions = const <Widget>[],
    this.tip,
    this.onReopen,
    super.key,
  });

  final WorldStage<WorldVisit> world;
  final String id, label;

  /// Whether a press does what it does in the game. Otherwise [onPick] opens
  /// its row, where [canPick] says so.
  final bool plays;

  /// Null where nothing is edited.
  final ValueChanged<bool>? onPlays;
  final List<Widget> tools;
  final void Function(StagePoint point)? onPick;
  final bool Function(StagePoint point)? canPick;
  final List<StageSpot> Function()? rings;
  final List<ArcaneMenuItem> menu;
  final List<Widget> captions;
  final String? tip;

  /// Opens again what the player has closed.
  final VoidCallback? onReopen;

  StageController get _stage => world.stage;

  void _pick(StagePoint point) => plays ? world.press(point) : onPick?.call(point);

  bool _point(StagePoint? point) => plays ? world.point(point) : point != null && (canPick?.call(point) ?? false);

  bool _hold(StagePoint point) {
    if (plays) world.hold(point);
    // The drag still turns the view.
    return false;
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _closed = BoxStyle(
    position: BoxPosition.absolute,
    left: Length.zero,
    right: Length.zero,
    bottom: Length.px(16),
    display: BoxDisplay.flex,
    justify: BoxAlign.center,
    layer: 3,
  );
  static const BoxStyle _log = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.start, minWidth: Length.zero, shrink: 0);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final WindowVisit? window = world.visit.window;
    final bool happened = world.visit.events.isNotEmpty || world.strays, timed = world.timed;
    world.looksUpHeads = true;
    return StyledBox(
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        StageFrame(
          id: id,
          view: StageView(
            _stage,
            label: label,
            onPick: _pick,
            onSecond: plays ? (StagePoint point) => world.press(point, right: true) : null,
            onPoint: _point,
            onPress: _hold,
          ),
          tools: <Widget>[
            if (onPlays case final ValueChanged<bool> onPlays) PlaySwitch(id: '$id-plays', on: plays, onChanged: onPlays),
            ...tools,
          ],
          menu: menu,
          captions: captions,
          tip: tip,
          overlay: <Widget>[
            HudView(events: () => world.visit.events, clock: world.clock),
            StageSpots(
              _stage,
              id: '$id-press',
              spots: () => world.spots,
              rings: rings,
              onPress: plays && window == null ? (String spot, {required bool shift}) => world.pressSpot(spot, GuiClick.of(shift: shift)) : null,
              onLook: world.lookAt,
            ),
            if (window != null)
              OverWindow(id: '$id-window', visit: window, press: world.act, height: _stage.heightPx)
            else if (!world.visit.open && onReopen != null)
              StyledBox(
                styles: const <BoxStyle>[_closed],
                children: <Widget>[Button.secondary(id: '$id-again', label: 'Open again', size: ButtonSize.sm, onPressed: onReopen)],
              ),
          ],
          controls: !happened && !timed
              ? null
              : StyledBox(
                  styles: <BoxStyle>[BoxStyle(shrink: 0, border: BoxLines.only(top: BoxLine(1, c.divider)))],
                  children: <Widget>[
                    if (timed) PlayRow(world.clock, id: '$id-clock'),
                    if (happened)
                      StyledBox(
                        styles: const <BoxStyle>[_log],
                        children: <Widget>[
                          Happened(world.visit.events, most: 4),
                          if (!timed)
                            IconButton(
                              icon: ArcaneIcon.rotateCcw(size: IconSize.sm),
                              tooltip: 'Again',
                              size: ButtonSize.iconSm,
                              onPressed: world.again,
                            ),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
