import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:block_stage/block_stage.dart' show StageHit;

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/group_merge.dart' show groupRefusedFields;
import '../../logic/npc/group_model.dart' show npcGroups;
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../logic/npc/npc_display.dart' show shownNumber;
import '../../logic/npc/npc_health.dart' show HitOutcome;
import '../../logic/npc/npc_ids.dart';
import '../../logic/npc/npc_ranges.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/terrain/terrain_access.dart' show TerrainFacts, TerrainLine, terrainLine;
import '../../mc/npc/npc_look.dart' show NpcPose;
import '../../mc/npc/npc_neighbours.dart' show NpcPlace;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_controls.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_frame.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../parts/stage/terrain_window.dart' show terrainRadii;
import '../../services/terrain/terrain_client.dart' show TerrainLivePosition;
import '../../services/terrain/terrain_link.dart';
import '../../state/live_session.dart';
import '../../state/workspace_route.dart' show TownRoute;
import '../npc/basics/basics_tab.dart' show placeIsOpen;
import '../test/opened.dart';
import '../town/town_list.dart';
import '../town/town_place.dart' show TownSpot;
import 'click_lines.dart';
import 'facing_handle.dart';
import 'nearby.dart';
import 'npc_figure.dart';
import 'npc_script.dart' show NpcScript;
import 'npc_subject.dart';
import 'range_handles.dart';
import 'script_play.dart';
import 'script_view.dart';

/// The NPCs of the workspace that a trait group belongs to, by name.
List<(String, String)> _wearers(Editor editor, String group) => <(String, String)>[
      for (final AnimusDocument each in editor.store.workspace?.documents ?? const <AnimusDocument>[])
        if (each.kind == DocumentKind.npc && npcGroups(asMap(each.json)).contains(group)) (each.id, editor.actions.nameOf(DocumentKind.npc, each.id)),
    ]..sort(((String, String) a, (String, String) b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));

/// The figure of an NPC or a trait group with the answers to a click under it.
class NpcPreview extends StatefulWidget {
  const NpcPreview(this.file, {super.key});

  final FileContext file;

  @override
  State<NpcPreview> createState() => _NpcPreviewState();
}

class _NpcPreviewState extends State<NpcPreview> {
  static const String _box = 'npc-preview', _frame = 'npc-stage';

  /// Lower than this the answers to a click fold away.
  static const double _low = 280;

  Editor? _editor;
  NpcFigure? _figure;
  List<VoidCallback> _stops = <VoidCallback>[];
  List<ClickLine> _clicks = const <ClickLine>[];
  bool _folds = false;

  /// Whether a click on it does something.
  bool _answers = false;

  /// The NPC that shows a trait group, and those that could.
  String? _wearer;
  List<(String, String)> _wearing = const <(String, String)>[];

  NpcPlace? _pressed;
  (double, double)? _pressedAt;
  Set<String> _asked = const <String>{};

