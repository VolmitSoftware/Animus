import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../frame/editor_scope.dart' hide Place;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/effect_place.dart';
import '../../logic/motion/look_close.dart' show eyeOf;
import '../../logic/motion/place.dart';
import '../../logic/npc/boss_bar.dart';
import '../../logic/npc/npc_health.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/rig_sampler.dart' show BonePose;
import '../../mc/npc/npc_picture.dart';
import '../../mc/theatre/event_effects.dart';
import '../../mc/theatre/npc_actor.dart';
import '../../mc/theatre/npc_theatre.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/stage/playback.dart';
import 'npc_script.dart';
import 'npc_subject.dart';

/// How the NPC stands at a moment of what a click does.
typedef ScriptMoment = ({NpcSubject npc, BodyMotion motion, Map<String, BonePose>? bones, bool gone});

/// The last click on the NPC of a stage: what it does while the clock runs, and
/// what it left after that.
final class ScriptPlay {
  ScriptPlay(this._editor, {required this.touch, required this.changed}) {
    clock.addListener(touch);
  }

  final Editor _editor;

  /// Asks for a picture.
  final void Function() touch;

  /// Runs when something else plays, or a window has gone.
  final void Function() changed;

  final Playback clock = Playback(length: 0);

  NpcScript? _now;
  NpcScript? get now => _now;

  NpcHealth? _health;
  Object? _healthOf;
  int _presses = 0;
  final Set<StageEvent> _closed = Set<StageEvent>.identity();

  bool _over = false;

  /// How far away the player stands, in blocks.
  static const double _reach = 3;

  /// Ticks in which it turns from where it looked to where the script has it.
  static const double _turns = 5;

  bool get ended => !clock.playing && clock.tick >= (clock.length ?? 0);

  Map<String, JsonMap> get _quests => <String, JsonMap>{
    for (final AnimusDocument each in _editor.store.workspace?.documents ?? const <AnimusDocument>[])
      if (each.kind == DocumentKind.quest) each.id: asMap(each.json),
  };

  /// What a click can do to [npc].
  bool answers(NpcSubject npc) => NpcScript.answers(npc, find: windowsOf(_editor), quests: _quests);

  NpcHealth _healthNow(NpcSubject npc) {
    if (!identical(npc.json, _healthOf)) {
      _healthOf = npc.json;
      _health = NpcHealth(npc.json);
    }
    return _health!;
  }

  /// The boss bar of [npc] with the health it has left.
  StageEvent? barOf(NpcSubject npc) {
    final NpcHealth health = _healthNow(npc);
    return bossBarEvent(npc.json, health: health.left, maximum: health.most);
  }

  /// Clicks on [npc]. False when nothing answers.
  bool press(NpcSubject npc, {required bool attack}) {
    HitOutcome hit = HitOutcome.nothing;
    if (attack) hit = _healthNow(npc).hit(DateTime.now().millisecondsSinceEpoch / millisecondsPerTick);
    final NpcScript? next = NpcScript.click(
      npc,
      attack: attack,
      find: windowsOf(_editor),
      names: _editor.actions.nameOf,
      quests: _quests,
      hit: hit,
      health: hit == HitOutcome.nothing ? null : _health!.words(guiPlainText(asString(npc.json['name']) ?? '')),
      seed: 7 + _presses,
    );
    if (next == null) return false;
    // The one who sits there gets off.
    if (next.sits && (_now?.sits ?? false)) {
      drop();
      changed();
    } else {
      _begin(next);
    }
    return true;
  }

  void answer(int option) => _begin(_now!.answer(option));

  /// All of it is there at once for somebody who wants to see less motion.
  void _begin(NpcScript next) {
    _presses++;
    _over = false;
    final bool still = _editor.host.page.reducedMotion;
    if (next.begins == 0) _closed.clear();
    _now = next;
    clock
      ..refit(length: next.length.toDouble(), marks: next.marks)
      ..seek(still ? next.length.toDouble() : next.begins.toDouble());
    if (!still && next.length > 0) clock.play(_editor.window);
    changed();
  }

  /// The clock of the stage goes with that of the click, and on by itself
  /// after its end.
  void lead(StageClock stage) {
    final bool over = _now == null || ended;
    stage.rate = over ? 1 : 0;
    if (_now != null && !(over && _over)) stage.seek(clock.tick);
    _over = over;
  }

  /// It stands there as its file has it.
  void drop() {
    if (_now == null) return;
    _now = null;
    clock.refit(length: 0);
  }

  /// Ticks until it comes back from its death; null when it does not.
  int? get returnsAfter => _health?.returnsAfter;

