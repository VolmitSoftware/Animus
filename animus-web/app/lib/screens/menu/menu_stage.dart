import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/menu_layout.dart';
import '../../logic/gui/play/action_run.dart' show GuiClick;
import '../../logic/gui/play/menu_visit.dart';
import '../../logic/motion/place.dart';
import '../../mc/npc/npc_picture.dart' show vectorOf;
import '../../parts/gui/player_eye.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/gui/world_stage.dart';

/// A floating menu in front of the player who opened it, seen by them until
/// somebody turns the stage.
final class MenuStage extends WorldStage<MenuVisit> {
  MenuStage(super.editor, super.changed, {required super.still});

  late final PlayerEye _eye = PlayerEye(stage.rig);

  String? _id;
  JsonMap _json = const <String, Object?>{};
  Map<String, JsonMap> _animations = const <String, JsonMap>{};

  void open(String id, JsonMap json, {required Map<String, JsonMap> animations}) {
    final bool fresh = id != _id;
    _id = id;
    _json = json;
    _animations = animations;
    show(fresh: fresh);
  }

  @override
  MenuVisit begin(int tick) => MenuVisit(_id!, _json, find: windowsOf(editor), animations: _animations, tick: tick);

  void reopen() {
    act(visit.reopen);
    aim();
  }

  /// The player goes a stretch away from the menu.
  void walkAway() {
    act(() => visit.walkAway(atOnce: stage.calm));
    aim();
  }

  @override
  bool get strays => visit.walk.away;

  // --- the view ----------------------------------------------------------------

  /// Whether the player looks, and not somebody beside them.
  bool get isIn => _eye.isIn;

  static const double _yaw = -32, _pitch = 14;

  String? _framed;
  List<Vector3> _points = const <Vector3>[];

  /// Of the menu alone, from where the player looks.
  List<Vector3> get _own => <Vector3>[...stage.corners(holoThings(), yaw: 0, pitch: 0), for (final MenuPlane plane in visit.planes) ..._corners(plane)];

  @override
  void aim({bool fresh = false}) {
    _framed = visit.id;
    _points = _own;
    stage.aim(
      <Vector3>[
        ..._points,
        for (final Place at in <Place>[visit.walk.feet, visit.walk.ends])
          ...stage.corners(
            _person(0, at: at),
            yaw: _yaw,
            pitch: _pitch,
          ),
      ],
      yaw: _yaw,
      pitch: _pitch,
      subject: _points,
      fresh: fresh,
    );
  }

  @override
  Vector3 get middle => switch (visit.origin) {
    final Place at => vectorOf(at),
    null => const Vector3(0, PlayerEye.height, 2),
  };

  static const double _half = 1;

  @override
  Vector3 get player => vectorOf(visit.walk.feet) + const Vector3(0, _half, 0);

  List<StageThing> _person(double tick, {Place? at}) {
    final double part = tick - tick.floor();
    final Vector3 feet = vectorOf(at ?? visit.walk.at(part));
    final Vector3 way = (_centreOf(visit.aimed) ?? middle) - feet - const Vector3(0, PlayerEye.height, 0);
    final Eye look = Eye.towards(Vector3.zero, way);
    final double turn = look.yaw.clamp(-_neck, _neck);
    return person(feet, body: look.yaw - turn, head: look.yaw, pitch: look.pitch, tick: tick, legs: visit.walk.legs(part));
  }

  static const double _neck = 50;

  @override
  void around(double tick) {
    // An action may have opened another menu.
    if (visit.open && visit.id != _framed) aim();
    _eye
      ..calm = stage.calm
      ..leaves = stage.touched || visit.walk.away
      ..aim(middle, _points, stage.widthPx > 0 ? stage.widthPx / stage.heightPx : 4 / 3);
    stage
      ..walker = _eye.isOut ? null : _eye
      ..stand('player', _eye.isIn ? const <StageThing>[] : _person(tick));
  }

  // --- the player --------------------------------------------------------------

  /// The facing of the player who opened it.
  static const Vector3 _right = Vector3(-1, 0, 0), _up = Vector3(0, 1, 0);

  static List<Vector3> _corners(MenuPlane plane) {
    final Vector3 centre = vectorOf(plane.centre), side = _right * (plane.width / 2), top = _up * (plane.height / 2);
    return <Vector3>[centre - side - top, centre + side - top, centre + side + top, centre - side + top];
  }

  MenuPlane? _planeOf(String? key) => visit.planes.where((MenuPlane plane) => plane.key == key).firstOrNull;

  Vector3? _centreOf(MenuPart? part) => switch (_planeOf(part?.key)) {
    final MenuPlane plane => vectorOf(plane.centre),
    null => null,
  };

  void _aimAlong(Vector3 from, Vector3 along) => visit.look(Place(from.x, from.y, from.z), Place(along.x, along.y, along.z));

  void _hover() {
    looked(visit.settle);
    if (stage.touched) stage.touch();
  }

  @override
  bool point(StagePoint? point) {
    if (point == null) {
      visit.lookAway();
    } else {
      final Ray3 ray = rayAt(point);
      _aimAlong(ray.origin, ray.direction);
    }
    _hover();
    return visit.aimed != null;
  }

  @override
  bool press(StagePoint point, {bool right = false}) {
    final Ray3 ray = rayAt(point);
    _aimAlong(ray.origin, ray.direction);
    if (visit.aimed == null) return false;
    _click(GuiClick.of(shift: point.shift, right: right));
    return true;
  }

  void _click(GuiClick how) => act(() => visit.click(how), at: _centreOf(visit.aimed));

  @override
  void lookAt(String? id) {
    final MenuPlane? plane = _planeOf(id);
    if (plane == null) {
      visit.lookAway();
    } else {
      final Vector3 eye = vectorOf(visit.walk.feet) + const Vector3(0, PlayerEye.height, 0);
      _aimAlong(eye, (vectorOf(plane.centre) - eye).normalized);
    }
    _hover();
  }

  @override
  void pressSpot(String id, GuiClick how) {
    lookAt(id);
    // Another part may stand before it.
    if (visit.aimed?.key == id) _click(how);
  }

  static String _labelOf(MenuPart part) {
    final String words = part.rows.map(guiPlainText).join(' ').trim();
    return words.isEmpty ? asString(part.component['id']) ?? part.key : words;
  }

  @override
  List<StageSpot> get spots => <StageSpot>[
    for (final MenuPart part in visit.parts)
      if (_planeOf(part.key) case final MenuPlane plane) (id: part.key, label: _labelOf(part), corners: _corners(plane)),
  ];

  /// The part that is drawn under [point], also one that takes no click.
  MenuPart? partAt(StagePoint point) {
    final String? slot = pieceAt(point)?.slot;
    if (slot == null) return null;
    return visit.parts.where((MenuPart part) => slot == part.key || slot.startsWith('${part.key}:') || slot.startsWith('${part.key}/')).firstOrNull;
  }

  /// Around what [index] of the file draws.
  List<StageSpot> ringsOf(Iterable<int> indexes) {
    final List<Object?> components = asList(visit.json['components']);
    final Set<Object?> open = Set<Object?>.identity()..addAll(<Object?>[for (final int at in indexes) components.elementAtOrNull(at)]);
    return <StageSpot>[
      for (final MenuPart part in visit.parts)
        if (open.contains(part.component)) (id: part.key, label: _labelOf(part), corners: cornersOf(part.key)),
    ];
  }
}
