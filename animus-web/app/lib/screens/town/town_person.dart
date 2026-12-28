/// One character of the town from tick to tick: where it goes, what it does
/// and what is left of its health.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show Vector3;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/look_close.dart';
import '../../logic/motion/movement.dart' show MovementSettings;
import '../../logic/motion/place.dart';
import '../../logic/motion/proximity.dart';
import '../../logic/motion/rig_playback.dart' show FinishedClip;
import '../../logic/motion/rig_show.dart';
import '../../logic/motion/route_pause.dart';
import '../../logic/motion/route_run.dart';
import '../../logic/motion/viewers.dart';
import '../../logic/npc/npc_health.dart';
import '../../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../../logic/npc/route_model.dart' show navigationModule;
import '../../logic/offline/stage_event.dart';
import '../../logic/rig_sampler.dart' show Rig;
import '../../mc/npc/npc_seat.dart';
import '../../mc/rigs/mc_rigs.dart' show mcMannequin;
import '../../mc/theatre/known_ways.dart';
import '../../mc/theatre/npc_actor.dart';
import '../../mc/theatre/npc_theatre.dart';
import '../../mc/npc/npc_picture.dart' show placeOf, vectorOf;
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show jsonEquals;
import '../preview/npc_subject.dart';
import 'town_home.dart';
import 'town_run.dart';
import 'town_schedule.dart';

/// How near a player has to be, over x and z, so that an NPC is there for him
/// and walks its patrol, and the ticks between two looks for one.
const double townViewDistance = 48;
const int patrolWakeTicks = 20;

/// Who has sent it where it goes.
enum TownLead { nobody, patrol, behavior, schedule, home, rider }

final class TownPerson implements ScheduledBody {
  TownPerson(this.town, this.npc, {this.lift = 0}) : born = town.tick, health = NpcHealth(npc.json) {
    schedule = TownSchedule.of(npc.json, this, math.Random(npc.id.hashCode));
    if (npc.route != null) takes(StageEvent(now, key, 'resume-patrol', const <String, Object?>{}));
  }

  final TownRun town;

  /// Its files. Another one of these shows the same, as [stays] says.
  NpcSubject npc;

  /// How far it comes up to stand on the plain.
  double lift;

  /// The tick of the town at which it came.
  final int born;
  final NpcHealth health;
  late final TownSchedule? schedule;
  late final TownHome? _home = TownHome.of(npc.json);

  /// Its id for behaviors, and that for quests and patterns.
  late final String key = (npc.uuid ?? npc.id).toLowerCase();
  late final String local = asString(npc.json['id']) ?? npcLocalIdOf(npc.id);

  late final KnownWays _known = KnownWays(npc.json, find: town.find, patrol: npc.route, land: () => town.ways, wide: wide, tall: tall);
  late final NpcTheatre theatre = NpcTheatre(npc.json, npc: key, ways: _way);
  late final NpcActor actor = NpcActor(theatre, seed: npc.id.hashCode, edge: double.infinity);

  late final double wide = npcHitBox(npc.look).$1, tall = npcHitBox(npc.look).$2;

  /// Whether it turns as a mob does.
  late final bool mob = !npc.look.isPlayer && npc.look.type != mcMannequin;

  late final RigShow? rig = switch (npc.rig?.json) {
    final JsonMap json => _rigOf(json),
    _ => null,
  };

  RigShow? _rigOf(JsonMap json) {
    try {
      return RigShow(Rig.fromJson(json), npc.clip, orders: theatre.orders, walking: (int _) => _run != null && !held, keeps: false);
    } on Object {
      // Its own file says what is wrong with it.
      return null;
    }
  }

  /// The land is another one, so its patrol finds a new way.
  void finds() {
    if (lead == TownLead.patrol) takes(StageEvent(now, key, 'resume-patrol', const <String, Object?>{}));
  }

  /// Its own tick.
  int get now => town.tick - born;
  TownLead lead = TownLead.nobody;

  /// The route it walks, and how many ticks of it.
  RouteRun? _run;
  int _walked = 0;

  late final RoutePause? _pause = switch (asMap(asMap(npc.json['modules'])[navigationModule])['pause']) {
    final JsonMap json => RoutePause.fromJson(json),
    _ => null,
  };
  PauseClock _clock = const PauseClock();
  bool _asleep = false;

  /// Hears the end of the walk that the schedule asked for.
  void Function(int? tick)? _then;

  /// Where who rides it has it.
  Place? _ridden;

  /// The tick of the town at which it died.
  int? died;
  int _fought = -1 << 20;

  /// What the player and other NPCs do around it, and where he touches it.
  Nearness near = const Nearness();
  final Map<String, Nearness> nears = <String, Nearness>{};
  String? touched;

  bool get alive => died == null;

  /// Whether it is back from its death by now.
  bool get returns => switch ((died, health.returnsAfter)) {
    (final int died, final int after) => town.tick - died >= math.max(after, BodyMotion.deathTicks),
    _ => false,
  };

