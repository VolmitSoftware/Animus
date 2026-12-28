import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart' show NewFile;
import '../../frame/same.dart';
import '../../host/slots.dart';
import '../../logic/terrain/terrain_access.dart' show TerrainLine;
import '../../model/document_kind.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../parts/form/choice_field.dart';
import '../../parts/game_text.dart';
import '../../parts/gui/hud_view.dart';
import '../../parts/gui/tried_window.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_frame.dart';
import '../start/examples.dart';
import '../test/opened.dart';
import 'seen_as.dart';
import 'town.dart';
import 'town_dock.dart';
import 'town_player.dart';
import 'town_run.dart';
import 'town_talk.dart';

/// Every NPC of the workspace in one place, and the player among them. On a
/// phone the pages of the dock are tabs over it.
class TownScreen extends StatefulWidget {
  const TownScreen({this.at, super.key});

  /// The NPC that the player stands before when the page opens.
  final String? at;

  static const String id = 'town-stage';

  @override
  State<TownScreen> createState() => _TownScreenState();
}

class _TownScreenState extends State<TownScreen> {
  Editor? _editor;
  Town? _town;
  VoidCallback? _stop;
  String? _at;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (!identical(editor, _editor)) {
      _stop?.call();
      _editor = editor;
      _stop = editor.window.onKey(_key);
    }
    _follow();
  }

  /// The town of the workspace that is open now.
  void _follow() {
    final Editor editor = _editor!;
    final Town? next = Town.of(editor);
    if (!identical(next, _town)) {
      _town?.leave();
      _town = next;
      _at = null;
      editor.window.afterBuild(() {
        if (!mounted || next == null || !identical(next, _town)) return;
        next.enter();
        if (!editor.phone) _looks(editor);
      });
    }
    if (widget.at case final String at when at != _at && next?.run != null && next!.here) {
      _at = at;
      editor.window.afterBuild(() => next.visit(at));
    }
  }

  @override
  void didUpdateWidget(TownScreen oldWidget) => _follow();

  @override
  void dispose() {
    _stop?.call();
    _town?.leave();
  }

  static const Set<String> _steps = <String>{'w', 'a', 's', 'd'};
  static const Set<BoxKey> _ways = <BoxKey>{BoxKey.arrowUp, BoxKey.arrowDown, BoxKey.arrowLeft, BoxKey.arrowRight, BoxKey.space};

  /// Keys that nothing else on the page has used. Those that walk are heard
  /// where the stage is drawn, and mean nothing else here.
  bool _key(KeyPress press) {
    final Town? town = _town;
    if (town == null || press.typing || press.covered || press.control || press.meta || press.alt) return false;
    if (press.key == BoxKey.enter) {
      town.pressAhead();
      return true;
    }
    if (int.tryParse(press.character ?? '') case final int digit) return town.answersAt(digit);
    return _steps.contains(press.character?.toLowerCase()) || _ways.contains(press.key);
  }

  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<Object>(
    read: (Editor editor) {
      _follow();
      final Town? town = _town;
      final TownRun? run = town?.run;
      return (
        town: town,
        here: town?.here,
        run: run,
        waits: town?.waits,
        tab: town?.tab,
        phone: editor.phone,
        window: run?.window,
        stamp: run?.stamp,
        menu: run?.menu,
        name: town?.name,
        worlds: Same(<Object?>[...?run?.plan.worlds, run?.world]),
        storm: run?.storm,
        problems: town == null ? 0 : problemsOf(editor, town),
      );
    },
    also: widget.at,
    builder: (BuildContext context, Editor editor, Object _) {
      final Town? town = _town;
      final TownRun? run = town?.run;
      if (town == null || !town.here) return const StyledBox(styles: <BoxStyle>[_page]);
      if (run == null) return town.waits ? const WorkLoading('Loading NPCs') : _nobody(editor);
      if (!editor.phone) return _stage(editor, town, run);
      return StyledBox(
        styles: const <BoxStyle>[_page],
        children: <Widget>[
          WorkBar.header(label: 'Town', middle: townTabs(editor, town, TownTab.values)),
          WorkTabPanel(
            tabs: 'town',
            label: town.tab.label,
            child: WorkFade(show: town.tab, fills: true, child: town.tab == TownTab.town ? _stage(editor, town, run) : TownPane(town, town.tab)),
          ),
        ],
      );
    },
  );

  Widget _nobody(Editor editor) => WorkEmpty(
    title: editor.store.library(DocumentKind.npc).isEmpty ? 'No NPCs yet' : 'No spawned NPCs',
    icon: ArcaneIcon.users,
    actions: <Widget>[
      Button.primary(
        label: 'New NPC',
        size: ButtonSize.sm,
        onPressed: () => editor.actions.newFile(const NewFile(kind: DocumentKind.npc)),
      ),
      Button.outline(label: 'Open the examples', size: ButtonSize.sm, onPressed: () => unawaited(openExamples(editor))),
    ],
  );

  static const BoxStyle _figures = BoxStyle(tabularFigures: true, whiteSpace: WhiteSpace.nowrap, shrink: 0);

  /// The hour of the day as a clock has it: the game begins it at six.
  static String _hour(int minutes) => '${'${minutes ~/ 60}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';

  List<Widget> _bar(Editor editor, Town town, TownRun run) => <Widget>[
    PlayRow(town.clock, id: 'town'),
    AtTick<int>(
      town.clock,
      read: (Playback _) => ((run.time + TownRun.morning) % TownRun.day * 60 / 1000).floor(),
      builder: (BuildContext context, int minutes) => StyledBox.text(_hour(minutes), title: 'Time of day', styles: const <BoxStyle>[_figures]),
    ),
    if (run.plan.worlds.length > 1)
      ChoiceField<String>(
        id: 'town-world',
        label: 'World',
        beside: false,
        options: <Pick<String>>[for (final String each in run.plan.worlds) Pick<String>(each, each)],
        value: run.world,
        onChanged: (String next) => town.world = next,
      ),
    SeenAs(town),
  ];

  Widget _stage(Editor editor, Town town, TownRun run) {
    if (run.menu case (:final String id, :final Map<String, Object?> json)) {
      return OpenedMenu(id, json, name: 'town-menu', onClosed: () => _closes(editor, town), key: ValueKey<Object>(json));
    }
    final TerrainLine? terrain = town.view.terrain.line(near: 'the town');
    return StageFrame(
      id: TownScreen.id,
      ownDay: true,
      view: StageView(
        town.view.stage,
        label: 'Town',
        onPick: town.press,
        onSecond: (StagePoint point) => town.press(point, attack: true),
        onPoint: town.points,
        onWalk: town.walks,
        walksIn: TownScreen.id,
      ),
      tools: _bar(editor, town, run),
      menu: <ArcaneMenuItem>[
        if (run.mindsWeather) MenuItemCheckbox(label: 'Storm', checked: run.storm, onChanged: (bool on) => town.does((TownRun run) => run.storm = on)),
      ],
      captions: <Widget>[if (terrain?.line case final String line) StageCaption(line)],
      tip: terrain?.detail,
      overlay: <Widget>[
        HudView(events: () => run.events, clock: town.clock, player: TownPlayer.uuid),
        TownTalk(town, run),
        if (town.name case final String name) _Named(name),
        if (run.window case final window?)
          OverWindow(
            id: 'town-window',
            visit: window,
            press: (void Function() work) {
              town.uses(work);
              if (run.window == null) _closes(editor, town);
            },
            height: town.view.stage.heightPx,
            key: ValueKey<Object>(window),
          ),
      ],
    );
  }

  /// A window is gone, and the focus with it.
  void _closes(Editor editor, Town town) {
    town.closes();
    _looks(editor);
  }

  /// The keys walk from here on.
  void _looks(Editor editor) => editor.window.afterBuild(() {
    if (mounted) editor.window.focus('${TownScreen.id}-view', scrolls: false);
  });
}

/// Who was pressed, for a moment.
class _Named extends StatelessWidget {
  const _Named(this.name);

  final String name;

  static const BoxStyle _line = BoxStyle(
    position: BoxPosition.absolute,
    left: Length.zero,
    right: Length.zero,
    bottom: Length.px(8),
    display: BoxDisplay.flex,
    justify: BoxAlign.center,
    catchesPointer: false,
    layer: 2,
  );

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[GameText(name, sample: false, oneLine: true)]);
}
