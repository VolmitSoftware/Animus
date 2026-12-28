import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_facts.dart' show samplePlayerUuid;
import '../../logic/offline/stage_event.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/gui/hud_view.dart';
import '../../parts/gui/tried_window.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_frame.dart';
import '../preview/npc_subject.dart';
import 'opened.dart';
import 'test_plan.dart';
import 'test_play.dart';
import 'test_run.dart';
import 'test_stage.dart';

/// The NPC of a test on its stage with what the player sees over it: what is
/// said, titles and bars, and the windows and menus that open. The time line
/// stands under it.
class TestStageView extends StatefulWidget {
  const TestStageView(this.run, this.play, {required this.label, required this.who, required this.onClick, required this.onClosed, this.circle, super.key});

  final TestRun run;
  final TestPlay play;
  final String label;

  /// Says who stands there. It keeps the buttons of the view out of the
  /// picture, where the game has its boss bars.
  final Widget who;

  /// The player clicks the NPC. Null when no trigger waits for that.
  final VoidCallback? onClick;

  /// The player has closed a window, and the focus with it.
  final VoidCallback onClosed;

  /// How near somebody comes to start it.
  final double? circle;

  static const String id = 'test-stage';

  @override
  State<TestStageView> createState() => _TestStageViewState();
}

class _TestStageViewState extends State<TestStageView> {
  TestStage? _stage;

  TestRun get _run => widget.run;

  @override
  void didChangeDependencies() {
    if (_stage != null) return;
    _stage = TestStage(EditorScope.of(context), _run)..show(widget.play);
    _follow();
  }

  Playback? _followed;

  /// Another clock takes the place of the last one when the test is random.
  void _follow() {
    if (identical(_followed, _run.clock)) return;
    _followed?.removeListener(_stage!.stage.touch);
    _followed = _run.clock..addListener(_stage!.stage.touch);
  }

  @override
  void didUpdateWidget(TestStageView oldWidget) {
    if (!identical(oldWidget.run, _run)) {
      _leave();
      _stage = TestStage(EditorScope.of(context), _run);
    }
    _follow();
    _stage!.show(widget.play);
  }

  void _leave() {
    _followed?.removeListener(_stage!.stage.touch);
    _followed = null;
    _stage!.dispose();
  }

  @override
  void dispose() => _leave();

  ({int run, int at, StageEvent event})? get _opened {
    final ({int run, int at, StageEvent event})? opened = widget.play.session == null ? null : openedAt(widget.play.session!, _run.tick);
    return opened == null || _run.closed.contains(TestRun.openKey(opened)) ? null : opened;
  }

  void _close() {
    if (_opened case final ({int run, int at, StageEvent event}) opened) _run.closed.add(TestRun.openKey(opened));
    if (!mounted) return;
    setState(() {});
    widget.onClosed();
  }

  static DocumentKind? _kindOf(StageEvent event) => switch (event.values['kind']) {
    'shop' => DocumentKind.shop,
    'menu' => DocumentKind.menu,
    'inventory' => DocumentKind.inventory,
    _ => null,
  };

  static const double _phone = 200, _wide = 260, _tallest = 400, _share = .36, _row = 40, _touchRow = 52, _bar = 48;

  /// A window on a phone, whose slots are for a finger.
  static const double _phoneShare = .55, _tallestWindow = 456;

  /// The picture is as high for each test, and its rows stand below it.
  double _height(Editor editor, {required bool plays, required bool window}) {
    final double page = editor.window.height;
    final double picture = !editor.phone ? (page * _share).clamp(_wide, _tallest) : (window ? (page * _phoneShare).clamp(_phone, _tallestWindow) : _phone);
    return picture + (editor.phone ? _bar : WorkSize.header) + (!plays ? 0 : (editor.phone ? _touchRow : _row));
  }

  @override
  Widget build(BuildContext context) => AtTick<String>(
    _run.clock,
    read: (Playback _) => _opened == null ? '' : TestRun.openKey(_opened!),
    builder: (BuildContext context, String _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    _stage!
      ..accent = WorkColors.of(context).accent.value
      ..circle = widget.circle;
    final ({int run, int at, StageEvent event})? opened = _opened;
    final StageEvent? event = opened?.event;
    final DocumentKind? kind = event == null ? null : _kindOf(event);
    final String id = '${event?.values['id']}';
    final JsonMap? json = kind == null ? null : windowsOf(editor)(kind, id);
    final Key? key = opened == null ? null : ValueKey<String>('${TestRun.openKey(opened)} ${identityHashCode(json)}');
    final bool plays = widget.play.length > 0;
    return StyledBox(
      styles: <BoxStyle>[
        const BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0, minWidth: Length.zero),
        BoxStyle(height: Length.px(_height(editor, plays: plays, window: json != null && kind != DocumentKind.menu))),
      ],
      children: <Widget>[
        if (kind == DocumentKind.menu && json != null)
          OpenedMenu(id, json, name: 'test-menu', onClosed: _close, key: key)
        else
          StageFrame(
            id: TestStageView.id,
            view: StageView(
              _stage!.stage,
              label: widget.label,
              onPick: widget.onClick == null ? null : (StagePoint point) => _stage!.isAt(point) ? widget.onClick!() : null,
              onPoint: widget.onClick == null ? null : (StagePoint? point) => point != null && _stage!.isAt(point),
            ),
            tools: <Widget>[widget.who],
            still: switch (widget.play.subject) {
              null => null,
              final NpcSubject npc => Face(skin: npc.look.skin, body: npc.look.type, uuid: npc.uuid, size: 96),
            },
            captions: <Widget>[
              if (kind != null && json == null) StageCaption('${editor.actions.nameOf(kind, id)} is not here', tone: WorkTone.warning),
              if (_stage!.notes case final List<String> notes when notes.isNotEmpty) StageCaption(notes.length == 1 ? notes.single : '${notes.length} notes'),
            ],
            overlay: <Widget>[
              HudView(events: () => widget.play.events, clock: _run.clock, player: samplePlayerUuid),
              if (json != null) OpenedWindow(kind!, id, json, npc: widget.play.subject?.json ?? const <String, Object?>{}, name: 'test-window', height: _stage!.stage.heightPx, focuses: _run.clock.playing, onClosed: _close, key: key),
            ],
          ),
        // A menu brings its own clock.
        if (plays && !(kind == DocumentKind.menu && json != null)) PlayRow(_run.clock, id: 'test-clock'),
      ],
    );
  }
}
