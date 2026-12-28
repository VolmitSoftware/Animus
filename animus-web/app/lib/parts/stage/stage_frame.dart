import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import 'stage.dart';
import 'stage_controller.dart';
import 'stage_day.dart';
import 'stage_state.dart';

/// A stage with its tools, and what it says about the figure in one line
/// under the picture.
///
/// Reset view, Full screen and "..." stand in the corner of the picture, or
/// at the end of the bar that [tools] make, where a phone has Reset view in
/// the menu. For a finger they are as high as a name over a head, so without
/// a bar they stand in the line under the picture there.
class StageFrame extends StatefulWidget {
  const StageFrame({
    required this.view,
    required this.id,
    this.tools = const <Widget>[],
    this.sides = false,
    this.menu = const <ArcaneMenuItem>[],
    this.captions = const <Widget>[],
    this.tip,
    this.empty,
    this.overlay = const <Widget>[],
    this.controls,
    this.still,
    this.ownDay = false,
    super.key,
  });

  final StageView view;

  /// Of the box that fills the screen in full screen.
  final String id;

  /// A bar over the picture, for a stage that is worked on.
  final List<Widget> tools;

  /// Whether it can be looked at from the front, the side and above without
  /// perspective.
  final bool sides;
  final List<ArcaneMenuItem> menu;

  /// What there is to say about the figure. A press on one is a [Button].
  final List<Widget> captions;

  /// More about the figure for the (i), before how to look around.
  final String? tip;

  /// Stands in place of the stage while there is nothing to show.
  final Widget? empty;

  /// Over the picture, such as handles.
  final List<Widget> overlay;

  /// Under the line, such as what plays the figure.
  final Widget? controls;

  /// What a browser without 3D shows, such as a large face.
  final Widget? still;

  /// The time of day is that of the stage, and not chosen here.
  final bool ownDay;

  static bool _touch(PageWindow window) => !window.hovers || window.width <= WorkSize.narrow;

  /// Pixels at the top of a picture without a bar that its buttons cover.
  static double coveredTop(PageWindow window) => _touch(window) ? 0 : 36;

  @override
  State<StageFrame> createState() => _StageFrameState();
}

class _StageFrameState extends State<StageFrame> {
  PageWindow? _window;
  VoidCallback? _rest;
  bool _full = false;
  late StageController _stage = widget.view.controller;
  late (StageState, List<String>, StageSide?, double) _shown = _now();

