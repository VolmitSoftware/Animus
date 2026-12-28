import 'package:block_stage/block_stage.dart' show Vector3;

import '../../frame/editor_scope.dart' hide Place;
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/place.dart';
import '../../logic/npc/gaze.dart' show Turned;
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../mc/scene/figure_models.dart';
import '../../parts/stage/stage_pictures.dart';
import 'npc_subject.dart';
import 'worn_skin.dart';

/// The rig that [npc] names, to be read once.
NpcRig? rigOf(NpcSubject npc) => npc.rig?.json is JsonMap ? NpcRig(npc.rig!.json! as JsonMap, resources: npc.files!.resources, textureId: StagePictures.nameOf) : null;

/// The body that carries an NPC, with its own skin and rig.
final class NpcMount {
  NpcMount(Editor editor, void Function() changed) : _skin = WornSkin(editor, changed);

  final WornSkin _skin;
  NpcSubject? _npc;
  NpcRig? _rig;
  NpcSkinChoice _worn = NpcSkinChoice.steve;

  void show(NpcSubject? npc) {
    final NpcSubject? old = _npc;
    _npc = npc;
    if (npc == null) return;
    if (old?.id != npc.id || !identical(old?.rig, npc.rig) || !identical(old?.files?.resources, npc.files?.resources)) _rig = rigOf(npc);
    _worn = _skin.choose(npc);
  }

  NpcPicture? at(Vector3 feet, Turned? turned, {String key = 'mount', FigureModels? models, double time = 0}) {
    final NpcSubject? npc = _npc;
    if (npc == null) return null;
    return npcWithRig(
      npc.look,
      motionOf(npc.look).copyWith(place: Place(feet.x, feet.y, feet.z), bodyYaw: turned?.body, headYaw: turned?.head, headPitch: turned?.pitch),
      key: key,
      models: models,
      skin: _worn,
      time: time,
      rig: _rig,
    );
  }
}
