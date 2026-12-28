import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../frame/editor_scope.dart' hide Place;
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/route_run.dart';
import '../../logic/npc/route_usage.dart';
import '../../logic/recording/recording_model.dart';
import '../../logic/terrain/terrain_path.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/route_lines.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_follow.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../state/workspace_repository.dart';
import '../preview/moving_npc.dart';
import '../preview/npc_subject.dart';
import 'recording_users.dart';
import 'recording_work.dart';

/// Who plays the recording [id]: the first NPC with it in its file, in its
/// route or in one of its behaviors, or else a player.
NpcSubject recordingPlayer(WorkspaceSnapshot? files, String id) {
  final List<AnimusDocument> documents = files?.documents ?? const <AnimusDocument>[];
  final List<(DocumentKind, String)> users = recordingUsers(documents, id);
  bool plays(AnimusDocument npc) =>
      users.contains((DocumentKind.npc, npc.id)) ||
      users.contains((DocumentKind.route, routeIdOf(npc.json))) ||
      asList(asMap(npc.json)['behaviors']).any((Object? each) => users.contains((DocumentKind.behavior, each)));
  final AnimusDocument? npc = users.isEmpty ? null : documents.where((AnimusDocument each) => each.kind == DocumentKind.npc && plays(each)).firstOrNull;
  if (npc != null) return NpcSubject(npc.id, asMap(npc.json), files);
  return NpcSubject('', const <String, Object?>{
    'type': 'minecraft:player',
    'nameplate': <String, Object?>{'visible': false},
  }, files);
}

/// A recording on a stage: the way through its frames, its events, and an NPC
/// that plays it.
final class RecordingScene {
  /// [landed] runs when other blocks have come.
  RecordingScene(this._editor, this.work, {required void Function() landed}) {
    terrain = StageTerrain(_editor.models, landed);
    stage.moment = _moment;
    work.follow(stage.touch);
    _editor.skins.addListener(stage.touch);
  }