  static const BoxStyle _frame = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _picture = BoxStyle(position: BoxPosition.relative, display: BoxDisplay.flex, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _corner = BoxStyle(position: BoxPosition.absolute, top: Length.px(6), right: Length.px(6), display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(2), padding: Insets.all(Length.px(2)), corners: BoxCorners.all(Length.px(6)), layer: 4);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, shrink: 0, minHeight: Length.px(WorkSize.row), padding: Insets.symmetric(horizontal: Length.px(8)), columnGap: Length.px(8));
  static const BoxStyle _captions = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(10), rowGap: Length.px(2), grow: 1, minWidth: Length.zero, fontSize: Length.px(12), padding: Insets.symmetric(vertical: Length.px(3)));

  @override
  void initState() => _follow();

  void _follow() {
    _stage.addListener(_look);
    _stage.models?.addListener(_look);
  }

  void _leave() {
    _stage.removeListener(_look);
    _stage.models?.removeListener(_look);
  }

  @override
  void didUpdateWidget(StageFrame oldWidget) {
    if (identical(widget.view.controller, _stage)) return;
    _leave();
    _stage = widget.view.controller;
    if (!widget.ownDay) _stage.dayTime = StageDay.of(EditorScope.of(context)).ticks;
    _shown = _now();
    _follow();
  }

  @override
  void didChangeDependencies() {
    if (!widget.ownDay) _stage.dayTime = StageDay.of(EditorScope.of(context)).ticks;
    final PageWindow window = PageWindow.of(context);
    if (identical(window, _window)) return;
    _rest?.call();
    _window = window;
    _rest = window.fullScreen.follow(() {
      final bool now = window.fullScreen.box == widget.id;
      if (mounted && now != _full) setState(() => _full = now);
    });
  }

  @override
  void dispose() {
    _leave();
    _rest?.call();
  }

  (StageState, List<String>, StageSide?, double) _now() => (stageStateOf(_stage), _stage.notes, _stage.side, widget.ownDay ? 0 : _stage.dayTime);

  /// The camera moves many times a second, which changes nothing here.
  void _look() {
    final (StageState, List<String>, StageSide?, double) now = _now();
    if (mounted && now != _shown) setState(() => _shown = now);
  }

  Future<void> _fill() async {
    final PageFullScreen screen = _window!.fullScreen;
    if (_full) return screen.leave();
    final Editor editor = EditorScope.of(context);
    if (!await screen.enter(widget.id)) editor.toasts.say('Full screen is not available here', tone: WorkTone.warning);
  }

  bool get _folds => widget.tools.isNotEmpty && _window!.width <= WorkSize.narrow;

  /// A narrow window, and a stage without a bar, have in the menu what stands
  /// in the bar otherwise.
  bool get _sidesInBar => widget.sides && widget.tools.isNotEmpty && !EditorScope.of(context).narrow;

  List<ArcaneMenuItem> get _menu => <ArcaneMenuItem>[
        if (_folds) MenuItemAction(label: 'Reset view', icon: ArcaneIcon.rotateCcw(size: IconSize.sm), onSelect: _stage.reset),
        if (widget.sides && !_sidesInBar)
          for (final StageSide each in StageSide.values) MenuItemRadio(label: each.label, group: 'side', value: each.name, selected: _stage.side == each, onChanged: (String _) => _stage.side = each),
        ...widget.menu,
        if (!_stage.bare && !widget.ownDay)
          MenuItemSubmenu(label: 'Time of day', children: <ArcaneMenuItem>[
            for (final StageDay each in StageDay.values) MenuItemRadio(label: each.label, group: 'day', value: each.name, selected: _stage.dayTime == each.ticks, onChanged: (String _) => _light(each)),
          ]),
      ];

  void _light(StageDay day) {
    day.choose(EditorScope.of(context));
    setState(() => _stage.dayTime = day.ticks);
  }

  List<Widget> _ends(BuildContext context) => <Widget>[
        if (!_folds) IconButton(icon: ArcaneIcon.rotateCcw(size: IconSize.sm), semanticLabel: 'Reset view', tooltip: 'Reset view (0)', size: ButtonSize.iconSm, onPressed: _stage.reset),
        if (_window!.fullScreen.isSupported)
          IconButton(
            icon: _full ? ArcaneIcon.minimize2(size: IconSize.sm) : ArcaneIcon.maximize2(size: IconSize.sm),
            semanticLabel: _full ? 'Leave full screen' : 'Full screen',
            tooltip: _full ? 'Leave full screen (Esc)' : 'Full screen',
            size: ButtonSize.iconSm,
            onPressed: () => unawaited(_fill()),
          ),
        if (_menu case final List<ArcaneMenuItem> menu when menu.isNotEmpty)
          ArcaneDropdownMenu(
            id: '${widget.id}-menu',
            trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'More for the view'),
            alignment: DropdownAlignment.right,
            items: menu,
          ),
        WorkTip(_words(context)),
      ];

  String _words(BuildContext context) {
    final int notes = _shown.$2.length;
    return <String>[if (widget.tip case final String tip when tip.isNotEmpty) tip, if (notes > 0) ..._shown.$2, stageControls(_window!, walks: widget.view.onWalk != null)].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final StageState state = _shown.$1;
    final bool draws = state == StageState.ready || state == StageState.loading;
    final int notes = _shown.$2.length;
    final bool bar = widget.tools.isNotEmpty, touch = StageFrame._touch(_window!);
    final Widget picture = StyledBox(styles: const <BoxStyle>[
      _picture
    ], children: <Widget>[
      Stage(widget.view, id: '${widget.id}-view'),
      if (state != StageState.ready) StageCover(_stage, state, still: widget.still),
      if (state == StageState.ready) ...widget.overlay,
      if (!bar && !touch && draws) StyledBox(styles: <BoxStyle>[_corner, BoxStyle(background: c.panel)], children: _ends(context)),
    ]);
    return StyledBox(id: widget.id, styles: <BoxStyle>[
      _frame,
      BoxStyle(background: c.editor),
    ], children: <Widget>[
      if (bar)
        WorkBar.header(
          label: 'View',
          start: <Widget>[
            ...widget.tools,
            if (_sidesInBar)
              WorkChoice<StageSide>(
                id: '${widget.id}-side',
                label: 'View from',
                options: <WorkOption<StageSide>>[for (final StageSide each in StageSide.values) WorkOption<StageSide>(each, each.label)],
                value: _stage.side,
                onChanged: (StageSide side) => _stage.side = side,
              ),
          ],
          end: _ends(context),
        ),
      widget.empty ?? picture,
      if (widget.empty == null && draws && (!bar && touch || widget.captions.isNotEmpty || notes > 0))
        StyledBox(styles: <BoxStyle>[
          _line,
          BoxStyle(border: BoxLines.only(top: BoxLine(1, c.divider)))
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _captions
          ], children: <Widget>[
            ...widget.captions,
            if (notes > 0) StageCaption(notes == 1 ? '1 part not drawn' : '$notes parts not drawn', tone: WorkTone.warning),
          ]),
          if (!bar && touch) ..._ends(context),
        ]),
      ?widget.controls,
    ]);
  }
}

/// A few words under a stage, with what can be done about them.
class StageCaption extends StatelessWidget {
  const StageCaption(this.text, {this.tone = WorkTone.neutral, this.act, super.key});

  final String text;
  final WorkTone tone;

  /// A button after the words: its label and what it does.
  final (String, VoidCallback)? act;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, columnGap: Length.px(6));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final Widget words = StyledBox.text(text, styles: <BoxStyle>[BoxStyle(color: tone == WorkTone.neutral ? c.muted : c.inkOf(tone))]);
    return switch (act) {
      null => words,
      (final String label, final VoidCallback onPressed) => StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[words, Button.outline(label: label, semanticLabel: '$text, ${label.toLowerCase()}', size: ButtonSize.sm, onPressed: onPressed)]),
    };
  }
}