  /// The window that the player has open.
  StageEvent? get open => switch (_now?.openAt(clock.tick)) {
    final StageEvent event when !_closed.contains(event) => event,
    _ => null,
  };

  void close() {
    if (open case final StageEvent event) _closed.add(event);
    changed();
  }

  void dispose() => clock.dispose();

  static final Expando<NpcSubject> _subjects = Expando<NpcSubject>('clicked');

  NpcSubject _subjectOf(NpcSubject npc, JsonMap definition) => identical(definition, npc.json) ? npc : _subjects[definition] ??= NpcSubject(npc.id, definition, npc.files);

  /// How it stands at [now] of the clock that [lead] led. [rest] is what it
  /// does by itself, with its feet at their place; [viewer] is the eye of the
  /// player.
  ScriptMoment? at(double now, {required BodyMotion rest, required double tall, required Place viewer, required bool mob}) {
    final NpcScript? script = _now;
    if (script == null) return null;
    final double tick = clock.tick;
    final NpcAct act = script.theatre.at(tick);
    final NpcSubject npc = _subjectOf(script.npc, act.definition);
    final BodyMotion own = motionOf(npc.look);
    BodyMotion motion = act.on(rest.copyWith(pose: own.pose)).copyWith(speech: act.speech ?? rest.speech, death: script.deathAt(tick));
    final Place eye = eyeOf(rest.place, tall), way = viewer - eye;
    final ActorStand stand = script.actor.at(
      tick,
      clock: now,
      idles: ended,
      // The actor counts from its own feet.
      viewer: eyeOf(Place.zero, tall) + (way.length <= _reach ? way : way * (_reach / way.length)),
      tall: tall,
      mob: mob,
    );
    motion = motion.copyWith(walkPhase: stand.walkPhase, walkSpeed: stand.walkSpeed);
    if (script.turns) {
      final double share = (now / _turns).clamp(0, 1).toDouble();
      double turned(double from, double to) => from + wrapDegrees(to - from) * share;
      motion = motion.copyWith(
        place: rest.place + stand.place,
        bodyYaw: turned(rest.bodyYaw, stand.body),
        headYaw: turned(rest.headYaw, stand.head),
        headPitch: rest.headPitch + (stand.pitch - rest.headPitch) * share,
      );
    }
    return (npc: npc, motion: motion, bones: script.rig?.posesAt(now), gone: script.goneAt(tick));
  }

  /// What the events leave around a body with its feet at [feet].
  List<StageThing> effects(double tick, {required Place feet, required Place home, required double wide, required double tall, required Place viewer}) {
    final NpcScript? script = _now;
    if (script == null) return const <StageThing>[];
    final Vector3 size = Vector3(wide, tall, wide);
    Vector3 source(StageEvent event) {
      if (event.values['atPlayer'] != null) return vectorOf(viewer) - const Vector3(0, .7, 0);
      if (NpcTheatre.placeOf(event.values['at']) case final Place at) {
        final Place away = at - script.theatre.home;
        return vectorOf(home + (away.length <= NpcActor.near ? away : away * (NpcActor.near / away.length)));
      }
      return vectorOf(effectPlace(feet, tall, height: asDouble(event.values['height'])));
    }

    return <StageThing>[
      for (final (int index, StageEvent event) in script.events.indexed)
        if (event.tick <= tick && event.tick > tick - effectLength(event)) ...eventEffects(event, key: 'script/$index', at: source(event), size: size),
      if (script.hit == HitOutcome.dies && tick >= BodyMotion.deathTicks) _puffs(vectorOf(feet), size),
    ];
  }

  static const int _puffCount = 20;

  /// `LivingEntity.makePoofParticles`.
  static StageThing _puffs(Vector3 feet, Vector3 size) => ParticleSource(
    'script/puffs',
    type: 'poof',
    seed: 1,
    until: BodyMotion.deathTicks + 1,
    births: (int tick) {
      if (tick != BodyMotion.deathTicks) return const <ParticleBirth>[];
      final math.Random random = math.Random(1);
      double wide() => random.nextDouble() * 2 - 1;
      double drift() => math.sqrt(-2 * math.log(1 - random.nextDouble())) * math.cos(2 * math.pi * random.nextDouble()) * .02;
      return <ParticleBirth>[
        for (int each = 0; each < _puffCount; each++)
          if (Vector3(drift(), drift(), drift()) case final Vector3 way) ParticleBirth(feet + Vector3(wide() * size.x, random.nextDouble() * size.y, wide() * size.z) - way * 10, way),
      ];
    },
  );
}
