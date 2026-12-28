/// An NPC as the things of a stage: a figure with its body in its pose and
/// what it wears, and the texts the client draws above it.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' hide TextRow;

import '../../logic/gui/gui_text.dart';
import '../../logic/motion/body_look.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/place.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../assets/mc_tint.dart';
import '../scene/figure_models.dart';
import 'figure_drawing.dart';
import 'mc_text.dart';
import 'npc_body.dart';
import 'npc_look.dart';
import 'npc_skin.dart';
import 'object_parts.dart';

/// How [look] stands with nothing going on.
BodyMotion motionOf(NpcLook look) => BodyMotion(bodyYaw: look.yawDeg, headPitch: look.pitchDeg, pose: look.pose);

Vector3 vectorOf(Place place) => Vector3(place.x, place.y, place.z);
Place placeOf(Vector3 place) => Place(place.x, place.y, place.z);

/// An NPC on a stage. Its figure has the key given, its texts that key with
/// `/name` and `/text`.
final class NpcPicture {
  const NpcPicture({required this.things, required this.feet, required this.height, required this.width, this.notes = const <String>[], this.undrawn = const <UndrawnItem>[], this.waits = false, this.presentable = true});

  final List<StageThing> things;

  /// The hit box, which may be below the place of a body that sits.
  final Vector3 feet;
  final double height, width;

  /// What the definition declares that is not drawn, and why.
  final List<String> notes;
  final List<UndrawnItem> undrawn;

  /// A block is left out until its models are here.
  final bool waits;

  /// False for a type no transport presents.
  final bool presentable;

  /// The same with the things of its rig.
  NpcPicture withRig(List<StageThing> rig, {List<String> notes = const <String>[], List<UndrawnItem> undrawn = const <UndrawnItem>[], bool waits = false}) => NpcPicture(
        things: <StageThing>[...things, ...rig],
        feet: feet,
        height: height,
        width: width,
        notes: <String>[...this.notes, ...notes],
        undrawn: <UndrawnItem>[...this.undrawn, ...undrawn],
        waits: this.waits || waits,
        presentable: presentable,
      );
}

List<StageThing> npcThings(NpcLook look, BodyMotion motion, {String key = 'npc', FigureModels? models, NpcSkinChoice skin = NpcSkinChoice.steve, double time = 0}) =>
    npcPicture(look, motion, key: key, models: models, skin: skin, time: time).things;

/// Bodies that light themselves (`getBlockLightLevel` of their renderers).
const Set<String> _lit = <String>{'minecraft:allay', 'minecraft:blaze', 'minecraft:glow_squid', 'minecraft:magma_cube', 'minecraft:vex', 'minecraft:wither'};

const Set<String> _displays = <String>{'minecraft:block_display', 'minecraft:item_display'};

/// What [look] shows at [time] ticks while it does [motion]. Items and blocks
/// come with [models]. [body] false leaves the body and all it wears away, as
/// a rig that hides it does. [faint] lets an invisible body show a little.
NpcPicture npcPicture(
  NpcLook look,
  BodyMotion motion, {
  String key = 'npc',
  FigureModels? models,
  NpcSkinChoice skin = NpcSkinChoice.steve,
  double time = 0,
  bool body = true,
  bool faint = false,
}) {
  final NpcBody drawn = NpcBody(look, motion, FigureDrawing(models), skin, time, faint: faint);
  if (!drawn.known) {
    return NpcPicture(
      things: const <StageThing>[],
      feet: vectorOf(motion.place),
      height: 0,
      width: 0,
      notes: <String>['${look.type.isEmpty ? 'This NPC names no body' : '${bodyLabel(look.type)} is not a body Animus shows'}. Pick a body from the list.'],
      presentable: false,
    );
  }
  final double scale = look.scale, height = drawn.height * scale;
  final Vector3 place = vectorOf(motion.place), feet = place - Vector3(0, drawn.sinks * scale, 0);
  final bool display = _displays.contains(look.type), hidden = look.armorStand?.invisible ?? false;
  return NpcPicture(
    feet: feet,
    height: height,
    width: drawn.width * scale,
    notes: <String>[..._disguiseNotes(look), ...drawn.out.notes],
    undrawn: drawn.out.undrawn,
    waits: drawn.out.waits,
    things: <StageThing>[
      if (body && drawn.out.parts.isNotEmpty)
        Figure(
          key,
          place: display ? Matrix4.placed(place, yaw: motion.bodyYaw) : Matrix4.translation(place),
          parts: drawn.out.parts,
          billboard: display ? billboardOf(look.settings) : Billboard.fixed,
          glow: look.glowColor == null ? null : mcOpaque(look.glowColor!),
          hurt: motion.hurt > 0 || motion.death > 0,
          shadow: hidden ? 0 : math.min(32, drawn.shadow * scale),
          shadowStrength: drawn.shadowStrength,
          pressable: !(look.armorStand?.marker ?? false),
          light: _lit.contains(look.type) ? StageLight.full : null,
        ),
      if (body) ?objectText('$key/body', look, place, motion.bodyYaw),
      ..._texts(look, motion, key, feet, height),
    ],
  );
}

Iterable<String> _disguiseNotes(NpcLook look) sync* {
  final String? disguise = look.disguise;
  if (disguise != null) {
    final String? named = NpcLook.disguiseType(disguise);
    yield named == null
        ? "The disguise $disguise names no vanilla body; the preview draws the NPC's own body and LibsDisguises shows the disguise in game."
        : 'The preview draws the ${bodyLabel(named).toLowerCase()} body the disguise names; LibsDisguises options show in game only.';
  }
}

/// Pixels a line of an NPC's texts is long before it breaks.
const double _lineWidth = 4096;

/// The name and the texts over a body whose feet are at [feet].
Iterable<StageThing> _texts(NpcLook look, BodyMotion motion, String key, Vector3 feet, double height) sync* {
  if (look.nativeName) {
    final String name = guiColorize(look.teamCode == null ? look.name : '&${look.teamCode}${look.name}');
    yield WorldText.nameTag('$key/name', place: feet + Vector3(0, height + 0.5, 0), rows: stageRows(<List<McTextRun>>[guiSectionRuns(name)]), sneaks: motion.pose == NpcPose.sneaking || motion.gait == Gait.sneaking);
  }
  final BodyText text = BodyText.of(look, hologram: look.hologramStyle, bubble: motion.speech);
  final double lift = text.lift(look.type, height: height / look.scale, seat: 0, scale: look.scale);
  for (final (int index, TextRow row) in text.rows.indexed) {
    yield WorldText(
      text.rows.length == 1 ? '$key/text' : '$key/text/$index',
      place: feet + Vector3(0, lift + row.offset, 0),
      rows: stageRows(<List<McTextRun>>[for (final List<List<McTextRun>> line in guiDisplayRows(row.text.split('\n'), sample: false)) ...line]),
      billboard: Billboard.values.asNameMap()[text.style.billboard] ?? Billboard.center,
      yaw: motion.bodyYaw,
      lineWidth: _lineWidth,
      plate: row.text.isEmpty ? 0 : WorldText.defaultPlate,
      shadow: text.style.shadowed,
      seeThrough: text.style.seeThrough,
      range: text.style.viewRange,
    );
  }
}
