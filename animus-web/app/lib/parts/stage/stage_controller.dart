import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide StageFrame;
import 'package:block_stage/block_stage.dart' as drawn show StageFrame;

import '../../host/pixels.dart';
import '../../logic/motion/place.dart' show wrapDegrees;
import '../../mc/npc/figure_drawing.dart' show UndrawnItem;
import '../../mc/scene/figure_models.dart';
import '../../mc/scene/side_grid.dart';
import '../../mc/scene/subject_points.dart';
import '../../services/figure_models.dart';
import '../../services/model_pack.dart';

export '../../mc/scene/side_grid.dart' show StageSide;

/// Pixels of drag one arrow key press stands for.
const double stageKeyStepPx = 24;

/// Degrees a pixel of drag turns the view, and tips it.
const double _turnPx = 0.32, _tipPx = 0.24;

/// The same for the eyes of somebody who walks.
const double _lookPx = 0.25;

/// How far from the middle of the scene the view may move.
const Bounds3 _around = Bounds3(Vector3(-32, -32, -32), Vector3(32, 32, 32));

/// A box on the stage in pixels: left, top, width, height.
typedef StageBox = (double, double, double, double);

/// Why nothing can be drawn.
enum StageFault {
  /// The browser has no WebGL2, or it is turned off.
  noWebGl,

  /// The browser took the view away, as when the graphics card starts anew.
  lost,
}

/// The page around a stage: it paints when something changed.
abstract interface class StageHost {
  void touch();

  /// Whether every texture of [things] is here.
  bool ready(Iterable<StageThing> things);
}

/// What the stage shows and from where: the things on it, the view, the size
/// it was measured at, and what the last picture left out.
final class StageController {
  StageController({this.models, this.pictures, this.fieldOfView = 40});

  /// The models and textures of the game.
  final ModelPack? models;

  /// Pictures that are not in [models], by the texture a thing names: skins,
  /// and the textures of a rig.
  final Pixels? Function(String id)? pictures;

  final double fieldOfView;

  /// The canvas, while the stage is on a page.
  StageHost? host;

  // What stands on it.

  Stage _stage = Stage();
  ModelPackData? _pack;
  final StageClock clock = StageClock();

  /// Puts things where they are at a moment, before each picture. True while
  /// they go on moving.
  bool Function(double ticks)? moment;

  /// The stage for the painter. It is another one once the letters of the game
  /// are there.
  Stage get stage {
    final ModelPackData? pack = models?.data;
    if (!identical(pack, _pack)) {
      _pack = pack;
      final Stage next = pack == null ? Stage() : Stage(font: pack.font, particles: pack.particles);
      _stage.things.forEach(next.put);
      _stage = next;
    }
    _stage
      ..sky = _bare ? null : _sky.copyWith(viewDistance: math.max(_sky.viewDistance, rig.distance * 3))
      ..ground = _bare ? null : _land ?? figures?.grass;
    return _stage;
  }

  /// Meshes of the items, blocks and layers of the game, once they are there.
  FigureModels? get figures => figureModelsOf(models);

  StageSky _sky = const StageSky(dayTime: 6000);

  double get dayTime => _sky.dayTime;

  set dayTime(double value) {
    if (value == _sky.dayTime) return;
    _sky = _sky.copyWith(dayTime: value);
    touch();
  }

  Ground? _land;

  /// Blocks of a server in place of the grass.
  Ground? get land => _land;

  set land(Ground? value) {
    if (identical(value, _land)) return;
    _land = value;
    _level();
    touch();
  }

  bool _bare = false;

  /// Neither sky nor ground, for what is no place, such as a window.
  bool get bare => _bare;

  set bare(bool value) {
    if (value == _bare) return;
    _bare = value;
    _level();
    touch();
  }

  void _level() => rig.floor = _bare || _land != null || _side != null ? null : 0.1;

  final Map<String, List<UndrawnItem>> _undrawn = <String, List<UndrawnItem>>{};

  /// Items without a model on the stage.
  Iterable<UndrawnItem> get undrawn => _undrawn.values.expand((List<UndrawnItem> each) => each);

  /// Things that wait for their textures, by the group they will replace.
  final Map<String, List<StageThing>> _waiting = <String, List<StageThing>>{};

  static bool _of(String group, String key) => key.startsWith(group) && (key.length == group.length || key[group.length] == '/');

