import 'package:block_stage/block_stage.dart' show Ground, StageThing, Vector3, WorldText;

import '../../frame/editor_scope.dart' hide Place;
import '../../logic/gui/text_animation.dart' show workspaceAnimations;
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/motion/resting.dart';
import '../../logic/npc/gaze.dart' show Turned;
import '../../logic/quest/quest_marks.dart' show QuestMark;
import '../../mc/npc/bound_hologram.dart';
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_marks.dart' show questMarkText;
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_seat.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../mc/scene/figure_models.dart';
import '../../mc/terrain/ground_voxels.dart' show voxelsOf;
import '../../mc/theatre/npc_actor.dart' show ActorStand;
import '../../mc/theatre/npc_theatre.dart' show NpcAct;
import '../../logic/gui/gui_json.dart';
import '../../model/animus_document.dart';
import '../preview/npc_mount.dart';
import '../preview/npc_subject.dart';
import '../preview/worn_skin.dart';
import 'town_person.dart';

/// One character of the town as things of its stage.
final class TownFigure {
  TownFigure(this._editor, this.person, this._skin, this._changed);

  final Editor _editor;
  final TownPerson person;
  final WornSkin _skin;
  final void Function() _changed;

  /// Of its things. The id of a file has slashes, which part the names of
  /// things.
  late final String key = 'p/${person.key.replaceAll('/', ':')}';

  NpcSubject? _npc;
  JsonMap? _definition;
  late NpcSubject _seen;
  NpcRig? _rig;
  NpcMount? _mount;
  BoundHologram? _hologram;
  NpcSkinChoice _worn = NpcSkinChoice.steve;
  int? _dressed;

  /// How high it was drawn last.
  double height = 1.8;

  void _reads(NpcSubject npc) {
    if (identical(npc, _npc)) return;
    _npc = npc;
    _definition = null;
    _rig = rigOf(npc);
    _mount = npc.mount == null || person.carrier != null ? null : (NpcMount(_editor, _changed)..show(npc.mount));
    _hologram = switch (npc.hologram) {
      (:final String id, :final JsonMap json, :final Place? offset) => BoundHologram(
        id,
        json,
        offset: offset,
        find: person.town.find,
        animations: workspaceAnimations(npc.files?.documents ?? const <AnimusDocument>[]),
      ),
      null => null,
    };
  }

  /// The file as behaviors have made it. [skins] is another number once a
  /// picture has arrived.
  void _dresses(JsonMap definition, int skins) {
    if (identical(definition, _definition) && skins == _dressed) return;
    if (!identical(definition, _definition)) {
      _definition = definition;
      _seen = identical(definition, _npc!.json) ? _npc! : NpcSubject(_npc!.id, definition, _npc!.files);
    }
    _dressed = skins;
    _worn = _skin.choose(_seen);
    _mount?.show(_npc!.mount);
  }

  /// It at [time], [part] of a tick after the present one, on a stage with its
  /// zero at [origin]. A [whole] one has its texts, its hologram and [mark].
  List<StageThing> things(
    double time,
    double part, {
    required Vector3 origin,
    required FigureModels? models,
    required Ground? land,
    required int skins,
    required bool whole,
    QuestMark? mark,
    String? Function(String player)? headSkin,
  }) {
    _reads(person.npc);
    final double now = person.now + part;
    final NpcAct act = person.theatre.at(now);
    _dresses(act.definition, skins);
    final ActorStand stand = person.stand(part);
    final Vector3 feet = vectorOf(person.seen(part)) - origin;
    final (BodyMotion motion, Turned? under) = _motion(act, stand, feet, land, part);
    final NpcPicture picture = npcWithRig(
      _seen.look,
      motion,
      key: key,
      models: models,
      skin: _worn,
      time: time,
      rig: _rig,
      bones: person.rig?.posesAt(now),
      faint: true,
    );
    height = picture.height;
    if (!whole) return picture.things.where((StageThing each) => each is! WorldText).toList();
    return <StageThing>[
      ...picture.things,
      ...?_mount?.at(feet, under, key: '$key/mount', models: models, time: time)?.things,
      ...?_hologram?.at(time, feet: picture.feet, height: picture.height, key: '$key/hologram', models: models, headSkin: headSkin).things,
      if (mark != null) questMarkText('$key/quest', mark, picture.feet, picture.height),
    ];
  }

  (BodyMotion, Turned?) _motion(NpcAct act, ActorStand stand, Vector3 feet, Ground? land, double part) {
    final NpcLook look = _seen.look;
    final BodyMotion motion = act
        .on(motionOf(look))
        .copyWith(
          place: placeOf(feet),
          bodyYaw: displayBodies.contains(look.type) ? stand.head : stand.body,
          headYaw: stand.head,
          headPitch: stand.pitch,
          walkPhase: stand.walkPhase,
          walkSpeed: stand.walkSpeed,
          death: person.died == null ? null : person.town.tick - person.died! + part,
        );
    BodyMotion sits(Vector3 at, double yaw) =>
        motion.copyWith(place: placeOf(at), pose: NpcPose.sitting, bodyYaw: yaw, headYaw: yaw, headPitch: look.pitchDeg, walkPhase: 0, walkSpeed: 0);
    if (person.carrier case final TownPerson under) return (sits(feet, under.stand(part).body), null);
    if (person.npc.mount case final NpcSubject mount) {
      return (sits(seatOn(mount.look, feet, stand.body) ?? feet, stand.body), (body: stand.body, head: stand.head, pitch: stand.pitch));
    }
    if (motion.pose != NpcPose.sitting) return (motion, null);
    final RestSeat seat = land == null ? (at: motion.place + const Place(0, .025, 0), yaw: null) : restSeat(motion.place, voxelsOf(land));
    return (motion.copyWith(place: seat.at, bodyYaw: seat.yaw, headYaw: seat.yaw), null);
  }
}
