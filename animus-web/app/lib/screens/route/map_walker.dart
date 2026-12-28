import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../host/slots.dart';
import '../../logic/motion/body_motion.dart';
import '../../mc/npc/npc_look.dart';
import '../../parts/face.dart';
import '../../parts/map/map_camera.dart';
import '../../parts/stage/playback.dart';
import 'route_walk.dart';

/// The one who walks the route, on the map: its face, and an arrow the way it
/// looks.
class MapWalker extends StatelessWidget {
  const MapWalker(this.walk, this.camera, {super.key});

  final RouteWalk walk;
  final MapCamera camera;

  static const double _face = 16, _box = _face + 4, _arrow = 24;

  static const BoxStyle _all = BoxStyle(
    position: BoxPosition.absolute,
    top: Length.zero,
    right: Length.zero,
    bottom: Length.zero,
    left: Length.zero,
    layer: 2,
    catchesPointer: false,
  );
  static const BoxStyle _place = BoxStyle(
    position: BoxPosition.absolute,
    display: BoxDisplay.flex,
    width: Length.px(_box),
    height: Length.px(_box),
    margin: Insets.only(left: Length.px(-_box / 2), top: Length.px(-_box / 2)),
    padding: Insets.all(Length.px(2)),
    corners: BoxCorners.all(Length.px(5)),
  );

  @override
  Widget build(BuildContext context) => AtTick<(double, int)>(
    walk.playback,
    read: (Playback playback) => (playback.run, walk.revision),
    builder: (BuildContext context, (double, int) _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final BodyMotion motion = walk.motion;
    final double x = motion.place.x, z = motion.place.z, yaw = motion.headYaw * math.pi / 180, reach = _arrow / camera.view.scale;
    final (double left, double top) = camera.view.toBox(x, z, camera.width, camera.height);
    final NpcLook look = walk.body.look;
    return StyledBox(
      semantics: const BoxSemantics(hidden: true),
      styles: const <BoxStyle>[_all],
      children: <Widget>[
        PlatformSlot<Drawing>(
          drawingSlot,
          // Yaw 0 looks to the south, and 90 to the west.
          Drawing(<DrawnShape>[DrawnArrow(x, z, x - math.sin(yaw) * reach, z + math.cos(yaw) * reach, c.ink.value, width: 2.5)], view: camera.view),
          fallback: const StyledBox(),
        ),
        StyledBox(
          styles: <BoxStyle>[
            _place,
            BoxStyle(background: c.ink),
          ],
          moving: BoxStyle(left: Length.px(left), top: Length.px(top)),
          children: <Widget>[Face(skin: look.skin, body: look.type, uuid: walk.body.npc.uuid, size: _face)],
        ),
      ],
    );
  }
}
