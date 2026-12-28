import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../frame/editor_scope.dart' hide Place;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/text_animation.dart' show workspaceAnimations;
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/look_close.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/resting.dart';
import '../../logic/npc/gaze.dart';
import '../../logic/npc/npc_health.dart' show HitOutcome;
import '../../logic/npc/npc_ranges.dart';
import '../../logic/npc/route_model.dart' show RouteSpec;
import '../../logic/quest/quest_marks.dart' show QuestMark;
import '../../logic/rig_sampler.dart' hide Vector3;
import '../../logic/terrain/terrain_path.dart' show terrainRoutePath;
import '../../mc/assets/mc_tint.dart';
import '../../mc/gui/holo_things.dart' show HoloPicture;
import '../../mc/npc/bound_hologram.dart';
import '../../mc/npc/figure_drawing.dart' show UndrawnItem;
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_marks.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_seat.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../mc/npc/touched_parts.dart';
import '../../mc/rigs/mc_rigs.dart' show mcMannequin;
import '../../mc/npc/route_lines.dart';
import '../../mc/npc/spell_sparks.dart';
import '../../mc/scene/figure_models.dart';
import '../../mc/terrain/ground_voxels.dart';
import '../../mc/theatre/sample_person.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../model/server_binding.dart' show jsonEquals;
import '../../host/slots.dart' show StagePoint;
import '../../mc/npc/npc_neighbours.dart' show NpcNeighbour;
import '../../parts/gui/head_skins.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/stage/clip_play.dart';
import '../../parts/stage/live_position.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_neighbours.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../parts/stage/stage_turn.dart';
import '../../services/terrain/terrain_client.dart' show TerrainLivePosition;
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import 'npc_mount.dart';
import 'npc_script.dart' show NpcScript;
import 'npc_subject.dart';
import 'script_play.dart';
import 'worn_skin.dart';

/// What shows around a figure. One for the whole page, so the choice stays
/// when another file opens.
final class StageLayers {
  StageLayers._();

  static final Expando<StageLayers> _all = Expando<StageLayers>('layers');

  static StageLayers of(Editor editor) => _all[editor] ??= StageLayers._();

  bool terrain = true, route = true, nearby = true, hitBox = false, ranges = false;

  /// A player beside the figure to see how big it is. Without a choice one is
  /// there for the bodies that are much smaller or bigger.
  bool? beside;

  /// Blocks around the figure, for the terrain and for who is near.
  int radius = 16;
}

/// What the character on the start page does: it looks at the pointer, or
/// around without one, and its body stays.
const double _neck = 50;

LookClose _attention(double yaw) => LookClose(
  range: 64,
  headOnly: true,
  turnRate: const (yaw: 12, pitch: 8),
  randomLook: RandomLook(yaw: (yaw - _neck, yaw + _neck), pitch: const (-8, 12)),
);

/// One NPC on a stage: its body with skin, rig and animation, the land it
/// stands on, its route, and the others around it.
final class NpcFigure {
  /// [alone] leaves out everything but the body. An [attentive] one looks at
  /// the [pointer]. [marksEdits] shows for a moment what an edit has touched.
  NpcFigure(this._editor, this._changed, {this.alone = false, this.attentive = false, this.marksEdits = false}) {
    _editor.skins.addListener(_skins);
    if (!alone) {
      _terrain = StageTerrain(_editor.models, _around, radius: layers.radius)..on = layers.terrain;
      _live = LivePosition(_editor.host.page, _around);
    }
    player.addListener(_played);
    stage.moment = _moment;
    if (!alone) StageTurn.of(_editor).addListener(_turnTo);
  }

  final Editor _editor;

  /// Runs when what is said about the figure has changed. A frame of an
  /// animation is no such change.
  final void Function() _changed;
  final bool alone, attentive, marksEdits;

  /// The parts that the last edit touched, and until when they are marked.
  Set<String> _edited = const <String>{};
  double _editedUntil = 0;
  static const double _marked = 20;

  /// Where the pointer is on the stage, while it is there.
  StagePoint? pointer;