  bool get _group => widget.file.kind == DocumentKind.group;
  StageController get _stage => _figure!.stage;

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    final int accent = WorkColors.of(context).accent.value;
    _figure?.accent = accent;
    if (identical(editor, _editor)) return;
    _leave();
    _editor = editor;
    _figure = NpcFigure(editor, _redraw, marksEdits: _group)..accent = accent;
    editor.store.addListener(_storeMoved);
    _stops = <VoidCallback>[() => editor.store.removeListener(_storeMoved)];
    // The box is on the page only once this is built.
    editor.window.afterBuild(() {
      if (mounted && identical(editor, _editor)) _watch(editor.window);
    });
    _look();
  }

  @override
  void didUpdateWidget(NpcPreview oldWidget) {
    if (oldWidget.file.key != widget.file.key) {
      _wearer = null;
      _pressed = null;
    }
    _look();
  }

  @override
  void dispose() => _leave();

  void _watch(PageWindow window) => _stops
    ..add(window.onSize(_box, () {
      final double height = window.areaOf(_box)?.height ?? _low;
      final bool folds = height > 0 && height < _low;
      if (mounted && folds != _folds) setState(() => _folds = folds);
    }))
    // The server is asked for the place of an NPC only while it is seen.
    ..add(window.watch(_box, (bool inSight) => _figure?.seen(inSight)));

  void _leave() {
    for (final VoidCallback stop in _stops) {
      stop();
    }
    _stops = <VoidCallback>[];
    _figure?.dispose();
    _figure = null;
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// Another file has changed, such as the skin, the rig or a behavior.
  void _storeMoved() {
    final List<ClickLine> clicks = _clicks;
    final List<(String, String)> wearing = _wearing;
    final bool drawn = _look();
    if (mounted && (drawn || !_same(clicks, _clicks) || !_same(wearing, _wearing))) setState(() {});
  }

  static bool _same<T>(List<T> a, List<T> b) => a.length == b.length && a.indexed.every(((int, T) each) => each.$2 == b[each.$1]);

  /// Shows what the file says now. True when the figure changed.
  bool _look() {
    final Editor editor = _editor!;
    // The workspace closes while its page is still there.
    if (editor.store.workspace == null) return false;
    final NpcSubject npc = _subject(editor);
    final bool moved = _figure!.show(npc);
    _clicks = clickLines(editor, npc.id, npc.json);
    _answers = _figure!.script.answers(npc);
    _ask(editor, npc);
    return moved;
  }

  NpcSubject _subject(Editor editor) {
    final FileContext file = widget.file;
    final JsonMap json = asMap(file.latest.document.json);
    final String? Function(String id) npcOf = NpcIds.of(editor.store).fileOf;
    if (!_group) return NpcSubject(file.id, json, editor.store.workspace, npcOf: npcOf);
    _wearing = _wearers(editor, file.id);
    if (!_wearing.any(((String, String) each) => each.$1 == _wearer)) _wearer = _wearing.firstOrNull?.$1;
    final String? wearer = _wearer;
    if (wearer != null) return NpcSubject(wearer, asMap(editor.store.document(DocumentKind.npc, wearer)?.json), editor.store.workspace, group: (file.id, json), npcOf: npcOf);
    // Nobody wears it yet, so a plain body does.
    return NpcSubject(file.id, <String, Object?>{
      'type': 'minecraft:player',
      'name': editor.actions.nameOf(DocumentKind.group, file.id),
      for (final MapEntry<String, Object?> each in asMap(json['values']).entries)
        if (!groupRefusedFields.contains(each.key)) each.key: each.value,
    }, editor.store.workspace);
  }

  /// Files that the server has and that are not read yet.
  void _ask(Editor editor, NpcSubject npc) {
    final LiveSession? session = editor.session;
    if (session == null) return;
    final List<DocumentRef> refs = <DocumentRef>[
      ...npc.missing,
      for (final Object? each in asList(npc.json['behaviors']))
        if (each is String && editor.store.document(DocumentKind.behavior, each) == null) DocumentRef(DocumentKind.behavior, each),
    ];
    final Set<String> keys = <String>{for (final DocumentRef each in refs) each.key};
    if (keys.isEmpty || keys.every(_asked.contains)) return;
    _asked = keys;
    unawaited(session.ensureLoaded(refs));
  }

  void _press(StagePoint point) {
    final NpcFigure figure = _figure!;
    final StageHit? thing = _stage.pick(point.x, point.y);
    final NpcPlace? hit = thing == null ? null : figure.near.placeOf(thing.key);
    if (hit == null && _pressed == null) {
      if (figure.isAt(point)) figure.click(attack: false);
      return;
    }
    setState(() {
      _pressed = hit;
      _pressedAt = (point.x, point.y);
    });
  }

  bool _point(StagePoint? point) {
    if (point == null) return false;
    final NpcFigure figure = _figure!;
    if (_answers && figure.isAt(point)) return true;
    final StageHit? thing = figure.entries == null ? null : _stage.pick(point.x, point.y);
    return thing != null && figure.near.placeOf(thing.key) != null;
  }

  void _hit(StagePoint point) {
    if (_figure!.isAt(point)) _figure!.click(attack: true);
  }

  bool _key(KeyPress press) {
    if (press.control || press.meta || press.alt || press.key != BoxKey.space && press.key != BoxKey.enter) return false;
    return _figure!.click(attack: false);
  }

  /// The player has closed the window, and the focus with it.
  void _close() {
    _figure!.script.close();
    _editor!.window.afterBuild(() {
      if (mounted) _editor!.window.focus('npc-script-play', scrolls: false);
    });
  }

  /// What this NPC and its server can show.
  List<ArcaneMenuItem> _menu(NpcFigure figure, bool failed) {
    final StageTerrain terrain = figure.terrain!;
    final bool paired = TerrainLink.client != null || TerrainLink.absence.isNotEmpty, near = figure.entries != null;
    final String? noTerrain = TerrainLink.client != null ? null : terrainLine(TerrainFacts(absence: TerrainLink.absence))?.line ?? 'The server shares no terrain';
    return <ArcaneMenuItem>[
      if (paired) MenuItemCheckbox(label: 'Terrain', checked: noTerrain == null && terrain.on, disabled: noTerrain != null, description: noTerrain, onChanged: figure.setTerrain),
      if (figure.npc!.route != null) MenuItemCheckbox(label: 'Route', checked: figure.layers.route, onChanged: figure.setRoute),
      if (near) MenuItemCheckbox(label: 'Nearby', checked: figure.layers.nearby, onChanged: figure.setNearby),
      if ((noTerrain == null && terrain.on) || (near && figure.layers.nearby))
        MenuItemSubmenu(label: 'Radius', children: <ArcaneMenuItem>[
          for (final int each in terrainRadii) MenuItemRadio(label: '$each blocks', group: 'distance', value: '$each', selected: figure.layers.radius == each, onChanged: (String _) => figure.setRadius(each)),
        ]),
      if (!_group && townSpots(_editor!).any((TownSpot each) => each.id == figure.npc!.id))
        MenuItemAction(
          label: 'Open in town',
          icon: ArcaneIcon.castle(size: IconSize.sm),
          onSelect: () => _editor!.go(TownRoute(_editor!.store.workspace!.id, at: figure.npc!.id)),
        ),
      MenuItemCheckbox(label: 'Player beside', checked: figure.beside, onChanged: figure.setBeside),
      MenuItemCheckbox(label: 'Hit box', checked: figure.layers.hitBox, onChanged: figure.setHitBox),
      if (npcRanges(figure.npc!.json).isNotEmpty) MenuItemCheckbox(label: 'Range', checked: figure.layers.ranges, onChanged: figure.setRanges),
      if (failed) ...<ArcaneMenuItem>[
        const MenuItemSeparator(),
        MenuItemAction(label: 'Retry terrain', icon: ArcaneIcon.refreshCw(size: IconSize.sm), onSelect: terrain.retry),
      ],
    ];
  }

  List<Widget> _captions(NpcFigure figure, TerrainLine? terrain, bool failed) => <Widget>[
        if (terrain?.line case final String line)
          StageCaption(line, tone: failed ? WorkTone.warning : WorkTone.neutral, act: failed ? ('Retry', figure.terrain!.retry) : null),
        if (figure.layers.nearby && figure.near.near.total > 0) NearbyList(figure.near.near),
        if (figure.npc!.look.scale != 1 && figure.picture!.height > 0) StageCaption('${shownNumber(figure.picture!.height, digits: 2)} blocks'),
        if (_group && _wearing.isEmpty) const StageCaption('Sample body'),
        if (figure.npc!.look.pose == NpcPose.sleeping) const StageCaption('Sleeps'),
        if (figure.npc!.look.armorStand?.invisible ?? false) const StageCaption('Invisible'),
        if (figure.npc!.rides case final String rides) StageCaption('Rides $rides'),
        if (figure.skin.failed(figure.npc!)) StageCaption('Skin did not load', tone: WorkTone.warning, act: ('Retry', () => figure.skin.retry(figure.npc!))),
        if (!figure.picture!.presentable) const StageCaption('Not shown in game', tone: WorkTone.warning),
        if (figure.backToIdle) const StageCaption('Back to idle'),
        if (figure.script.now case final NpcScript script) ...<Widget>[
          if (script.hit == HitOutcome.dies)
            StageCaption(switch (figure.script.returnsAfter) { final int ticks => 'Returns after ${shownNumber(ticks / 20, digits: 1)} s', null => 'Does not return' }),
          if (windowOf(_editor!, figure.script) case (kind: final DocumentKind kind, id: final String id, event: _, json: null))
            StageCaption('${_editor!.actions.nameOf(kind, id)} is not here', tone: WorkTone.warning),
        ],
      ];

  String _tip(NpcFigure figure, TerrainLine? terrain) {
    final NpcSubject npc = figure.npc!;
    final TerrainLivePosition? live = figure.live;
    return <String>[
      ?terrain?.detail,
      if (figure.layers.nearby && figure.near.near.capped) 'Only the ${figure.near.near.shown.length} nearest are drawn.',
      if (!figure.picture!.presentable) 'No server shows ${npc.look.type.isEmpty ? 'an NPC without a body' : 'the body ${bodyLabel(npc.look.type)}'}.',
      if (npc.look.isPlayer) 'Skin: ${figure.skin.words(npc)}.',
      if (live != null) 'Now at ${live.x.floor()}, ${live.y.floor()}, ${live.z.floor()} in ${live.world}.',
      ...figure.picture!.notes,
    ].join(' ');
  }

  /// "idle, walk" for one that the rig names so, else the end of its id.
  static String _animationName(NpcSubject npc, String id) {
    final List<String> names = <String>[
      for (final MapEntry<String, Object?> each in asMap(asMap(npc.rig?.json)['animations']).entries)
        if (each.value == id) each.key,
    ];
    return names.isEmpty ? id.substring(id.lastIndexOf(RegExp('[:/]')) + 1) : names.join(', ');
  }

  Widget? _controls(NpcFigure figure) {
    final NpcSubject npc = figure.npc!;
    final List<Widget> rows = <Widget>[
      if (_group && _wearing.isNotEmpty)
        StageControl(
          'Shown on',
          control: ChoiceField<String>(
            label: 'Shown on',
            beside: false,
            options: <Pick<String>>[for (final (String id, String name) in _wearing) Pick<String>(id, name, words: <String>[id])],
            value: _wearer,
            onChanged: (String id) => setState(() {
              _wearer = id;
              _look();
            }),
          ),
        ),
      if (npc.rig != null)
        StageControl(
          'Animation',
          control: ChoiceField<String>(
            label: 'Animation',
            beside: false,
            options: <Pick<String>>[
              const Pick<String>('', 'Rest pose'),
              for (final AnimusDocument each in npc.animations) Pick<String>(each.id, _animationName(npc, each.id), words: <String>[each.id]),
            ],
            value: figure.animation ?? '',
            onChanged: (String id) => figure.pick(id.isEmpty ? null : id),
          ),
        ),
      if (figure.script.now?.shows ?? false)
        ScriptRow(figure.script, phone: widget.file.phone)
      else if (figure.clip != null)
        PlayRow(figure.player, id: 'npc-play'),
    ];
    return rows.isEmpty ? null : StageControls(rows);
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero, overflowY: BoxOverflow.auto);
  static const BoxStyle _most = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.percent(60), minHeight: Length.px(288), shrink: 0);

  @override
  Widget build(BuildContext context) {
    final NpcFigure figure = _figure!;
    final NpcSubject? npc = figure.npc;
    if (npc == null || figure.picture == null) return const StyledBox(id: _box, styles: <BoxStyle>[_column]);
    final StageTerrain terrain = figure.terrain!;
    final TerrainLine? line = terrain.line();
    final bool failed = line?.line == 'Terrain did not load';
    final String name = widget.file.editor.actions.nameOf(DocumentKind.npc, npc.id);
    final (double, double)? at = _pressedAt;
    final ScriptPlay script = figure.script;
    Widget frame(ScriptWindow? window) => StageFrame(
      id: _frame,
      view: StageView(_stage, label: 'Preview of ${name.isEmpty ? 'the trait group' : name}', onPick: _press, onSecond: _hit, onPoint: _point, onKey: _key),
      menu: _menu(figure, failed),
      captions: _captions(figure, line, failed),
      tip: _tip(figure, line),
      still: Face(skin: npc.look.skin, body: npc.look.type, uuid: npc.uuid, size: 96, label: name),
      overlay: <Widget>[
        if (script.now != null || npc.json['bossBar'] != null) ScriptHud(script, npc),
        if (!_group && npc.mount == null)
          Watch<bool>(
            read: (Editor _) => placeIsOpen(widget.file),
            also: (widget.file, npc),
            builder: (BuildContext context, Editor editor, bool open) {
              figure.handle = open;
              return open ? FacingHandle(widget.file, figure) : const StyledBox();
            },
          ),
        Watch<String>(
          read: (Editor _) => widget.file.state.focused ?? '',
          also: (widget.file, npc, figure.layers.ranges),
          builder: (BuildContext context, Editor editor, String focused) {
            figure.ranges = <NpcRange>[
              for (final NpcRange each in npcRanges(npc.json))
                if (figure.layers.ranges || focused.endsWith(each.path.substring(1))) each,
            ];
            return figure.ranges.isEmpty ? const StyledBox() : RangeHandles(widget.file, figure);
          },
        ),
        if (_pressed case final NpcPlace pressed when at != null)
          NearbyCard(pressed, x: at.$1, y: at.$2, width: _stage.widthPx, height: _stage.heightPx, onClose: () => setState(() => _pressed = null)),
        if (window case (:final DocumentKind kind, :final String id, json: final JsonMap json, event: final StageEvent event))
          OpenedWindow(kind, id, json, npc: npc.json, name: 'npc-window', height: _stage.heightPx, focuses: true, onClosed: _close, key: ValueKey<StageEvent>(event)),
      ],
      controls: _controls(figure),
    );
    // A window can open while the time runs.
    final Widget stage = StyledBox(
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        AtTick<Object>(
          script.clock,
          read: (Playback _) => script.open ?? const Object(),
          builder: (BuildContext context, Object _) => switch (windowOf(_editor!, script)) {
            (kind: DocumentKind.menu, :final String id, json: final JsonMap json, :final StageEvent event) => OpenedMenu(id, json, name: 'npc-menu', onClosed: _close, key: ValueKey<StageEvent>(event)),
            final ScriptWindow? window => frame(window),
          },
        ),
      ],
    );
    final Widget clicks = ClickLines(_clicks, folds: _folds);
    return widget.file.phone
        ? StyledBox(id: _box, styles: const <BoxStyle>[
            _page
          ], children: <Widget>[
            StyledBox(styles: const <BoxStyle>[_most], children: <Widget>[stage]),
            clicks,
          ])
        : StyledBox(id: _box, styles: const <BoxStyle>[_column], children: <Widget>[stage, clicks]);
  }
}
