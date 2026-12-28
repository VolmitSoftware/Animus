import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../host/slots.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/route_run.dart' show BlockedLeg;
import '../../logic/npc/route_model.dart';
import '../../logic/plural.dart';
import '../../logic/terrain/terrain_access.dart' show TerrainLine;
import '../../logic/terrain/terrain_volume.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_frame.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../parts/stage/terrain_window.dart' show terrainRadii;
import '../preview/npc_subject.dart';
import 'route_scene.dart';
import 'route_walk.dart';
import 'route_work.dart';

/// The route in three dimensions, over the blocks around it, with the one who
/// walks it.
class RouteStage extends StatelessWidget {
  const RouteStage(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(RouteSpot?, RouteWalker, NpcSubject)>(
    read: (Editor editor) => (RouteWork.of(file).picked(asMap(file.at(r'$'))), walkerOf(file), RouteWork.of(file).walk.walkerIn(file)),
    also: file,
    builder: (BuildContext context, Editor editor, (RouteSpot?, RouteWalker, NpcSubject) now) {
      RouteWork.of(file).walk.follow(file);
      return _Stage(file, now.$1, now.$2);
    },
  );
}

class _Stage extends StatefulWidget {
  const _Stage(this.file, this.picked, this.walker);

  final FileContext file;
  final RouteSpot? picked;
  final RouteWalker walker;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  late final RouteWalk _walk = RouteWork.of(widget.file).walk;
  late final RouteScene _scene = RouteScene(widget.file.editor, _walk, landed: _landed);
  TerrainVolume? _reported;

  /// Whether the pointer holds the picked point.
  bool _holds = false;

  RouteWork get _work => RouteWork.of(widget.file);
  JsonMap get _route => asMap(widget.file.at(r'$'));
  StageTerrain get _terrain => _scene.terrain;

  @override
  void initState() => _walk.enter();

  @override
  void didChangeDependencies() => _show();

  @override
  void didUpdateWidget(_Stage oldWidget) => _show();

  @override
  void dispose() {
    _walk.leave();
    _scene.dispose();
    _work.terrain?.volume = null;
  }

  /// The blocks that came also tell the map where a point can stand, and the
  /// walker which way it can go.
  void _landed() {
    if (!mounted) return;
    final Editor editor = widget.file.editor;
    editor.window.afterBuild(() {
      if (!mounted) return;
      if (!_terrain.loading) _walk.land = _terrain.voxels;
      final TerrainVolume? volume = _terrain.result?.volume;
      if (identical(volume, _reported)) return;
      _reported = volume;
      editor.view.change(() => _work.terrain?.volume = volume);
    });
    setState(_show);
  }

  void _show() {
    final WorkColors c = WorkColors.of(context);
    final RouteSpec spec = RouteSpec(_route);
    _scene.show(
      _route,
      widget.walker,
      picked: switch (widget.picked) {
        ('guides', final int index) => spec.points.length + index,
        (_, final int index) => index,
        null => null,
      },
      colours: (accent: c.accent.value, problem: c.problem.value),
    );
  }

  void _pick(StagePoint point) {
    if (_walk.stops && _scene.onWalker(point)) return _walk.press();
    if (_scene.spotAt(point) case final RouteSpot spot) _work.press(spot, RouteSpec(_route));
  }

  bool _press(StagePoint point) {
    final RouteSpot? spot = _scene.spotAt(point);
    if (spot == null || spot != widget.picked) return false;
    _scene.grab(spot, point);
    return _holds = true;
  }

  void _release(StagePoint? point) {
    if (!_holds) return;
    _holds = false;
    if (_scene.drop(keeps: point != null) case (final RouteSpot spot, final double x, final double z)) RouteEdits(widget.file).put(spot, x, z);
  }

  bool _key(KeyPress press) => press.key == BoxKey.space && _walk.goes && _walk.playback.key(press, PageWindow.of(context));

  @override
  Widget build(BuildContext context) => AtTick<int>(_walk.playback, read: (Playback _) => _walk.revision, builder: (BuildContext context, int _) => _frame());

  Widget _frame() {
    final int points = RouteSpec(_route).placed.length;
    final TerrainLine? terrain = _terrain.line(near: 'this route');
    final List<BlockedLeg> blocked = _walk.blocked;
    return StageFrame(
      id: 'route-3d',
      view: StageView(
        _scene.stage,
        label: 'Route in 3D',
        onPick: _pick,
        onPoint: (StagePoint? point) => point != null && (_scene.spotAt(point) != null || _walk.stops && _scene.onWalker(point)),
        onPress: _press,
        onDrag: _scene.drag,
        onRelease: _release,
        onKey: _key,
      ),
      tools: <Widget>[
        WorkToolButton(
          WorkTool(
            'Follow',
            id: 'route-follow',
            icon: ArcaneIcon.video,
            words: true,
            pressed: _scene.view.follows,
            onPressed: () => setState(() => _scene.view.follows = !_scene.view.follows),
          ),
        ),
      ],
      menu: <ArcaneMenuItem>[
        if (_terrain.available) ...<ArcaneMenuItem>[
          MenuItemCheckbox(label: 'Terrain', checked: _terrain.on, onChanged: (bool on) => _terrain.toggle(on)),
          if (_terrain.on)
            MenuItemSubmenu(
              label: 'Radius',
              children: <ArcaneMenuItem>[
                for (final int radius in terrainRadii)
                  MenuItemCheckbox(label: '$radius blocks', checked: _terrain.radius == radius, onChanged: (bool _) => _terrain.setRadius(radius)),
              ],
            ),
        ],
      ],
      tip: terrain?.detail,
      captions: <Widget>[
        StageCaption(countOf(points, 'point')),
        for (final BlockedLeg each in blocked.take(_most))
          StageCaption(each.missing == null ? 'No way to ${_walk.nameOf(each.arrival)}' : 'No recording "${each.missing}"', tone: WorkTone.problem),
        if (blocked.length > _most) StageCaption('${blocked.length - _most} more without a way', tone: WorkTone.problem),
        if (terrain?.line case final String line) StageCaption(line),
        if (terrain?.line == 'Terrain did not load') Button.ghost(label: 'Retry terrain', size: ButtonSize.sm, onPressed: _terrain.retry),
      ],
      empty: points == 0 && !_walk.goes ? const WorkEmpty(title: 'No points yet') : null,
      controls: _walk.goes ? PlayRow(_walk.playback, id: 'route-3d-walk') : null,
    );
  }

  static const int _most = 2;
}
