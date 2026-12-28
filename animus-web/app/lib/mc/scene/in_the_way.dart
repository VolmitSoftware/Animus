/// Which nearby bodies a stage leaves out, so that its subject always shows:
/// those in front of it, and those that would be huge or cut off.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import 'subject_points.dart';

/// A body nearer to the eye than this, in blocks, is huge and hides much.
const double inTheWayBlocks = 2;

typedef _Rect = ({double left, double top, double right, double bottom});

/// The keys of [bodies] to leave out of [view]: those nearer to the eye than
/// [inTheWayBlocks]; those before [subject] that cover part of it or are cut by
/// an edge; those whose head leaves the top of the view; and at any depth those
/// behind the [texts] of the subject. One behind the eye never counts.
Set<String> inTheWay(StageFrame view, {required Bounds3 subject, Bounds3? texts, required Map<String, Bounds3> bodies}) {
  final Set<String> out = <String>{};
  if (bodies.isEmpty) return out;
  final _Rect? target = _seen(view, subject.corners), over = texts == null ? null : _seen(view, texts.corners);
  double away(Bounds3 box) => (box.center - view.eye.place).dot(view.eye.forward);
  final double depth = away(subject);
  for (final MapEntry<String, Bounds3> body in bodies.entries) {
    final Bounds3 box = body.value;
    final _Rect? rect = _seen(view, box.corners);
    if (rect == null) continue;
    if (_distance(view.eye.place, box) < inTheWayBlocks) {
      out.add(body.key);
      continue;
    }
    if (rect.right <= 0 || rect.left >= view.width || rect.bottom <= 0 || rect.top >= view.height) continue;
    final bool before = away(box) < depth;
    final bool cut = rect.left < 0 || rect.right > view.width || rect.top < 0 || rect.bottom > view.height;
    if (before && (cut || (target != null && _meet(rect, target))) || rect.top < 0 || (over != null && _meet(rect, over))) out.add(body.key);
  }
  return out;
}

/// Whether [text] of somebody else would lie over the [texts] of the subject
/// in [view], or show through them.
bool overTexts(StageFrame view, WorldText text, Bounds3 texts) {
  final _Rect? target = _seen(view, texts.corners), rect = _seen(view, pointsOf(text, font: view.stage.font, yaw: view.eye.yaw, pitch: view.eye.pitch));
  return target != null && rect != null && _meet(rect, target);
}

double _distance(Vector3 point, Bounds3 box) => Vector3(
      math.max(0, math.max(box.min.x - point.x, point.x - box.max.x)),
      math.max(0, math.max(box.min.y - point.y, point.y - box.max.y)),
      math.max(0, math.max(box.min.z - point.z, point.z - box.max.z)),
    ).length;

/// What is before the eye of [points]; null when nothing is.
_Rect? _seen(StageFrame view, Iterable<Vector3> points) {
  double left = double.infinity, top = double.infinity, right = double.negativeInfinity, bottom = double.negativeInfinity;
  for (final Vector3 corner in points) {
    final ScreenPoint? at = view.locate(corner);
    if (at == null) continue;
    left = math.min(left, at.x);
    right = math.max(right, at.x);
    top = math.min(top, at.y);
    bottom = math.max(bottom, at.y);
  }
  return left > right ? null : (left: left, top: top, right: right, bottom: bottom);
}

bool _meet(_Rect a, _Rect b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
