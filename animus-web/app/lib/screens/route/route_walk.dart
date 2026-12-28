import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart' show PageWindow, VoidCallback;

import '../../frame/editor_scope.dart' hide Place;
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/route_pause.dart';
import '../../logic/motion/route_run.dart';
import '../../logic/motion/voxel.dart';
import '../../logic/npc/route_model.dart';
import '../../logic/npc/route_usage.dart';
import '../../logic/recording/recording_model.dart';
import '../../mc/npc/npc_seat.dart' show npcHitBox;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show jsonEquals;
import '../../parts/stage/playback.dart';
import '../../state/live_session.dart';
import '../../state/workspace_repository.dart';
import '../preview/moving_npc.dart';
import '../preview/npc_subject.dart';
import 'route_work.dart' show walkerOf;

/// What a [RouteRun] is made from.
typedef _Way = ({JsonMap route, NpcSubject npc, Place from, bool reusable, Map<String, AnimusDocument?> recordings});

/// The one who walks a route in the editor, with one clock for the map and
/// the stage.
final class RouteWalk {
  RouteWalk(this._editor) {
    playback.addListener(_played);
  }

  final Editor _editor;
  final Playback playback = Playback();
  late final MovingNpc body = MovingNpc(_editor, playback.touch);

  /// Goes up with all that is new about the way itself.
  int revision = 0;

  _Way? _way;
  RouteRun? _run;
  RouteRun get run => _run!;

  /// Whether it has anywhere to go.
  bool get goes => run.order.points.isNotEmpty || run.order.order == 'wander';

  VoxelWorld? _land;
  int _seed = 0, _jumps = 0, _views = 0, _blocked = 0;
  PauseClock _pauses = const PauseClock();
  bool _fitted = false, _plans = false;
  VoidCallback? _stop;

  /// Microseconds of a frame that the search for the way may take.
  static const int _budget = 4000;

  /// How many ticks ahead of the walker its way is known.
  static const int _ahead = 400;

  /// Where nobody walks it, a villager shows how it goes.
  static const JsonMap _villager = <String, Object?>{
    'type': 'minecraft:villager',
    'nameplate': <String, Object?>{'visible': false},
  };

  (Object?, WorkspaceSnapshot?, NpcSubject)? _seen;

  /// Who walks the route of [file]: the NPC or group it stands in, or the
  /// first NPC that uses the file. The same one until a file has changed.
  NpcSubject walkerIn(FileContext file) {
    final WorkspaceSnapshot? files = _editor.store.workspace;
    if (_seen case (final Object? json, final WorkspaceSnapshot? of, final NpcSubject npc) when identical(json, file.document.json) && identical(of, files)) {
      return npc;
    }
    final NpcSubject npc = _walkerIn(file, files);
    _seen = (file.document.json, files, npc);
    return npc;
  }

  static NpcSubject _walkerIn(FileContext file, WorkspaceSnapshot? files) {
    final JsonMap json = asMap(file.document.json);
    switch (file.kind) {
      case DocumentKind.npc:
        return NpcSubject(file.id, json, files);
      case DocumentKind.route:
        final AnimusDocument? user = routeUsers(files?.documents ?? const <AnimusDocument>[], file.id).firstOrNull;
        return user == null ? NpcSubject('', _villager, files) : NpcSubject(user.id, asMap(user.json), files);
      default:
        return NpcSubject('', <String, Object?>{'type': 'minecraft:player', 'nameplate': _villager['nameplate'], ...asMap(json['values'])}, files);
    }
  }

  /// Follows the route of [route], walked by who [user] is or names.
  void follow(FileContext route, {FileContext? user}) {
    void now() => take(asMap(route.at(r'$')), walkerIn(user ?? route), origin: walkerOf(user ?? route).origin, reusable: route.kind == DocumentKind.route);
    // This is called while the page is built, and who watches builds again.
    _run == null ? now() : _editor.window.afterBuild(now);
  }