  /// Shows [things] in place of those called [group] or `group/…`. The old
  /// ones stay until the textures of the new ones are here. Nobody is told, so
  /// this may happen while the page is built.
  void stand(String group, Iterable<StageThing> things, {Iterable<UndrawnItem> undrawn = const <UndrawnItem>[]}) {
    final List<StageThing> next = things.toList();
    _undrawn[group] = undrawn.toList();
    final bool shows = stage.things.any((StageThing each) => _of(group, each.key));
    if (shows && next.isNotEmpty && !(host?.ready(next) ?? true)) {
      _waiting[group] = next;
    } else {
      _waiting.remove(group);
      _put(group, next);
      if (_waiting.isEmpty) _go();
    }
    _content = true;
    host?.touch();
  }

  void _put(String group, List<StageThing> next) {
    final Set<String> keys = <String>{for (final StageThing each in next) each.key};
    for (final String old in <String>[for (final StageThing each in _stage.things) if (_of(group, each.key) && !keys.contains(each.key)) each.key]) {
      _stage.remove(old);
    }
    next.forEach(_stage.put);
  }

  bool get waits => _waiting.isNotEmpty;

  /// Shows what waited, once its textures are here or [anyway].
  void settle({bool anyway = false}) {
    if (_waiting.isEmpty) return;
    final Stage on = stage;
    for (final MapEntry<String, List<StageThing>> each in _waiting.entries.toList()) {
      if (!anyway && !(host?.ready(each.value) ?? true)) continue;
      _waiting.remove(each.key);
      assert(identical(on, _stage), 'things go to the stage that is drawn');
      _put(each.key, each.value);
    }
    if (_waiting.isEmpty) _go();
  }

  // The view.

  late final OrbitRig rig = OrbitRig(target: const Vector3(0, 0.9, 0), yaw: 160, pitch: 8, distance: 4, fieldOfView: fieldOfView, closest: _closest, furthest: 4096, lowest: -20, steepest: 90, floor: 0.1);

  static const double _closest = 0.75, _furthest = 64;

  /// Takes the place of [rig], for a view that walks.
  CameraRig? walker;

  /// Brings somebody who walks back to where he began.
  void Function()? onReset;

  CameraRig get camera => walker ?? rig;

  List<Vector3> _framed = const <Vector3>[], _subject = const <Vector3>[];
  double _yaw = 160, _pitch = 8;
  bool _touched = false, _flies = false, _arrives = false;
  OrbitRig? _home;

  /// How far the subject has walked since [aim].
  Vector3 _walked = Vector3.zero;

  /// Where the view may move, around the origin by default.
  Bounds3? reach;

  StageSide? _side;

  /// A view without perspective over a grid of blocks. Turning the picture
  /// leaves it.
  StageSide? get side => _side;

  set side(StageSide? value) {
    if (value == _side) return;
    _flatten(value);
    _home = _framed.isEmpty ? null : _fresh();
    _touched = false;
    _toHome();
    // Nothing lies between the two kinds of view.
    rig.arrive();
    _moved();
  }

  void _flatten(StageSide? value) {
    _side = value;
    rig.flat = value != null;
    _level();
    _rule();
  }

  /// The side of the subject that looks at the viewer at home.
  static const double _homeTurn = 160;

  double get _homeYaw => _side == null ? _yaw : _yaw - _homeTurn + _side!.turn;
  double get _homePitch => _side?.pitch ?? _pitch;

  void _rule() => _put('grid', <StageThing>[if (_side case final StageSide side) ...sideGrid('grid', side, facing: _yaw - _homeTurn, around: _walked)]);

  double _widthPx = 0, _heightPx = 0;

  /// Zero until the stage is measured; the view assumes 4:3 until then.
  double get widthPx => _widthPx;
  double get heightPx => _heightPx;

  /// What covers the edges of the picture, in pixels.
  FreeRoom _room = const FreeRoom(640, 480);

  bool _calm = false;

  /// Views change at once, and nothing moves until somebody plays it.
  bool get calm => _calm;

  set calm(bool value) {
    if (value == _calm) return;
    _calm = value;
    rig.calm = value;
    clock.plays = !value;
    if (value) clock.seek(0);
  }

  /// Whether the person has turned or zoomed since the view was reset.
  bool get touched => _touched;

  /// Holds [points] from the side of [yaw]. A [fresh] subject is there at once.
  /// Otherwise the view glides, unless the person has moved it or the subject
  /// turns, which is seen best from where one is: then only [reset] goes there. [subject] are the points of the subject itself when
  /// [points] hold more, as a route does.
  void aim(Iterable<Vector3> points, {required double yaw, double pitch = 8, Iterable<Vector3>? subject, bool fresh = false}) {
    if (_framed.isNotEmpty && yaw != _yaw) _touched = true;
    _framed = points.toList();
    _subject = subject?.toList() ?? _framed;
    _yaw = yaw;
    _pitch = pitch;
    _walked = Vector3.zero;
    if (_side != null) _rule();
    if (fresh) _touched = false;
    _flies = true;
    _arrives = _arrives || fresh;
    if (_waiting.isEmpty) _go();
    host?.touch();
  }

