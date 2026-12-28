/// An NPC with the rig its document names: the rig hides the body unless it
/// says otherwise, as the server does, and carries what the body would wear.
library;

import 'dart:typed_data';

import 'package:block_stage/block_stage.dart' show StageThing;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/rig_sampler.dart';
import '../assets/mc_tint.dart';
import '../rig/clip_show.dart' show turnedPoses;
import '../rig/rig_picture.dart';
import '../scene/figure_models.dart';
import 'npc_look.dart';
import 'npc_picture.dart';
import 'npc_skin.dart';

/// A rig that is read once, with what plays on it.
final class NpcRig {
  NpcRig(this.json, {this.resources = const <String, Uint8List>{}, this.textureId}) : rig = _read(json);

  final JsonMap json;

  /// The files of its models and their textures.
  final Map<String, Uint8List> resources;
  final RigTextureId? textureId;

  /// Null while its file cannot be read.
  final Rig? rig;

  bool get showsBody => json['body'] == 'shown';

  static Rig? _read(JsonMap json) {
    try {
      return Rig.fromJson(json);
    } on Object {
      // Its own file says what is wrong with it.
      return null;
    }
  }
}

/// [look] doing [motion], with [rig] as [bones] have it with a yaw of 0, or in
/// its rest pose. The things of the rig have the key `[key]/rig`.
NpcPicture npcWithRig(
  NpcLook look,
  BodyMotion motion, {
  String key = 'npc',
  FigureModels? models,
  NpcSkinChoice skin = NpcSkinChoice.steve,
  double time = 0,
  NpcRig? rig,
  Map<String, BonePose>? bones,
  bool faint = false,
}) {
  final Rig? read = rig?.rig;
  final Map<String, BonePose>? poses = read == null ? null : turnedPoses(bones ?? sampleRig(read, const <Layer>[], 0, 0), motion.bodyYaw);
  final NpcPicture body = npcPicture(look, motion, key: key, models: models, skin: skin, time: time, body: rig == null || poses == null || rig.showsBody, faint: faint);
  if (rig == null) return body;
  if (poses == null) return body.withRig(const <StageThing>[], notes: <String>['The rig ${rig.json['id']} is not drawn until it is valid.']);
  final RigPicture drawn = rigPicture(
    rig.json,
    poses,
    key: '$key/rig',
    models: models,
    resources: rig.resources,
    textureId: rig.textureId,
    // A body that shows wears its own equipment.
    equipment: rig.showsBody ? const <String, NpcItem>{} : <String, NpcItem>{for (final MapEntry<NpcSlot, NpcItem> item in look.equipment.entries) item.key.key: item.value},
    place: vectorOf(motion.place),
    scale: look.scale,
    glow: look.glowColor == null ? null : mcOpaque(look.glowColor!),
  );
  return body.withRig(drawn.things, notes: drawn.notes, undrawn: drawn.undrawn, waits: drawn.waits);
}
