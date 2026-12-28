/// The ways an NPC knows from the files of a workspace: its anchors, routes
/// and recordings, for a behavior that is tried there.
library;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/movement.dart' show MovementSettings;
import '../../logic/motion/place.dart';
import '../../logic/motion/route_run.dart';
import '../../logic/motion/voxel.dart';
import '../../logic/npc/route_model.dart' show navigationModule;
import '../../logic/offline/dry_run.dart' show DryRunAround;
import '../../logic/offline/stage_event.dart';
import '../../logic/recording/recording_model.dart';
import '../../logic/recording/recording_play.dart';
import '../../model/document_kind.dart';
import 'npc_theatre.dart';

final class KnownWays {
  /// [npc] is its file with the values of its groups, [patrol] the route it
  /// walks by itself. It is [wide] and [tall] on its way through [land].
  KnownWays(this.npc, {required this.find, this.patrol, this.land, this.wide = .6, this.tall = 1.8});

  final JsonMap npc;
  final JsonMap? patrol;

  /// The blocks it finds its way between, as of now; null on a plain.
  final VoxelWorld? Function()? land;
  final double wide, tall;

  /// Reads a file of the workspace; null for one that is not there.
  final JsonMap? Function(DocumentKind kind, String id) find;

  late final Place _home = () {
    final JsonMap at = asMap(npc['position']);
    return Place(asDouble(at['x']) ?? 0, asDouble(at['y']) ?? 0, asDouble(at['z']) ?? 0);
  }();

  DryRunAround get around => DryRunAround(
    npc: <double>[_home.x, _home.y, _home.z],
    anchors: <String, ({List<double> at, double? yaw})>{
      for (final MapEntry<String, Object?> each in asMap(npc['anchors']).entries)
        if (asMap(each.value) case {'x': final num x, 'y': final num y, 'z': final num z} && final JsonMap anchor)
          each.key: (at: <double>[x.toDouble(), y.toDouble(), z.toDouble()], yaw: asDouble(anchor['yaw'])),
    },
    lasts: (DocumentKind kind, String id) => switch (kind) {
      DocumentKind.route => _route(find(kind, id), _home),
      DocumentKind.recording => _recording(id, null, _home),
      _ => null,
    }?.lasts,
  );

  JsonMap get _navigation => asMap(asMap(npc['modules'])[navigationModule]);

  /// Whether a recording leads its patrol, and no route.
  bool get patrolsRecording => _navigation['enabled'] == true && _navigation['recording'] is String;

  TheatreWay? way(StageEvent event, Place from) => switch (event.kind) {
    'navigate' => _route(find(DocumentKind.route, '${event.values['route']}'), from),
    'play-recording' => _recording('${event.values['recording']}', event.values['playback'], from),
    'resume-patrol' when patrolsRecording => _recording('${_navigation['recording']}', _navigation['playback'], from),
    'resume-patrol' => _go(patrolFrom(from)),
    _ => null,
  };

  /// The walk of its patrol from [from] on; null without a route.
  RouteRun? patrolFrom(Place from) => patrolsRecording ? null : runOf(patrol, from, reusable: _navigation['route'] is String);

  /// The walk along the route [json] from [from] on.
  RouteRun? runOf(JsonMap? json, Place from, {bool reusable = true}) => json == null || asList(json['points']).isEmpty && json['order'] != 'wander'
      ? null
      : RouteRun(
          json,
          npc: npc,
          from: from,
          reusable: reusable,
          land: land?.call(),
          width: wide,
          height: tall,
          recording: (String id) => Recording.parse(find(DocumentKind.recording, id)),
        );

  TheatreWay? _recording(String id, Object? playback, Place from) {
    final JsonMap? json = find(DocumentKind.recording, id);
    final Recording? recording = Recording.parse(json);
    if (recording == null) return null;
    final RecordingMode mode = RecordingMode.of(playback, json!['playback']);
    final RecordingShow show = RecordingShow(recording, mode: mode);
    Place at(RecordingPose pose) => Place(pose.x, pose.y, pose.z);
    final Place first = at(show.poseAt(0));
    final TheatreWay walk = NpcTheatre.straightWay(from, first, (MovementSettings.of(npc).speed ?? recordingWalkSpeed) / 20);
    final int begins = from.distance(first) <= recordingArrived ? 0 : walk.lasts!;
    return TheatreWay(
      (double since) => since < begins ? walk.at(since) : at(show.poseAt(since - begins)),
      lasts: mode == RecordingMode.once ? begins + show.length : null,
      show: show,
      begins: begins,
    );
  }

  TheatreWay? _route(JsonMap? json, Place from) => _go(runOf(json, from));

  /// As the route leads it, straight on from point to point. One with chance
  /// in it shows a single run.
  static TheatreWay? _go(RouteRun? run) {
    if (run == null) return null;
    T seen<T>(double since, T Function(double since) read) {
      run.plan(until: since.ceil() + 1);
      return read(since);
    }

    if (!run.order.endless) run.plan(until: RouteRun.longest);
    return TheatreWay(
      (double since) => seen(since, run.placeAt),
      look: (double since) => seen(since, run.lookAt),
      lasts: run.order.endless ? null : run.length,
    );
  }
}