  /// Shows [route] walked by [npc] from [origin] on, or from its first point.
  /// A [reusable] one stands in a file of its own.
  void take(JsonMap route, NpcSubject npc, {(double, double, double)? origin, required bool reusable}) {
    final RouteSpec spec = RouteSpec(route);
    final RouteNode? first = spec.placed.firstOrNull;
    final Place from = switch ((origin, first)) {
      ((final double x, final double y, final double z), _) => Place(x, y, z),
      (_, final RouteNode node) => Place(node.x, node.y, node.z),
      _ => Place.zero,
    };
    final Map<String, AnimusDocument?> recordings = <String, AnimusDocument?>{
      for (final RouteStep each in spec.points.whereType<RouteStep>()) each.recording: npc.files?.document(DocumentKind.recording, each.recording),
    };
    final _Way? old = _way;
    body.take(npc);
    _way = (route: route, npc: npc, from: from, reusable: reusable, recordings: recordings);
    if (old != null &&
        old.reusable == reusable &&
        old.from == from &&
        _goesAlike(old.npc, npc) &&
        jsonEquals(old.route, route) &&
        recordings.entries.every((MapEntry<String, AnimusDocument?> each) => identical(old.recordings[each.key], each.value))) {
      return;
    }
    _ask(<String>[
      for (final MapEntry<String, AnimusDocument?> each in recordings.entries)
        if (each.value == null) each.key,
    ]);
    _begin();
  }

  /// Recordings that the server has and that are not read yet.
  void _ask(List<String> ids) {
    if (_editor.session case final LiveSession session when ids.isNotEmpty) {
      unawaited(session.ensureLoaded(<DocumentRef>[for (final String each in ids) DocumentRef(DocumentKind.recording, each)]));
    }
  }

  static const List<String> _moving = <String>['type', 'pose', 'movement', 'attributes'];

  static bool _goesAlike(NpcSubject a, NpcSubject b) =>
      identical(a, b) ||
      _moving.every((String each) => jsonEquals(a.json[each], b.json[each])) && npcHitBox(a.look) == npcHitBox(b.look) && a.look.yawDeg == b.look.yawDeg;

  /// The blocks it finds its way through; null leads it straight.
  set land(VoxelWorld? next) {
    if (identical(next, _land)) return;
    _land = next;
    if (_way != null) _begin();
  }

  /// Another way from the start; the playhead stays.
  void _begin() {
    final _Way way = _way!;
    final (double width, double height) = npcHitBox(way.npc.look);
    _seed = playback.seed;
    _blocked = 0;
    _pauses = const PauseClock();
    _fitted = false;
    final RouteRun run = _run = RouteRun(
      way.route,
      npc: way.npc.json,
      from: way.from,
      yaw: way.npc.look.yawDeg,
      width: width,
      height: height,
      reusable: way.reusable,
      land: _land,
      recording: _recording,
      seed: _seed,
    );
    body.go(_walks);
    revision++;
    playback.rolls = run.rolls;
    _plan();
  }

  bool _walks(int tick) => run.stretchAt(tick.toDouble())?.kind == StretchKind.walks && !run.heldAt(tick.toDouble());

  static final Expando<Recording> _read = Expando<Recording>('recordings');

  Recording? _recording(String id) {
    final AnimusDocument? file = _way!.recordings[id];
    return file == null ? null : _read[file] ??= Recording.parse(file.json);
  }

  /// Looks further ahead, a little in each frame.
  void _plan() {
    if (_plans) return;
    _plans = true;
    final RouteRun run = this.run;
    final Stopwatch passed = Stopwatch()..start();
    run.plan(until: run.repeats ? RouteRun.longest : playback.run.ceil() + _ahead, tired: () => passed.elapsedMicroseconds >= _budget);
    if (run.blocked.length != _blocked) {
      _blocked = run.blocked.length;
      revision++;
    }
    if (!_fitted) {
      _fitted = run.over;
      if (_fitted) revision++;
      playback.refit(length: run.length?.toDouble(), loops: run.back != null, back: run.back?.toDouble() ?? 0, marks: _fitted ? _legs() : const <PlayMark>[]);
    }
    _plans = false;
    _search(!run.over && run.repeats && run.known < RouteRun.longest);
  }