  /// Whether an edit that made [next] of [before] leaves it as it is.
  bool stays(NpcSubject before, NpcSubject next) =>
      next.looksLike(before) && jsonEquals(before.json, next.json) && jsonEquals(before.route, next.route) && town.plan.liftOf(next.id) == lift;

  String get name => asString(file['name']) ?? 'NPC';

  JsonMap? _read;
  LookClose? _attention;

  /// Whom it looks at, by its file as it is now.
  LookClose? get attention {
    if (!identical(_read, file)) {
      _read = file;
      _attention = file['modules'] is JsonMap ? LookClose.of(file) : null;
    }
    return _attention;
  }

  /// The one of the town that carries it.
  TownPerson? get carrier => npc.mount == null ? null : town.personOf(npc.mount!.id);

  /// Where somebody who sits on it is.
  Place? get seatPlace => _seat(place, stand());

  /// The same [part] of a tick after the present one, as it is drawn.
  Place? seatSeen(double part) => _seat(seen(part), stand(part));

  Place? _seat(Place feet, ActorStand stand) => switch (seatOn(npc.look, vectorOf(feet), stand.body)) {
    final Vector3 seat => placeOf(seat),
    null => null,
  };

  /// Where it is drawn [part] of a tick after the present one: on its way from
  /// where it was a tick ago.
  Place seen(double part) => carrier?.seatSeen(part) ?? theatre.home + stand(part).place + Place(0, lift, 0);

  /// Its fall is over, and it is away.
  bool get gone => died != null && town.tick - died! > BodyMotion.deathTicks;

  /// Its feet in the world, on the plain when its file has it below.
  Place get place => carrier?.seatPlace ?? theatre.placeAt(now.toDouble()) + Place(0, lift, 0);
  Place get eye => eyeOf(place, tall);

  /// Whether somebody stopped its patrol.
  bool get held => lead == TownLead.patrol && (_asleep || _clock.paused(now));

  double get distance => place.distance(town.feet);

  /// Its `viewers` keep it from the player.
  bool get hides => viewersHide(theatre.file['viewers'], town.player.seen, distance);

  /// Whether the player sees it.
  bool get shows => !gone && place.flatDistance(town.feet) <= townViewDistance && !hides;

  // --- its ways ------------------------------------------------------------------

  static const Set<String> _moves = <String>{'navigate', 'play-recording', 'resume-patrol', 'stop-navigation'};

  /// A step of a behavior acts on it.
  void takes(StageEvent event) {
    final bool jumps = event.kind == 'teleport' && event.values['target'] == 'npc';
    if (jumps || _moves.contains(event.kind)) {
      _leads(switch (event.kind) {
        'resume-patrol' => TownLead.patrol,
        'navigate' || 'play-recording' => TownLead.behavior,
        _ => TownLead.nobody,
      });
    }
    theatre.apply(StageEvent(now, event.npc, event.kind, event.values));
  }

  void _leads(TownLead next) {
    final void Function(int? tick)? then = _then;
    _then = null;
    _run = null;
    _ridden = null;
    lead = next;
    town.engine.replaced(this);
    if (next != TownLead.schedule) then?.call(null);
  }

  TheatreWay? _way(StageEvent event, Place from) {
    final RouteRun? run = switch (event.kind) {
      'resume-patrol' => _known.patrolFrom(from),
      'navigate' => _known.runOf(town.find(DocumentKind.route, '${event.values['route']}'), from),
      _ => null,
    };
    if (run == null) return event.kind == 'navigate' ? null : _known.way(event, from);
    if (!run.order.endless) run.plan(until: RouteRun.longest);
    _run = run;
    _walked = 0;
    T seen<T>(T Function(double tick) read) {
      run.plan(until: _walked + 2);
      return read(_walked.toDouble());
    }

    return TheatreWay(
      (double _) => seen(run.placeAt),
      look: (double _) => seen(run.lookAt),
      lasts: run.order.endless || lead == TownLead.patrol ? null : run.length,
    );
  }

  /// Ticks until it gets where it goes; null when it never does.
  int? get arrivesIn => theatre.ends == null ? null : math.max(0, theatre.ends! - now);

  void _goTo(Place goal, double speed) => theatre.lead(now, NpcTheatre.straightWay(theatre.placeAt(now.toDouble()), goal, speed / 20));

  /// Somebody who sits on it takes it to [to].
  void ride(Place to) {
    if (lead != TownLead.rider) {
      _leads(TownLead.rider);
      theatre.lead(now, TheatreWay((double _) => _ridden ?? to));
    }
    _ridden = to - Place(0, lift, 0);
  }