  final Editor _editor;
  final RecordingWork work;
  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id));
  late final StageFollow view = StageFollow(stage);
  late final StageTerrain terrain;
  late final MovingNpc _body = MovingNpc(_editor, stage.touch);

  Recording? _recording;
  RouteRun? _run;

  /// The tick of [_run] with the first frame.
  int _begins = 0;
  Vector3 _origin = Vector3.zero;
  List<Vector3> _places = const <Vector3>[];
  Object? _drawn;

  /// The colour of the way.
  int _colour = 0;

  void dispose() {
    work.leave(stage.touch);
    _editor.skins.removeListener(stage.touch);
    terrain.dispose();
  }

  void show(Recording recording, NpcSubject npc, {required int colour}) {
    final bool other = !identical(recording, _recording), another = _run == null || !identical(npc, _body.npc);
    _colour = colour;
    if (other) _measure(recording);
    if (another) _body.take(npc);
    if (other || another) _begin(recording, npc);
    stage.land = terrain.ground;
    view.show(_places, _feet, land: terrain.bounds);
    stage.touch();
  }

  void _measure(Recording recording) {
    _recording = recording;
    _drawn = null;
    final RecordingOrigin from = recording.origin;
    final double low = recording.frames.fold(double.infinity, (double low, RecordingFrame each) => math.min(low, from.y + each.dy));
    _origin = Vector3(from.x.floorToDouble(), (low.isFinite ? low : from.y).floorToDouble(), from.z.floorToDouble());
    _places = <Vector3>[for (final RecordingFrame each in recording.frames) Vector3(from.x + each.dx, from.y + each.dy, from.z + each.dz) - _origin];
    if (_places.isEmpty) _places = <Vector3>[Vector3(from.x, from.y, from.z) - _origin];
    terrain.show(recording.world, _origin, path: _path(recording));
  }

  /// Enough of the way to know which land is near it.
  TerrainPath _path(Recording recording) {
    const double step = 4;
    final List<Vector3> kept = <Vector3>[_places.first];
    for (final Vector3 each in _places) {
      if ((each - kept.last).length >= step) kept.add(each);
    }
    return TerrainPath(
      points: <TerrainPathPoint>[for (final Vector3 each in kept) (x: each.x + _origin.x, y: each.y + _origin.y, z: each.z + _origin.z)],
      legs: <(int, int)>[for (int at = 1; at < kept.length; at++) (at - 1, at)],
    );
  }

  /// A route of the recording alone, from its first frame on.
  void _begin(Recording recording, NpcSubject npc) {
    final RecordingPose first = recording.poseAt(0);
    final RouteRun run = _run = RouteRun(
      const <String, Object?>{
        'points': <Object?>[
          <String, Object?>{'recording': '', 'waitTicks': 0},
        ],
      },
      npc: npc.json,
      from: Place(first.x, first.y, first.z),
      yaw: first.yaw,
      recording: (String _) => recording,
    )..plan(until: RouteRun.longest);
    _begins = run.stretches.where((RouteStretch each) => each.kind == StretchKind.plays).firstOrNull?.from ?? 0;
    _body.go((int _) => false);
  }

  /// The tick of [_run] at the playhead.
  double get _at => _begins + work.tick / _recording!.speed;

  Vector3 get _feet => vectorOf(_run!.placeAt(_at)) - _origin;

  /// The way behind the playhead and what a trim takes away are pale.
  void _way(Recording recording) {
    final List<RecordingFrame> frames = recording.frames;
    final int here = frames.where((RecordingFrame each) => each.tick <= work.tick).length;
    final Object now = (here, work.from, work.to, _colour);
    if (now == _drawn || frames.isEmpty) return;
    _drawn = now;
    List<Vector3> part(int from, int to) => <Vector3>[
      for (int at = 0; at < frames.length; at++)
        if (frames[at].tick >= from && frames[at].tick <= to) _places[at],
    ];
    final int start = math.max(work.from, here == 0 ? 0 : frames[here - 1].tick), last = frames.last.tick, pale = paleWay(_colour);
    stage
      ..stand('ahead', routeWays('ahead', <List<Vector3>>[if (start < work.to) part(start, work.to)], colour: _colour))
      ..stand('behind', routeWays('behind', <List<Vector3>>[part(0, math.min(start, last)), if (work.to < last) part(work.to, last)], colour: pale))
      ..stand(
        'events',
        groundRings('events', <Vector3>{
          for (final RecordingEvent each in recording.events)
            if (recording.poseAt(each.tick) case final RecordingPose at) Vector3(at.x, at.y, at.z) - _origin,
        }, colour: _colour),
      );
  }

  bool _moment(double ticks) {
    final Recording? recording = _recording;
    final RouteRun? run = _run;
    if (recording == null || run == null) return false;
    _way(recording);
    final double tick = _at;
    final NpcPicture picture = _body.at(
      tick,
      run.at(tick, mob: _body.mob, baby: _body.look.baby),
      origin: _origin,
      models: stage.figures,
      time: ticks,
      items: run.wornAt(tick),
    );
    stage.stand('npc', picture.things, undrawn: picture.undrawn);
    view.go(_feet, ticks);
    return work.playing;
  }

  /// Pixels around the way that count as on it.
  static const double _around = 16;

  /// The recorded tick at [point] of the way, or null beside it.
  int? tickAt(StagePoint point) {
    final Recording? recording = _recording;
    if (recording == null || recording.frames.isEmpty) return null;
    int? found;
    double best = _around;
    for (int at = 0; at < _places.length; at++) {
      final ScreenPoint? here = stage.locate(_places[at]);
      if (here == null) continue;
      final double away = math.sqrt((here.x - point.x) * (here.x - point.x) + (here.y - point.y) * (here.y - point.y));
      if (away < best) (found, best) = (recording.frames[at].tick, away);
    }
    return found;
  }
}
