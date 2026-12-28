import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_skin.dart';
import 'package:animus_editor/mc/scene/figure_models.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart' show Matcher, predicate;

NpcLook lookOf(Map<String, Object?> json) => NpcLook.fromDefinition(json);

NpcLook body(String type, [Map<String, Object?> extra = const <String, Object?>{}]) => lookOf(<String, Object?>{'type': type, 'name': 'Body', ...extra});

NpcPicture still(NpcLook look, {NpcSkinChoice skin = NpcSkinChoice.steve, FigureModels? models, double time = 0}) => npcPicture(look, motionOf(look), skin: skin, models: models, time: time);

Figure figureOf(NpcPicture picture) => picture.things.whereType<Figure>().single;

/// The parts of a figure under [name], by the name of their part.
Map<String, FigurePart> under(NpcPicture picture, String name) => <String, FigurePart>{
      for (final FigurePart part in figureOf(picture).parts)
        if (part.name.startsWith('$name:')) part.name.substring(name.length + 1): part,
    };

/// The parts of the body itself.
List<FigurePart> bare(NpcPicture picture) => <FigurePart>[for (final FigurePart part in figureOf(picture).parts) if (!part.name.contains(':')) part];

WorldText textOf(NpcPicture picture, String key) => picture.things.whereType<WorldText>().singleWhere((WorldText text) => text.key == key);

/// The box round [parts] in the world.
Bounds3 boxOf(NpcPicture picture, Iterable<FigurePart> parts) => boxAround(figureOf(picture).place, parts);

Bounds3 boxAround(Matrix4 place, Iterable<FigurePart> parts) =>
    parts.map((FigurePart part) => (place * part.matrix).applyBounds(part.mesh.bounds)).reduce((Bounds3 a, Bounds3 b) => a.union(b));

/// The same view, but for what is lost in rounding.
Matcher sameView(Eye eye) => predicate<Eye>(
      (Eye other) => (other.place - eye.place).length < 1e-6 && ((other.yaw - eye.yaw + 180) % 360 - 180).abs() < 1e-6 && (other.pitch - eye.pitch).abs() < 1e-6,
      'looks from ${eye.place} to ${eye.yaw} / ${eye.pitch}',
    );
