import 'package:block_stage/block_stage.dart';

import '../../frame/editor_scope.dart' hide Place;
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../mc/assets/mc_tint.dart' show mcTintNone;
import '../../mc/npc/npc_marks.dart' show rangeRing;
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../mc/rigs/mc_rigs.dart' show mcMannequin;
import '../../mc/scene/figure_models.dart';
import '../../mc/theatre/event_effects.dart';
import '../../mc/theatre/npc_actor.dart';
import '../../mc/theatre/npc_theatre.dart';
import '../../mc/theatre/sample_person.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_pictures.dart';
import '../preview/npc_subject.dart';
import '../preview/worn_skin.dart';
import 'test_play.dart';
import 'test_run.dart';

/// The NPC of a test, which acts out what the behavior does with it. The
/// player who started it stands where the view is. A behavior of the server
/// has no NPC, so its player is seen there.
final class TestStage {
  TestStage(this._editor, this.run) {
    stage.moment = _moment;
    _editor.skins.addListener(stage.touch);
  }

  final Editor _editor;
  final TestRun run;

  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id));
  late final WornSkin _skin = WornSkin(_editor, stage.touch);

  static const String key = 'npc';

  /// How far away the player stands, in blocks.
  static const double _reach = 3;

  /// The room over a name for what is said, two rows of it.
  static const double _rows = .6;

  static const double _turn = 160;

  /// Bodies that never move by themselves.
  static const Set<String> _still = <String>{
    'minecraft:block_display', 'minecraft:item_display', 'minecraft:text_display', 'minecraft:item_frame', 'minecraft:glow_item_frame', //
    'minecraft:painting', 'minecraft:armor_stand', 'minecraft:interaction', 'minecraft:marker',
  };

  TestPlay? _play;
  NpcRig? _rig;
  Object? _rigOf;
  FigureModels? _models;
  double _tall = 1.8, _wide = .6;

  double? _circle;

  /// How near somebody has to come for the test to start.
  set circle(double? blocks) {
    if (blocks == _circle) return;
    _circle = blocks;
    stage.touch();
  }

  /// The colour of the marks on the stage.
  int accent = mcTintNone;

  /// Whether the test had come to rest at the last picture.
  bool _rested = false;

  /// What the picture leaves out of the file.
  List<String> notes = const <String>[];

  void dispose() => _editor.skins.removeListener(stage.touch);

  void show(TestPlay play) {
    final TestPlay? old = _play;
    if (identical(old, play)) return;
    _play = play;
    final NpcSubject? npc = play.subject;
    _pictures.files = npc?.files;
    final (Object?, Object?) rig = (npc?.rig, npc?.files?.resources);
    if (rig != _rigOf) {
      _rigOf = rig;
      _rig = npc?.rig?.json is JsonMap ? NpcRig(npc!.rig!.json! as JsonMap, resources: npc.files!.resources, textureId: StagePictures.nameOf) : null;
    }
    _aim(fresh: old == null || old.subject?.id != npc?.id);
    stage.touch();
  }

  static final Expando<NpcSubject> _subjects = Expando<NpcSubject>('played');

  /// The NPC as the events have made it.
  NpcSubject _subjectOf(NpcSubject npc, JsonMap definition) =>
      identical(definition, npc.json) ? npc : _subjects[definition] ??= NpcSubject(npc.id, definition, npc.files);

  NpcPicture _npcAt(double tick, double now, {ActorStand? stand, String? speech}) {
    final TestPlay play = _play!;
    final NpcAct act = play.theatre.at(tick);
    final NpcSubject npc = _subjectOf(play.subject!, act.definition);
    final NpcSkinChoice skin = _skin.choose(npc);
    final BodyMotion rest = act.on(motionOf(npc.look));
    return npcWithRig(
      npc.look,
      stand == null
          ? rest.copyWith(speech: speech)
          : rest.copyWith(
              place: stand.place,
              bodyYaw: stand.body,
              headYaw: stand.head,
              headPitch: stand.pitch,
              walkPhase: stand.walkPhase,
              walkSpeed: stand.walkSpeed,
            ),
      key: key,
      models: stage.figures,
      skin: skin,
      time: now,
      rig: _rig,
      bones: play.rig?.posesAt(now),
    );
  }

  /// Along the line to the view, as near as a player who clicks.
  Place get _viewer {
    final Vector3 eye = Vector3(0, _tall * .85, 0), way = stage.camera.eye.place - eye;
    final Vector3 at = way.length <= _reach ? stage.camera.eye.place : eye + way * (_reach / way.length);
    return Place(at.x, at.y, at.z);
  }

  /// The clock of the stage goes with that of the test, and on by itself after
  /// its end.
  double _lead({required bool rests}) {
    final StageClock clock = stage.clock..rate = rests ? 1 : 0;
    if (!rests || !_rested || clock.ticks < run.tick) clock.seek(run.tick);
    _rested = rests;
    return clock.ticks;
  }

  bool _moment(double _) {
    final TestPlay? play = _play;
    if (play == null) return false;
    final bool rests = run.ended;
    final double tick = run.tick, now = _lead(rests: rests);
    final bool arrives = !identical(stage.figures, _models);
    _models = stage.figures;
    final NpcSubject? npc = play.subject;
    Place at = Place.zero;
    bool lives = true, waits = false;
    if (npc == null) {
      final double yaw = stage.camera.eye.yaw + 180;
      stage.stand(key, samplePerson(Vector3.zero, key: key, models: stage.figures, body: yaw, tick: now));
    } else {
      final String type = npc.look.type;
      final ActorStand stand = play.actor.at(tick, clock: now, idles: rests, viewer: _viewer, tall: _tall, mob: !npc.look.isPlayer && type != mcMannequin);
      at = stand.place;
      final NpcPicture picture = _npcAt(tick, now, stand: stand);
      _tall = picture.height;
      _wide = picture.width;
      waits = picture.waits;
      lives = !_still.contains(type);
      stage.stand(key, picture.things, undrawn: picture.undrawn);
    }
    final Vector3 size = Vector3(_wide, _tall, _wide);
    stage.stand('circle', <StageThing>[if (_circle case final double blocks when npc != null) rangeRing('circle', vectorOf(at), blocks, colour: accent)]);
    stage.stand('fx', effectsAt(now, play.events, key: 'fx', theatre: npc == null ? null : play.theatre, feet: at, size: size, viewer: _viewer));
    if (arrives) _aim(fresh: !stage.touched);
    return rests && lives || waits;
  }

  /// Takes the view to the figure wherever it walks, with room for its words.
  void _aim({bool fresh = false}) {
    final TestPlay play = _play!;
    final NpcSubject? npc = play.subject;
    if (npc == null) {
      notes = const <String>[];
      final List<StageThing> person = samplePerson(Vector3.zero, key: key, models: stage.figures);
      return stage.aim(
        stage.corners(person, yaw: _turn),
        yaw: _turn,
        fresh: fresh,
      );
    }
    final double yaw = npc.look.yawDeg + _turn;
    final NpcPicture picture = _npcAt(0, 0);
    notes = picture.notes;
    final List<Vector3> body = stage.corners(picture.things, yaw: yaw);
    if (body.isEmpty) return;
    double top = body.first.y;
    for (final Vector3 each in body) {
      if (each.y > top) top = each.y;
    }
    final List<Vector3> points = <Vector3>[...body, Vector3(0, top + _rows, 0)];
    final int settles = play.actor.settles, step = (settles / 40).ceil().clamp(1, 1000);
    final Set<Place> places = <Place>{Place.zero, for (int tick = 0; tick <= settles; tick += step) play.actor.shownAt(tick.toDouble())};
    stage.aim(
      <Vector3>[
        for (final Place place in places)
          for (final Vector3 each in points) each + vectorOf(place),
      ],
      yaw: yaw,
      fresh: fresh,
    );
  }

  /// Whether the figure or a text over it is under [point].
  bool isAt(StagePoint point) {
    final StageHit? hit = stage.pick(point.x, point.y);
    return hit != null && (hit.key == key || hit.key.startsWith('$key/'));
  }
}