  /// Corners of [things] for [aim], seen from the side of [yaw].
  List<Vector3> corners(Iterable<StageThing> things, {required double yaw, double pitch = 8}) =>
      <Vector3>[for (final StageThing thing in things) ...pointsOf(thing, font: stage.font, yaw: yaw, pitch: pitch)];

  void _go() {
    if (!_flies) return;
    _flies = false;
    final bool arrives = _arrives;
    _arrives = false;
    if (_framed.isEmpty) return;
    final OrbitRig? old = _home;
    final OrbitRig home = _home = _fresh();
    if (_touched || (old != null && _same(old, home) && !arrives)) return;
    _toHome();
    if (arrives || host == null) rig.arrive();
  }

  /// Goes along with a subject that has walked [by].
  void carry(Vector3 by) {
    final Vector3 old = _walked;
    _walked += by;
    rig.carry(by);
    _home?.carry(by);
    if (_side != null && (old.x.floor() != _walked.x.floor() || old.z.floor() != _walked.z.floor())) _rule();
    if (host == null) {
      rig.arrive();
    } else {
      host!.touch();
    }
  }

  Iterable<Vector3> _walkedOn(List<Vector3> points) => _walked == Vector3.zero ? points : points.map((Vector3 each) => each + _walked);

  OrbitRig _fresh() =>
      OrbitRig(yaw: _homeYaw, pitch: _homePitch, fieldOfView: fieldOfView, closest: _closest, furthest: 4096, lowest: -20, steepest: 90, flat: _side != null)..framePoints(_walkedOn(_framed), _room);

  /// A change nobody would see does not move the view.
  static bool _same(OrbitRig a, OrbitRig b) =>
      (a.goalDistance / b.goalDistance - 1).abs() < 0.02 && (a.goal - b.goal).length < 0.02 * b.goalDistance && (a.goalYaw - b.goalYaw).abs() < 0.5 && (a.goalPitch - b.goalPitch).abs() < 0.5;

  void _toHome() {
    rig.flyTo(yaw: _homeYaw, pitch: _homePitch);
    if (_framed.isNotEmpty) rig.framePoints(_walkedOn(_framed), _room);
  }

  /// Back to where the subject is whole.
  void reset() {
    if (walker is WalkRig) return onReset?.call();
    if (_side != null) return side = null;
    _touched = false;
    _toHome();
    _moved();
  }

  /// The stage's size in the pixels of the page, and what lies over its edges.
  /// A view nobody moved fits itself to it.
  void resize(double widthPx, double heightPx, {double left = 0, double top = 0, double right = 0, double bottom = 0}) {
    if (!(widthPx > 0) || !(heightPx > 0)) return;
    final FreeRoom room = FreeRoom(widthPx, heightPx, left: left, top: top, right: right, bottom: bottom);
    if (widthPx == _widthPx && heightPx == _heightPx && room.shiftX == _room.shiftX && room.shiftY == _room.shiftY && room.across == _room.across && room.down == _room.down) return;
    _widthPx = widthPx;
    _heightPx = heightPx;
    _room = room;
    _home = _framed.isEmpty ? null : _fresh();
    if (!_touched) {
      _toHome();
      rig.arrive();
    }
    _moved();
  }

  /// A drag of [dx] and [dy] pixels that turns the view.
  void turnBy(double dx, double dy) {
    if (walker case final WalkRig eyes) {
      eyes.turnBy(dx * _lookPx, dy * _lookPx);
      return touch();
    }
    if (_side != null) _flatten(null);
    _touched = true;
    rig.turnBy(dx * _turnPx, dy * _tipPx);
    // Below the floor the view stands still, so the way back starts at once.
    if (rig.floor case final double floor) {
      final double least = math.asin(((floor - rig.goal.y) / rig.goalDistance).clamp(-1, 1)) * 180 / math.pi;
      if (rig.goalPitch < least) rig.flyTo(pitch: least);
    }
    _moved();
  }

  /// Goes around to look along [yaw].
  void turnTo(double yaw) {
    if (_side != null) _flatten(null);
    _touched = true;
    rig.flyTo(yaw: rig.goalYaw + wrapDegrees(yaw - rig.goalYaw));
    _moved();
  }

