import 'package:block_stage/block_stage.dart';

import '../../logic/motion/place.dart';
import '../npc/npc_look.dart';
import '../npc/npc_picture.dart';
import '../scene/figure_models.dart';

const NpcLook _sample = NpcLook(type: 'minecraft:player', name: '', nameplateVisible: false);

/// The player that everything is tried with, with their feet at [feet].
List<StageThing> samplePerson(
  Vector3 feet, {
  String key = 'player',
  FigureModels? models,
  double body = 0,
  double? head,
  double pitch = 0,
  double tick = 0,
  ({double phase, double speed})? legs,
}) => npcPicture(
  _sample,
  motionOf(_sample)
      .copyWith(place: Place(feet.x, feet.y, feet.z), bodyYaw: body, headYaw: head ?? body, headPitch: pitch, walkPhase: legs?.phase, walkSpeed: legs?.speed),
  key: key,
  models: models,
  time: tick,
).things;
