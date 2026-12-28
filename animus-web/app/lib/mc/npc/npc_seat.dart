import 'package:block_stage/block_stage.dart' show Vector3;

import '../../logic/motion/place.dart';
import '../../logic/motion/seat.dart';
import '../rigs/mc_baby_bodies.dart';
import '../rigs/mc_body_size.dart';
import '../rigs/mc_body_sizes.g.dart';
import '../rigs/mc_mob_bodies.dart';
import 'npc_look.dart';
import 'npc_picture.dart' show vectorOf;

/// The size of the body of [look] before its scale and growth; null for one
/// that no transport presents.
McBodySize? npcBodySize(NpcLook look) => (look.baby || (look.armorStand?.small ?? false) ? mcBabySizes[look.type] : null) ?? mcBodySizes[look.type];

/// How much larger than its type the settings of [look] make its body.
double _growth(NpcLook look) => ((look.baby ? mcBabyBody(look.type, look.settings) : null) ?? mcMobBody(look.type, look.settings))?.growth ?? 1;

/// The hit box of [look]: how wide and how high. That of a player for a body
/// that no transport presents.
(double, double) npcHitBox(NpcLook look) => switch (npcBodySize(look)) {
  final McBodySize size => (size.width * look.scale * _growth(look), size.height * look.scale * _growth(look)),
  null => (0.6, 1.8),
};

/// The place of a body in the sitting pose that [vehicle] carries, with its
/// feet at [feet] and its body turned to [yaw]. Null for one without a seat.
Vector3? seatOn(NpcLook vehicle, Vector3 feet, double yaw) {
  final McBodySize? size = npcBodySize(vehicle);
  if (size == null || size.height == 0) return null;
  final double by = vehicle.scale * _growth(vehicle);
  final Seat seat = Seat(size.seat.x * by, size.seat.y * by, size.seat.z * by);
  return vectorOf(seat.passenger(Place(feet.x, feet.y, feet.z), yaw, 0));
}