  /// Who sat on it has got off.
  void free() {
    if (lead != TownLead.rider) return;
    final Place at = _ridden!;
    _leads(TownLead.nobody);
    theatre.lead(now, TheatreWay((double _) => at, lasts: 0));
    if (npc.route != null) takes(StageEvent(now, key, 'resume-patrol', const <String, Object?>{}));
  }

  /// A click stops its patrol, where the route says so.
  void clicked() {
    if (_pause case final RoutePause pause when pause.onClick && lead == TownLead.patrol) _clock = _clock.pause(pause, now);
  }

  // --- the schedule ----------------------------------------------------------------

  @override
  JsonMap get file => theatre.file;
  @override
  set file(JsonMap next) => theatre.change(now, next);

  @override
  void walk(Place goal, double speed, void Function(int? tick) then) {
    _leads(TownLead.schedule);
    _then = then;
    _goTo(goal, speed);
  }

  @override
  void look(Place at) => theatre.apply(
    StageEvent(now, key, 'look', <String, Object?>{
      'at': <double>[at.x, at.y, at.z],
    }),
  );

  @override
  void command(String command) => town.happens(StageEvent(town.tick, key, 'command', <String, Object?>{'as': 'console', 'command': command}));

  // --- from tick to tick -------------------------------------------------------------

  /// How often what no longer shows is dropped.
  static const int _forgets = 400;

  void step() {
    if (!alive) return;
    if (now % _forgets == 0) theatre.forget(now - _forgets ~/ 2);
    schedule?.step(now, time: town.time.floor(), storm: town.storm);
    if (_run case final RouteRun run) {
      _walk(run);
    } else if (theatre.ends case final int end when end <= now && _going) {
      _arrives();
    }
    _homewards();
    stand();
    for (final FinishedClip each in rig?.tickAt(now).finished ?? const <FinishedClip>[]) {
      town.fires(this, 'animation_finished', fits: (JsonMap trigger) => trigger['animation'] == null || trigger['animation'] == each.animation);
    }
  }

  bool get _going => lead == TownLead.behavior || lead == TownLead.schedule || lead == TownLead.home;

  void _arrives() {
    final void Function(int? tick)? then = _then;
    final TownLead before = lead;
    lead = TownLead.nobody;
    _then = null;
    then?.call(now);
    if (before == TownLead.behavior) town.fires(this, 'waypoint', fits: (JsonMap trigger) => trigger['waypoint'] == null);
  }

  void _walk(RouteRun run) {
    if (lead == TownLead.patrol) {
      if (now % patrolWakeTicks == 0) _asleep = place.flatDistance(town.feet) > townViewDistance;
      if (_pause case final RoutePause pause when pause.playerRange > 0 && _clock.checkDue(now)) {
        _clock = _clock.checked(now);
        if (!hides && distance <= pause.playerRange) _clock = _clock.pause(pause, now);
      }
      if (held) return;
    }
    _walked++;
    run.plan(until: _walked + 2);
    for (final int point in run.arrivedAt(_walked)) {
      town.fires(
        this,
        'waypoint',
        context: <String, Object?>{'waypoint': point},
        fits: (JsonMap trigger) => trigger['waypoint'] == null || trigger['waypoint'] == point,
      );
    }
    if (run.length case final int length when run.back == null && _walked >= length) {
      _run = null;
      lead = TownLead.nobody;
    }
  }

  void _homewards() {
    final TownHome? home = _home;
    if (home == null || !home.due(now, place - Place(0, lift, 0), idle: lead == TownLead.nobody && town.tick - _fought >= fightTicks)) return;
    if (home.walks) {
      _leads(TownLead.home);
      _goTo(home.place, MovementSettings.of(npc.json).speed ?? homeSpeed);
    } else {
      takes(
        StageEvent(now, key, 'teleport', <String, Object?>{
          'target': 'npc',
          'at': <double>[home.place.x, home.place.y, home.place.z],
          'yaw': home.yaw ?? npc.look.yawDeg,
          'pitch': home.pitch ?? npc.look.pitchDeg,
        }),
      );
    }
  }

  /// How it stands [part] of a tick after the present one.
  ActorStand stand([double part = 0]) {
    final Place up = Place(0, lift, 0) + theatre.home;
    final bool looks = !hides && (attention?.admits(town.player.permitted) ?? true);
    return actor.at(
      now + part,
      clock: now + part,
      idles: false,
      viewer: looks ? town.eye - up : null,
      others: town.eyesNear(this).map((Place each) => each - up),
      tall: tall,
      mob: mob,
    );
  }

  /// The player hits it with an empty hand.
  HitOutcome hit() {
    final HitOutcome outcome = health.hit(town.tick.toDouble());
    if (outcome == HitOutcome.nothing) return outcome;
    _fought = town.tick;
    if (outcome == HitOutcome.dies) {
      died = town.tick;
    } else {
      theatre.apply(StageEvent(now, key, 'animate', const <String, Object?>{'animation': 'hurt'}));
    }
    return outcome;
  }
}