  final Gaze _gaze = Gaze();
  LookClose? _look;

  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id));
  late final WornSkin skin = WornSkin(_editor, _skins);
  late final StageNeighbours near = StageNeighbours(_editor.skins);
  late final NpcMount _mount = NpcMount(_editor, _skins);

  /// What the last click did.
  late final ScriptPlay script = ScriptPlay(_editor, touch: stage.touch, changed: _acts);

  /// The time of what goes on by itself. The clock of the stage goes back with
  /// the script, this one never does.
  double _life = 0, _last = 0;

  /// What plays on its rig.
  final Playback player = Playback();
  late final ClipPlay _clips = ClipPlay(player);
  StageTerrain? _terrain;
  LivePosition? _live;
  NpcSubject? _npc;
  NpcPicture? _picture, _carrier;
  NpcRig? _rig;
  BoundHologram? _hologram;
  Clip? _clip, _idle, _ended;
  NpcSkinChoice _skin = NpcSkinChoice.steve;
  FigureModels? _models;
  bool _playing = false, _composing = false, _shows = false;

  /// The animation it does, or null while it stands in its rest pose.
  String? animation;

  /// An animation that plays once has ended, so it is idle again.
  bool get backToIdle => _ended != null;

  /// What it says, and the last thing it said, whose room stays free.
  String? _speech, _spoken;

  /// Puts [line] over the figure; null takes it away.
  void say(String? line) {
    if (line == _speech) return;
    _speech = line;
    if (line != null) _spoken = line;
    if (_npc == null) return;
    _compose();
    if (line != null) _aim();
  }

  StageLayers get layers => StageLayers.of(_editor);
  StageTerrain? get terrain => _terrain;

  /// Where the server says a spawned one is now.
  TerrainLivePosition? get live => _live?.at;
  NpcPicture? get picture => _picture;
  NpcSubject? get npc => _npc;
  Clip? get clip => _clip;

  void dispose() {
    _editor.skins.removeListener(_skins);
    StageTurn.of(_editor).removeListener(_turnTo);
    _terrain?.dispose();
    _live?.dispose();
    player.dispose();
    script.dispose();
  }

  /// Shows [npc]. The view stays, but goes to a new one. True when the
  /// picture is another than before.
  bool show(NpcSubject npc) {
    final NpcSubject? old = _npc;
    final bool other = old?.id != npc.id;
    if (old == null || other || !jsonEquals(old.json, npc.json)) script.drop();
    if (marksEdits && old != null && !other && !stage.calm) {
      if (touchedParts(old.json, npc.json) case final Set<String> parts when parts.isNotEmpty) {
        _edited = parts;
        _editedUntil = _life + _marked;
      }
    }
    if (old != null && !other && old.looksLike(npc)) {
      _npc = npc;
      if (!attentive) _look = LookClose.of(_turns(npc).json);
      final bool moved = _places(npc);
      if (moved) _compose();
      return moved;
    }
    _npc = npc;
    _look = attentive ? _attention(npc.look.yawDeg) : LookClose.of(_turns(npc).json);
    _pictures.files = npc.files;
    if (other || !identical(old?.rig, npc.rig) || !identical(old?.files?.resources, npc.files?.resources)) {
      _rig = rigOf(npc);
    }
    if (other || !identical(old?.hologram?.json, npc.hologram?.json) || old?.hologram?.offset != npc.hologram?.offset) {
      _hologram = switch (npc.hologram) {
        (:final String id, :final JsonMap json, :final Place? offset) => BoundHologram(
          id,
          json,
          offset: offset,
          find: windowsOf(_editor),
          animations: workspaceAnimations(npc.files?.documents ?? const <AnimusDocument>[]),
        ),
        null => null,
      };
    }
    _idle = switch (_idleId) {
      final String id => npc.clip(id),
      null => null,
    };
    if (other) {
      _spoken = _speech;
      _clips.clear();
      _ended = null;
      // The server plays it as soon as the rig is there.
      animation = _idle?.id;
      _play(_idle);
      _shows = true;
      if (_idle != null) player.open(_editor.window, still: _editor.host.page.reducedMotion);
      _shows = false;
    } else if (animation != null) {
      final Clip? clip = npc.clip(animation!);
      if (clip == null) animation = null;
      _play(clip, keeps: true);
    }
    _places(npc);
    skin.moved(npc);
    _skin = skin.choose(npc);
    _mount.show(npc.mount);
    _compose();
    _aim(fresh: other);
    return true;
  }

  /// Takes [clip] from its start, at rest, or where the playhead is.
  void _play(Clip? clip, {bool keeps = false}) {
    _clip = clip;
    if (!keeps || clip == null) player.seek(0);
    player.refit(length: clip?.durationTicks, loops: clip?.loop == LoopMode.loop, turns: clip?.loop == LoopMode.pingpong);
  }

  /// Picks the animation [id], at rest; null is the rest pose.
  void pick(String? id) {
    script.drop();
    animation = id;
    _ended = null;
    _play(id == null ? null : _npc!.clip(id));
    _compose();
    _aim();
    _changed();
  }

  String? get _idleId => asString(asMap(asMap(_npc?.rig?.json)['animations'])['idle']);

  /// A click of the player on it. False when nothing answers that.
  bool click({required bool attack}) => script.press(_npc!, attack: attack);

  /// Another script has begun, or this one goes on.
  void _acts() {
    final NpcScript? now = script.now;
    if (now != null) {
      if (now.bubble case final String said) _spoken = said;
      if (now.bubble != null || now.theatre.goes || now.hit == HitOutcome.dies) _aim();
    }
    _compose();
    _changed();
  }

  /// Whether somebody can see it. A server is not asked where an NPC walks
  /// while nobody looks.
  void seen(bool inSight) {
    final LivePosition? live = _live;
    if (live == null || live.seen == inSight) return;
    live.seen = inSight;
    if (inSight) live.wake();
  }

  /// The server goes back to the idle animation after one that plays once.
  void _toIdle() {
    final Clip? idle = _idle;
    if (idle == null || idle.id == animation) return;
    _ended = _clip;
    animation = idle.id;
    _play(idle);
    player.play(_editor.window);
  }

  void _played() {
    if (_npc case final NpcSubject npc?) {
      _bonesNow();
      _clips.pass(stage.clock.ticks, feet: _feet(npc), tall: _picture?.height ?? 1.8);
    }
    stage.touch();
    if (player.playing == _playing) return;
    _playing = player.playing;
    if (!_playing && _clip?.loop == LoopMode.once && player.tick >= _clip!.durationTicks) _toIdle();
    if (!_shows) _changed();
  }

  void _skins() {
    final NpcSubject? npc = _npc;
    if (npc == null) return;
    final bool nearer = _places(npc);
    _mount.show(npc.mount);
    if (skin.moved(npc) || nearer) {
      _skin = skin.choose(npc);
      _changed();
    }
    _compose();
  }

  /// A player stands beside it, by choice or for its size.
  bool get beside {
    if (alone) return false;
    final double tall = _picture?.height ?? 1.8;
    return layers.beside ?? (tall < _small || tall > _big);
  }

  static const double _small = 1.2, _big = 2.6;

  void setBeside(bool value) {
    layers.beside = value;
    _compose();
    _aim();
    _changed();
  }

  void setRanges(bool value) {
    layers.ranges = value;
    _changed();
  }

  void setHitBox(bool value) {
    layers.hitBox = value;
    _compose();
    _changed();
  }

  List<NpcRange> _ranges = const <NpcRange>[];

  /// The distances that have a ring on the ground.
  List<NpcRange> get ranges => _ranges;
  set ranges(List<NpcRange> next) {
    if (next.length == _ranges.length && next.indexed.every(((int, NpcRange) each) => each.$2.path == _ranges[each.$1].path && each.$2.blocks == _ranges[each.$1].blocks)) return;
    _ranges = next;
    if (_npc != null) _compose();
  }

  /// A place on a ring, and the distance under a place on the stage.
  Vector3 ringAt(double yaw, double blocks) => rangePoint(_feet(_npc!), yaw, blocks);
  double blocksAt(double x, double y) => rangeTo(_feet(_npc!), stage.camera.eye.rayThrough(x, y, stage.widthPx, stage.heightPx));

  bool _handle = false;

  /// Shows on the ground which way it faces, for a handle to be put there.
  set handle(bool value) {
    if (value == _handle) return;
    _handle = value;
    if (_npc != null) _compose();
  }

  /// It plays what a click started, or is away.
  bool get busy => script.clock.playing || (script.now?.goneAt(script.clock.tick) ?? false);

  void _turnTo(double turn) {
    if (_npc case final NpcSubject npc) stage.turnTo(_turns(npc).look.yawDeg + turn);
  }

  /// The colour of the marks on the stage.
  int accent = mcTintNone;

  /// Where the end of the arc on the ground is, and the yaw it would have
  /// under a place on the stage.
  Vector3 get tip => facingTip(_feet(_npc!), yaw: _npc!.look.yawDeg, width: _picture?.width ?? 0);
  double facingAt(double x, double y) => facingTo(_feet(_npc!), stage.camera.eye.rayThrough(x, y, stage.widthPx, stage.heightPx));

  void setTerrain(bool value) {
    layers.terrain = value;
    _terrain?.toggle(value);
  }

  void setRadius(int value) {
    layers.radius = value;
    _terrain?.setRadius(value);
    _around();
  }

  void setRoute(bool value) {
    layers.route = value;
    _around();
  }

  void setNearby(bool value) {
    layers.nearby = value;
    _around();
  }

  /// The land, the place of the living one or a layer has changed.
  void _around() {
    final NpcSubject? npc = _npc;
    // Asking for the land here can answer at once.
    if (npc == null || _composing) return;
    final Vector3 before = _feet(npc);
    _places(npc);
    _compose();
    if (_feet(npc) != before) _aim();
    _changed();
  }

  TerrainLivePosition? _here(NpcSubject npc) => live?.world == npc.world ? live : null;

  JsonMap? _route(NpcSubject npc) => alone || !layers.route ? null : npc.route;

  /// Asks for the land and counts who is near. True when those changed.
  bool _places(NpcSubject npc) {
    final StageTerrain? terrain = _terrain;
    if (terrain == null) return false;
    _composing = true;
    final NpcSubject goes = _turns(npc);
    _live!.follow(goes.spawned && terrain.on ? goes.id : null);
    final TerrainLivePosition? here = _here(npc);
    final JsonMap? route = _route(npc);
    terrain.show(
      npc.world,
      Vector3(npc.home.$1, npc.home.$2, npc.home.$3),
      path: terrainRoutePath(route == null ? null : RouteSpec(route), home: npc.home, live: here == null ? null : (here.x, here.y, here.z)),
    );
    final bool moved = near.update(
      entries: layers.nearby ? entries : null,
      without: <String>{npc.id, ?npc.mount?.id},
      world: npc.world,
      home: npc.home,
      radius: layers.radius,
      skin: _skinOf,
      look: _lookOf,
      onSkin: _skins,
    );
    _composing = false;
    return moved;
  }

  DocumentSummary? _skinOf(String id) => _editor.store.libraryEntry(DocumentKind.skin, id)?.summary;

  static final Expando<NpcLook> _looks = Expando<NpcLook>('looks');

  /// How another NPC looks by its file, when that is here.
  NpcLook? _lookOf(String id) {
    final AnimusDocument? file = _editor.store.document(DocumentKind.npc, id);
    return file == null ? null : _looks[file] ??= NpcSubject(id, asMap(file.json), _editor.store.workspace).look;
  }

  /// Who else the server has. Files of a folder say little about who is there.
  List<LibraryEntry>? get entries => _editor.store.workspace?.server == null ? null : _editor.store.library(DocumentKind.npc);

  /// The place in the world where the stage has its zero: the corner of the
  /// block it stands in, and without land the height of its feet.
  Vector3 _origin(NpcSubject npc) =>
      Vector3(npc.home.$1.floorToDouble(), _terrain?.ground == null ? npc.home.$2 : npc.home.$2.floorToDouble(), npc.home.$3.floorToDouble());

  Vector3 _feet(NpcSubject npc) {
    final TerrainLivePosition? here = _here(npc);
    return (here == null ? Vector3(npc.home.$1, npc.home.$2, npc.home.$3) : Vector3(here.x, here.y, here.z)) - _origin(npc);
  }

  /// The bones of the rig at the playhead, or at a [tick] of the clip.
  Map<String, BonePose>? _bonesNow([double? tick]) {
    final Rig? rig = _rig?.rig;
    if (rig == null) return null;
    final Clip? clip = _clip;
    return tick == null ? _clips.poses(rig, clip, idle: _idle, before: _ended) : sampleRig(rig, <Layer>[if (clip != null) Layer(clip)], 0, tick);
  }

  /// Who turns: the server turns a rider with what carries it.
  static NpcSubject _turns(NpcSubject npc) => npc.mount ?? npc;

  /// Head and body at [ticks], by whom it looks at.
  Turned _turned(NpcSubject npc, double ticks) {
    final NpcLook look = _turns(npc).look;
    final Vector3 feet = _feet(npc), eye = feet + Vector3(0, ((_carrier ?? _picture)?.height ?? 1.8) * 0.8, 0), origin = _origin(npc);
    final Turned turned = _gaze.at(
      ticks,
      home: (yaw: look.yawDeg, pitch: look.pitchDeg),
      look: hungBodies.contains(look.type) ? null : _look,
      mob: !look.isPlayer && look.type != mcMannequin,
      eye: Place(eye.x, eye.y, eye.z),
      viewer: _viewer(eye),
      others: <Place>[for (final NpcNeighbour each in near.near.shown) Place(each.place.x - origin.x, each.place.y - origin.y + 1.44, each.place.z - origin.z)],
      most: attentive ? _neck : null,
    );
    return displayBodies.contains(look.type) ? (body: turned.head, head: turned.head, pitch: turned.pitch) : turned;
  }

  /// Who looks at the figure stands where the view is; on the start page it is
  /// the pointer, somewhat before the figure's [eye].
  Place? _viewer(Vector3 eye) {
    final Eye camera = stage.camera.eye;
    Vector3 at = camera.place;
    if (attentive) {
      final StagePoint? pointer = this.pointer;
      if (pointer == null || stage.widthPx <= 0) return null;
      at = camera.rayThrough(pointer.x, pointer.y, stage.widthPx, stage.heightPx).at((eye - camera.place).length * 0.6);
    }
    return Place(at.x, at.y, at.z);
  }

  /// Whether the figure or a text over it is under [point].
  bool isAt(StagePoint point) {
    final StageHit? hit = stage.pick(point.x, point.y);
    return hit != null && (hit.key == 'npc' || hit.key.startsWith('npc/'));
  }

  /// How it stands. A [tick] is one of its clip while nothing else goes on.
  (NpcPicture, NpcPicture?) _at(double ticks, {double? tick, String? speech, Turned? turned}) {
    final NpcSubject npc = _npc!;
    NpcSubject seen = npc;
    final Vector3 feet = _feet(npc);
    BodyMotion motion = motionOf(npc.look)
        .copyWith(place: placeOf(feet), bodyYaw: turned?.body, headYaw: turned?.head, headPitch: turned?.pitch, speech: speech ?? _speech);
    Map<String, BonePose>? bones;
    if (tick == null) {
      final ScriptMoment? moment = script.at(
        stage.clock.ticks,
        rest: motion,
        tall: _picture?.height ?? 1.8,
        viewer: _viewer(feet) ?? Place.zero,
        mob: !npc.look.isPlayer && npc.look.type != mcMannequin,
      );
      if (moment != null) {
        seen = moment.npc;
        motion = moment.motion;
        bones = moment.bones;
      }
    }
    if (npc.mount case final NpcSubject mount) {
      final double yaw = turned?.body ?? mount.look.yawDeg;
      motion = motion.copyWith(
        place: placeOf(seatOn(mount.look, feet, yaw) ?? feet),
        pose: NpcPose.sitting,
        bodyYaw: yaw,
        headYaw: yaw,
        headPitch: npc.look.pitchDeg,
      );
    } else if (motion.pose == NpcPose.sitting) {
      motion = _seated(motion);
    }
    return (
      npcWithRig(
        seen.look,
        motion,
        models: stage.figures,
        skin: identical(seen, npc) ? _skin : skin.choose(seen),
        time: ticks,
        rig: _rig,
        bones: bones ?? _bonesNow(tick),
        faint: !alone,
      ),
      _mount.at(feet, turned, models: stage.figures, time: ticks),
    );
  }

  /// Sits it on the block under it; a stair also turns it.
  BodyMotion _seated(BodyMotion motion) {
    final Ground? land = _terrain?.ground;
    final RestSeat seat = land == null ? (at: motion.place + const Place(0, 0.025, 0), yaw: null) : restSeat(motion.place, voxelsOf(land));
    return motion.copyWith(place: seat.at, bodyYaw: seat.yaw, headYaw: seat.yaw);
  }

  bool _moment(double ticks) {
    final NpcSubject? npc = _npc;
    if (npc == null) return false;
    final bool arrives = !identical(stage.figures, _models), waited = _picture?.waits ?? false;
    script.lead(stage.clock);
    final double now = stage.clock.ticks;
    _life += math.max(0, now - _last);
    _last = now;
    _compose();
    // Items and blocks are part of what the view holds.
    if (arrives || (waited && !_picture!.waits)) _aim(fresh: arrives && !stage.touched);
    return _look != null ||
        script.now != null ||
        _clips.left(now).isNotEmpty ||
        npc.mount != null ||
        beside ||
        !displayBodies.contains(npc.look.type) && !hungBodies.contains(npc.look.type) && npc.look.type != 'minecraft:armor_stand' ||
        near.near.shown.isNotEmpty;
  }

  void _compose() {
    final NpcSubject npc = _npc!;
    final double now = _life, played = stage.clock.ticks;
    final NpcScript? acts = script.now;
    final bool gone = acts != null && acts.goneAt(script.clock.tick);
    final Vector3 origin = _origin(npc);
    final FigureModels? models = _models = stage.figures;
    final Turned turned = _turned(npc, now);
    final (NpcPicture picture, NpcPicture? carrier) = _at(now, turned: turned);
    _picture = picture;
    _carrier = carrier;
    final JsonMap? route = _route(npc);
    stage
      ..land = _terrain?.ground
      ..reach = _terrain?.bounds
      ..stand(
        'npc',
        gone
            ? const <StageThing>[]
            : _life >= _editedUntil
            ? picture.things
            : <StageThing>[for (final StageThing each in picture.things) each is Figure && each.key == 'npc' ? markParts(each, _edited, accent) : each],
        undrawn: picture.undrawn,
      )
      ..stand('mount', carrier?.things ?? const <StageThing>[], undrawn: carrier?.undrawn ?? const <UndrawnItem>[])
      ..stand('events', _clips.left(played))
      ..stand(
        'spell',
        gone ? const <StageThing>[] : spellSparks('spell', npc.look, motionOf(npc.look).copyWith(place: placeOf(picture.feet), bodyYaw: turned.body)),
      )
      ..stand('route', route == null ? const <StageThing>[] : routeLines(RouteSpec(route), origin));
    if (alone) return;
    final Vector3 feet = _feet(npc);
    final HoloPicture? hologram = gone
        ? null
        : _hologram?.at(now, feet: picture.feet, height: picture.height, key: 'hologram', models: models, headSkin: _head);
    stage
      ..stand('hologram', hologram?.things ?? const <StageThing>[], undrawn: hologram?.undrawn ?? const <UndrawnItem>[])
      ..stand(
        'script',
        script.effects(
          played,
          feet: placeOf(picture.feet),
          home: placeOf(feet),
          wide: picture.width,
          tall: picture.height,
          viewer: _viewer(feet) ?? Place.zero,
        ),
      )
      ..stand('beside', _person(npc, now))
      ..stand('marks', gone ? const <StageThing>[] : _marks(npc));
    final double half = math.max(picture.width, 0.6) / 2;
    final List<Vector3> texts = stage.corners(picture.things.whereType<WorldText>(), yaw: stage.camera.eye.yaw);
    stage.stand(
      'near',
      near.things(
        origin: origin,
        models: models,
        time: now,
        view: stage.widthPx > 0 ? stage.view : null,
        subject: Bounds3(feet - Vector3(half, 0, half), feet + Vector3(half, picture.height, half)),
        texts: texts.isEmpty ? null : Bounds3.around(texts),
      ),
    );
  }

  String? _head(String player) => HeadSkins.of(_editor).of(player)?.textureId;

  static const NpcLook _player = NpcLook(type: 'minecraft:player', name: '', nameplateVisible: false);

  /// The player that shows how big it is, turned to it, or who sits on it.
  List<StageThing> _person(NpcSubject npc, double now) {
    final NpcPicture picture = _picture!;
    if (!picture.presentable) return const <StageThing>[];
    final Vector3 feet = _feet(npc), origin = _origin(npc);
    if (script.now?.sits ?? false) {
      final double yaw = _turned(npc, now).body;
      final Vector3? seat = seatOn(npc.look, picture.feet, yaw);
      if (seat != null) {
        return npcThings(
          _player,
          motionOf(_player).copyWith(place: placeOf(seat), pose: NpcPose.sitting, bodyYaw: yaw, headYaw: yaw),
          key: 'beside',
          models: stage.figures,
          time: now,
        );
      }
    }
    if (!beside) return const <StageThing>[];
    final BesideSpot? spot = besideSpot(
      feet,
      yaw: _turns(npc).look.yawDeg,
      width: math.max(math.max(picture.width, _carrier?.width ?? 0), _written(npc)),
      land: _terrain?.ground,
      others: <Vector3>[for (final NpcNeighbour each in near.near.shown) Vector3(each.place.x, each.place.y, each.place.z) - origin],
    );
    if (spot == null) return const <StageThing>[];
    final Facing? to = facingFrom(eyeOf(placeOf(spot.feet), 1.8), eyeOf(placeOf(picture.feet), picture.height));
    return samplePerson(spot.feet, key: 'beside', models: stage.figures, body: spot.yaw, pitch: to?.pitch ?? 0, tick: now);
  }

  /// How much room the texts take that a player beside it would stand in.
  double _written(NpcSubject npc) {
    if (identical(npc.look, _writtenOf)) return _writtenWide;
    _writtenOf = npc.look;
    final double yaw = npc.look.yawDeg + 160;
    double half = 0;
    for (final Vector3 corner in stage.corners(npcThings(npc.look, motionOf(npc.look), models: stage.figures).whereType<WorldText>(), yaw: yaw)) {
      if (corner.y < _personTall) half = math.max(half, math.sqrt(corner.x * corner.x + corner.z * corner.z));
    }
    // The texts may come closer to a player than the body does.
    return _writtenWide = math.min(half * 2 - 0.4, 3);
  }

  static const double _personTall = 2;
  NpcLook? _writtenOf;
  double _writtenWide = 0;

  List<StageThing> _marks(NpcSubject npc) {
    final NpcPicture picture = _picture!;
    final Vector3 feet = _feet(npc);
    final Ground? land = _terrain?.ground;
    return <StageThing>[
      if (land != null) ...footCross('marks/feet', feet, land),
      if (layers.hitBox && picture.width > 0 && !(npc.look.armorStand?.marker ?? false))
        ...hitBoxLines('marks/hit', picture.feet, width: picture.width, height: picture.height, colour: accent),
      for (final NpcRange each in _ranges) rangeRing('marks/${each.label}', feet, each.blocks, colour: accent),
      if (npc.offers) questMarkText('marks/quest', QuestMark.offer, picture.feet, picture.height),
      if (_handle && !busy) facingArc('marks/facing', feet, yaw: npc.look.yawDeg, width: picture.width, colour: accent),
    ];
  }

  /// Takes the view to the figure as it is over one round of what it does,
  /// with what carries it and who stands beside it.
  void _aim({bool fresh = false}) {
    final double yaw = _turns(_npc!).look.yawDeg + 160;
    final double length = _clip?.durationTicks ?? 0, step = math.max(2, length / 60);
    Iterable<Vector3> body(double tick) => stage.corners(
      _at(0, tick: tick, speech: _spoken).$1.things,
      yaw: yaw,
    );
    stage.aim(
      <Vector3>[
        for (double tick = 0; tick <= length; tick += step) ...body(tick),
        if (script.now?.way case final Iterable<Place> way)
          for (final Place each in way)
            for (final Vector3 corner in body(0)) corner + vectorOf(each),
        if (script.now?.hit == HitOutcome.dies)
          ...stage.corners(
            npcThings(
              _npc!.look,
              motionOf(_npc!.look).copyWith(place: placeOf(_feet(_npc!)), death: BodyMotion.deathTicks.toDouble()),
              skin: _skin,
            ),
            yaw: yaw,
          ),
        ...stage.corners(<StageThing>[
          ...?_carrier?.things,
          ...?_hologram?.at(0, feet: _picture!.feet, height: _picture!.height, key: 'hologram', models: stage.figures).things,
          ..._person(_npc!, 0),
          ..._marks(_npc!).whereType<WorldText>(),
        ], yaw: yaw),
      ],
      yaw: yaw,
      fresh: fresh,
    );
  }
}