  /// A drag of [dx] and [dy] pixels that moves it.
  void slideBy(double dx, double dy) {
    if (walker is WalkRig) return;
    _touched = true;
    final double high = _heightPx > 0 ? _heightPx : _room.height;
    rig.slideBy(dx / high, dy / high);
    final Vector3 to = rig.goal;
    final Bounds3 all = reach ?? Bounds3(_around.min + _walked, _around.max + _walked);
    rig.flyTo(target: Vector3(to.x.clamp(all.min.x, all.max.x), to.y.clamp(all.min.y, all.max.y), to.z.clamp(all.min.z, all.max.z)));
    _moved();
  }

  /// [pixels] of a wheel; up is nearer.
  void zoomBy(double pixels) {
    if (walker is WalkRig) return;
    _touched = true;
    final double most = math.max(_furthest, (_home?.goalDistance ?? 0) * 2);
    rig.flyTo(distance: math.min(most, rig.goalDistance * math.exp(pixels * 0.0015)));
    _moved();
  }

  /// Moves the view for a key on the focused stage: arrows turn, Shift and
  /// arrows move, + and - zoom, 0 resets. False for any other [key].
  bool key(String key, {bool shift = false}) {
    final void Function(double dx, double dy) by = shift ? slideBy : turnBy;
    switch (key) {
      case 'ArrowLeft':
        by(-stageKeyStepPx, 0);
      case 'ArrowRight':
        by(stageKeyStepPx, 0);
      case 'ArrowUp':
        by(0, -stageKeyStepPx);
      case 'ArrowDown':
        by(0, stageKeyStepPx);
      case '+' || '=':
        zoomBy(-120);
      case '-' || '_':
        zoomBy(120);
      case '0':
        reset();
      default:
        return false;
    }
    return true;
  }

  /// The view goes somewhere. Without a page it is there at once.
  void _moved() {
    if (host case final StageHost host) return host.touch();
    rig.arrive();
    _tell();
  }

  /// The picture as it is now without what it draws: enough to tell where
  /// something is, and what is under a pixel.
  drawn.StageFrame get view => drawn.StageFrame.empty(stage: stage, eye: camera.eye, time: clock.ticks, width: _room.width, height: _room.height);

  ScreenPoint? locate(Vector3 place) => view.locate(place);

  /// What is under a place on the stage.
  StageHit? pick(double x, double y) => view.pick(x, y);

  /// The picture as it is now with all it draws.
  drawn.StageFrame get frame {
    moment?.call(clock.ticks);
    return drawn.StageFrame.of(stage, eye: camera.eye, time: clock.ticks, width: _room.width, height: _room.height);
  }

  /// The subject's box on the stage; null when nothing of it is before the eye.
  StageBox? get subjectBox => boxOf(_walkedOn(_subject));

  /// The box around [points] on the stage.
  StageBox? boxOf(Iterable<Vector3> points) {
    final drawn.StageFrame now = view;
    double left = double.infinity, top = double.infinity, right = double.negativeInfinity, bottom = double.negativeInfinity;
    for (final Vector3 point in points) {
      final ScreenPoint? at = now.locate(point);
      if (at == null) continue;
      left = math.min(left, at.x);
      right = math.max(right, at.x);
      top = math.min(top, at.y);
      bottom = math.max(bottom, at.y);
    }
    return left > right ? null : (left, top, right - left, bottom - top);
  }

  // Who follows it.

  final List<void Function()> _listeners = <void Function()>[];

  /// [listener] runs when the view has moved, when other things stand on the
  /// stage, and when what is said about it changed.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _tell() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  bool _content = false;
  Eye? _seenFrom;

  /// The page has painted a picture seen from [eye].
  void painted(Eye eye) {
    if (!_content && eye == _seenFrom) return;
    _content = false;
    _seenFrom = eye;
    _tell();
  }

  /// Something about a thing on the stage changed that the stage does not know
  /// of, such as a picture that has arrived.
  void touch() => host?.touch();

  StageFault? _fault;

  /// Set by the page that draws the stage.
  StageFault? get fault => _fault;

  set fault(StageFault? value) {
    if (value == _fault) return;
    _fault = value;
    _tell();
  }

  int _starts = 0;

  /// How often somebody asked for a view that was lost.
  int get starts => _starts;

  void showAgain() {
    _starts++;
    _tell();
  }

  List<String> _notes = const <String>[];

  /// What the last pictures could not draw (a texture that failed, an item
  /// with no model), settled like field problems; the frame's status line
  /// counts them and its tip lists them.
  List<String> get notes => _notes;

  set notes(List<String> value) {
    if (value.join('\n') == _notes.join('\n')) return;
    _notes = value;
    _tell();
  }
}
