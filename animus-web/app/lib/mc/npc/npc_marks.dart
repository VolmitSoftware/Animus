/// What a stage shows around an NPC: a place for a player beside it, the box
/// that takes the clicks, where its feet are, the way it faces, and the mark of
/// a quest.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/gui/gui_text.dart';
import '../../logic/motion/place.dart';
import '../../logic/quest/quest_marks.dart';
import 'mc_text.dart';
import 'npc_picture.dart' show vectorOf;

/// Where a player stands who is there for their size.
typedef BesideSpot = ({Vector3 feet, double yaw});

const double _aside = 1.2, _clear = 0.6, _personWidth = 0.6, _personHeight = 1.8;

/// How far up or down the land beside the figure may be.
const double _step = 1.25, _drop = 4;

/// Beside a figure at [feet] that is [width] wide and faces [yaw]: to the right
/// of whoever looks at it, or on the other side where the [land] or one of the
/// [others] is in the way. Null when neither is free.
BesideSpot? besideSpot(Vector3 feet, {required double yaw, required double width, Ground? land, Iterable<Vector3> others = const <Vector3>[]}) {
  final double away = math.max(_aside, width / 2 + _clear);
  for (final double side in const <double>[-90, 90]) {
    final Vector3 at = feet + vectorOf(lookAlong(yaw + side, 0)) * away;
    final double? floor = land == null ? feet.y : _floor(land, at.x, at.z, feet.y);
    if (floor == null) continue;
    final Vector3 spot = Vector3(at.x, floor, at.z);
    if (others.any((Vector3 other) => (Vector3(other.x, 0, other.z) - Vector3(spot.x, 0, spot.z)).length < _personWidth)) continue;
    return (feet: spot, yaw: yaw + side + 180);
  }
  return null;
}

/// The top of the ground at ([x], [z]) near the height [y], where a player has
/// room to stand.
double? _floor(Ground land, double x, double z, double y) {
  const double half = _personWidth / 2 - 0.01;
  final Iterable<double> tops = land
      .solidsIn(Bounds3(Vector3(x - half, y - _drop, z - half), Vector3(x + half, y + _step, z + half)))
      .where((Bounds3 each) => each.min.x < x + half && each.max.x > x - half && each.min.z < z + half && each.max.z > z - half)
      .map((Bounds3 each) => each.max.y)
      .where((double top) => top <= y + _step);
  if (tops.isEmpty) return null;
  final double floor = tops.reduce(math.max);
  final Bounds3 body = Bounds3(Vector3(x - half, floor + 0.01, z - half), Vector3(x + half, floor + _personHeight, z + half));
  return land.solidsIn(body).any((Bounds3 each) => _meet(each, body)) ? null : floor;
}

bool _meet(Bounds3 a, Bounds3 b) => a.min.x < b.max.x && a.max.x > b.min.x && a.min.y < b.max.y && a.max.y > b.min.y && a.min.z < b.max.z && a.max.z > b.min.z;

const double _tolerance = 0.05, _arm = 0.3;

/// A thin cross at [feet] that are above or below the ground of [land].
List<StageThing> footCross(String key, Vector3 feet, Ground land) {
  double? near;
  for (final Bounds3 each in land.solidsIn(Bounds3(feet - const Vector3(0, 1, 0), feet + const Vector3(0, 1, 0)))) {
    final bool under = each.min.x <= feet.x && each.max.x >= feet.x && each.min.z <= feet.z && each.max.z >= feet.z && each.min.y <= feet.y;
    if (under && (near == null || each.max.y > near)) near = each.max.y;
  }
  if (near != null && (near - feet.y).abs() <= _tolerance) return const <StageThing>[];
  return <StageThing>[
    StageLines(
      key,
      ends: StageLines.endsOf(<Vector3>[
        for (final Vector3 way in const <Vector3>[Vector3(_arm, 0, 0), Vector3(0, _arm, 0), Vector3(0, 0, _arm)]) ...<Vector3>[feet - way, feet + way],
      ]),
      colour: 0xFFFFFFFF,
      width: 1,
      seeThrough: true,
    ),
  ];
}

/// How near a player has to be for the server to take their click.
const double clickReach = 4.5;

const double _lift = 0.02;

/// The box around a body [width] wide and [height] high at [feet], which is
/// what a click has to meet, and how far away it counts.
List<StageThing> hitBoxLines(String key, Vector3 feet, {required double width, required double height, required int colour}) {
  final double half = width / 2;
  return <StageThing>[
    StageLines.box('$key/box', Bounds3(feet - Vector3(half, 0, half), feet + Vector3(half, height, half)), colour: colour),
    rangeRing('$key/reach', feet, clickReach, colour: colour),
  ];
}

/// A ring on the ground [blocks] around [feet].
StageLines rangeRing(String key, Vector3 feet, double blocks, {required int colour}) =>
    StageLines.path(key, <Vector3>[for (int i = 0; i <= 96; i++) rangePoint(feet, i * 360 / 96, blocks)], colour: colour, width: 1.5);

/// The place on a ring at [yaw], seen from its middle.
Vector3 rangePoint(Vector3 feet, double yaw, double blocks) => _around(feet, yaw, blocks);

Vector3 _around(Vector3 feet, double yaw, double radius) => feet + vectorOf(lookAlong(yaw, 0)) * radius + const Vector3(0, _lift, 0);

/// Degrees of the arc to each side.
const double _arc = 35;

double _arcRadius(double width) => math.max(width, _personWidth) / 2 + 0.45;

/// The end of the arrow on the ground that shows which way a body faces.
Vector3 facingTip(Vector3 feet, {required double yaw, required double width}) => _around(feet, yaw, _arcRadius(width));

/// An arc on the ground before a body that faces [yaw].
StageLines facingArc(String key, Vector3 feet, {required double yaw, required double width, required int colour}) => StageLines.path(
      key,
      <Vector3>[for (double turn = -_arc; turn <= _arc; turn += 5) _around(feet, yaw + turn, _arcRadius(width))],
      colour: colour,
      width: 2.5,
    );

/// The yaw from [feet] to where [ray] meets the height of the ground there, or
/// to the horizon under it.
double facingTo(Vector3 feet, Ray3 ray) {
  final Vector3 way = _groundWay(feet, ray);
  return math.atan2(-way.x, way.z) * 180 / math.pi;
}

/// How far from [feet] a [ray] meets the height of the ground there.
double rangeTo(Vector3 feet, Ray3 ray) => _groundWay(feet, ray).length;

Vector3 _groundWay(Vector3 feet, Ray3 ray) {
  const double far = 4096;
  final double down = ray.direction.y;
  final double distance = down < -1e-6 ? math.min(far, (feet.y - ray.origin.y) / down) : far;
  final Vector3 way = ray.origin + ray.direction * math.max(0, distance) - feet;
  return Vector3(way.x, 0, way.z);
}

/// The [mark] of a quest over a body [height] high with its feet at [feet].
WorldText questMarkText(String key, QuestMark mark, Vector3 feet, double height) => WorldText(
      key,
      place: feet + Vector3(0, height + questMarkLift, 0),
      rows: stageRows(<List<McTextRun>>[guiSectionRuns(guiColorize(mark.text))]),
      billboard: Billboard.center,
      transform: Matrix4.scale(questMarkScale, questMarkScale, questMarkScale),
      plate: 0,
      pressable: false,
      range: questMarkRange,
    );
