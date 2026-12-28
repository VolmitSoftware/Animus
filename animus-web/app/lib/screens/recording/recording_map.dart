import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../host/slots.dart';
import '../../logic/npc/route_model.dart' show RouteBounds, RouteNode;
import '../../logic/recording/recording_facts.dart';
import '../../logic/recording/recording_model.dart';
import '../../parts/map/map_view.dart';
import 'recording_follow.dart';
import 'recording_work.dart';

/// The recorded way from above: a square where it starts, a dot at each
/// event, and where the playback stands with the way it looks.
class RecordingMap extends StatelessWidget {
  const RecordingMap(this.work, {super.key});

  final RecordingWork work;

  @override
  Widget build(BuildContext context) {
    final Recording recording = work.recording!;
    final (double left, double top, double right, double bottom) = recording.bounds();
    final RouteBounds area = RouteBounds.around(const <RouteNode>[], extra: <(double, double)>[(left, top), (right, bottom)]);
    final RecordingLines lines = RecordingLines(work, recording);
    return RecordingFollow(
      work,
      builder: (BuildContext context) => MapView(
        id: 'recording-map',
        label: 'Recorded steps, at ${clockText(work.tick)}',
        camera: work.camera,
        area: area,
        markers: const <MapMarker>[],
        shapes: recording.frames.isEmpty ? null : (WorkColors c, MapDrag? _) => lines.draw(c),
        onKey: (KeyPress press) => work.key(press, PageWindow.of(context)),
        empty: recording.frames.isEmpty ? 'No readable frames to draw' : null,
      ),
    );
  }
}

/// What the map of a recording draws. The path stays as it is while the
/// playback moves over it.
final class RecordingLines {
  RecordingLines(this.work, this.recording);

  final RecordingWork work;
  final Recording recording;

  Object? _drawn;
  List<DrawnShape> _resting = const <DrawnShape>[];

  (double, double) _place(num tick) {
    final RecordingPose pose = recording.poseAt(tick);
    return (pose.x, pose.z);
  }

  List<DrawnShape> _still(WorkColors c) {
    final (WorkColors, int, int) now = (c, work.from, work.to);
    if (now == _drawn) return _resting;
    _drawn = now;
    List<(double, double)> path(int from, int to) => <(double, double)>[
          for (final RecordingFrame frame in recording.frames)
            if (frame.tick >= from && frame.tick <= to) (recording.origin.x + frame.dx, recording.origin.z + frame.dz),
        ];
    return _resting = <DrawnShape>[
      DrawnLine(path(0, recording.frames.last.tick), (work.cuts ? c.muted.withOpacity(.5) : c.link).value, width: 2, dashes: work.cuts ? const <double>[4, 4] : null),
      if (work.cuts) DrawnLine(path(work.from, work.to), c.link.value, width: 3),
      for (final RecordingEvent event in recording.events)
        if (_place(event.tick) case (final double x, final double z)) DrawnCircle(x, z, 3.5, c.panel.value, width: 1, fill: c.muted.value, pixels: true),
    ];
  }

  List<DrawnShape> draw(WorkColors c) {
    // Pixels that keep their size at every zoom.
    final double pixel = 1 / work.camera.view.scale;
    final (double x, double z) = _place(work.from);
    final RecordingPose pose = recording.poseAt(work.tick);
    // Yaw 0 looks to the south, and 90 to the west.
    final double yaw = pose.yaw * math.pi / 180;
    return <DrawnShape>[
      ..._still(c),
      DrawnRect(x - 5 * pixel, z - 5 * pixel, 10 * pixel, 10 * pixel, c.link.value, line: 2, fill: c.panel.value),
      DrawnArrow(pose.x, pose.z, pose.x - math.sin(yaw) * 24 * pixel, pose.z + math.cos(yaw) * 24 * pixel, c.ink.value, width: 2, tip: 6),
      DrawnCircle(pose.x, pose.z, 6.5, c.panel.value, width: 2, fill: c.ink.value, pixels: true),
    ];
  }
}