  void _search(bool more) {
    if (more && _views > 0) {
      _stop ??= _editor.window.everyFrame((Duration _) => _plan());
    } else {
      _stop?.call();
      _stop = null;
    }
  }

  /// More of them than this would run into each other on the time line.
  static const int _most = 200;

  List<PlayMark> _legs() {
    final Iterable<RouteStretch> legs = run.stretches.where((RouteStretch each) => each.kind != StretchKind.waits);
    if (legs.length > _most) return const <PlayMark>[];
    return <PlayMark>[for (final RouteStretch each in legs) PlayMark(each.from.toDouble(), nameOf(each.arrival), PlayTone.event, until: each.to.toDouble())];
  }

  /// "Point 3", as the map numbers it.
  String nameOf(int arrival) => arrival < asList(_way!.route['points']).length ? 'Point ${arrival + 1}' : 'Guide ${arrival + 1}';

  void _played() {
    if (_plans || _run == null) return;
    if (playback.seed != _seed) {
      _jumps = playback.jumps;
      return _begin();
    }
    if (playback.jumps != _jumps) {
      _jumps = playback.jumps;
      _pauses = const PauseClock();
      run.release();
      body.go(_walks);
    }
    if (!run.over && run.known < playback.run + _ahead / 2) _plan();
  }

  /// It goes to the point or guide [number], or stands there while it rests.
  void goTo(int number, PageWindow window) {
    final int? tick = _run?.wayTo(number, tick: playback.tick.floor());
    if (tick == null) return;
    if (playback.playing) {
      playback
        ..seek(tick.toDouble())
        ..play(window);
    } else {
      playback.seek(run.stretchAt(tick.toDouble())!.to.toDouble());
    }
  }

  RoutePause? get _pause => switch (asMap(asMap(_way!.npc.json['modules'])[navigationModule])['pause']) {
    final JsonMap json => RoutePause.fromJson(json),
    _ => null,
  };

  /// Whether a click on the NPC stops it on its way.
  bool get stops => _pause?.onClick ?? false;

  /// A click of a player on it.
  void press() {
    final RoutePause? pause = _pause;
    final double now = playback.run;
    final RouteStretch? stretch = run.stretchAt(now);
    if (pause == null || !pause.onClick || stretch == null || stretch.kind == StretchKind.plays) return;
    final int tick = now.floor();
    final PauseClock next = _pauses.pause(pause, tick);
    if (identical(next, _pauses)) return;
    _pauses = next;
    // A wait that still runs is part of the pause.
    int left = 0;
    while (left < pause.ticks && !_walks(tick + left)) {
      left++;
    }
    if (left == pause.ticks) return;
    run.hold(tick + left, pause.ticks - left);
    playback.stall((pause.ticks - left).toDouble());
  }

  BodyMotion get motion => run.at(playback.run, mob: body.mob, baby: body.look.baby);

  bool _opened = false;

  /// Someone shows it. While nobody does, it asks for no frames. The first
  /// time it starts by itself.
  void enter() {
    if (_views++ > 0) return;
    _editor.window.afterBuild(() {
      if (_views == 0) return;
      playback.seen = true;
      if (_run != null) _plan();
      if (!_opened) playback.open(_editor.window, still: _editor.host.page.reducedMotion);
      _opened = true;
    });
  }

  void leave() {
    if (--_views > 0) return;
    playback.seen = false;
    _search(false);
  }

  /// The ways it takes in one round, once all of them are known.
  List<List<Place>>? get ways => _fitted && run.stretches.length <= _most * 2
      ? <List<Place>>[
          for (final RouteStretch each in run.stretches)
            if (each.kind != StretchKind.waits) run.wayOf(each.from, each.to),
        ]
      : null;

  /// What it finds no way to, once for each point.
  List<BlockedLeg> get blocked {
    final Set<int> seen = <int>{};
    return <BlockedLeg>[
      for (final BlockedLeg each in _run?.blocked ?? const <BlockedLeg>[])
        if (seen.add(each.arrival)) each,
    ];
  }
}
