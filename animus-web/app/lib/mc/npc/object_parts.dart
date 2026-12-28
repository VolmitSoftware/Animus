/// The bodies that are not mobs: a painting, item frames, a falling block, an
/// end crystal, block, item and text displays and a dropped item, placed the
/// way each one's renderer places it about the feet of the NPC.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../logic/gui/gui_text.dart';
import '../../logic/inspect/named_ids.dart' show paintingName;
import '../assets/mc_display_pose.dart';
import '../assets/mc_model_resolver.dart';
import '../rigs/mc_rig.dart';
import '../rigs/mc_rig_mesher.dart';
import '../rigs/mc_vanilla_layers.dart';
import '../scene/figure_models.dart';
import '../scene/turns.dart';
import 'figure_drawing.dart';
import 'mc_text.dart';
import 'npc_look.dart';
import 'npc_objects.dart';

/// `Direction` unit steps, and `toYRot` for the four sides.
const Map<String, (int, int, int)> _steps = <String, (int, int, int)>{
  'down': (0, -1, 0), 'up': (0, 1, 0), 'north': (0, 0, -1), 'south': (0, 0, 1), 'west': (-1, 0, 0), 'east': (1, 0, 0), //
};
const Map<String, int> _yRot = <String, int>{'south': 0, 'west': 90, 'north': 180, 'east': 270};

const List<String> _billboards = <String>['fixed', 'vertical', 'horizontal', 'center'];

/// How a display turns to the viewer.
Billboard billboardOf(Map<String, Object?> settings) => Billboard.values.byName(mcChoice(settings, 'billboard', _billboards));

/// Draws [look] into [draw] and returns whether its type is an object. A
/// display is not turned by its yaw here, as its figure is.
bool drawObject(FigureDrawing draw, NpcLook look, double time) {
  final Map<String, Object?> settings = look.settings;
  final Matrix4 size = sizedBy(look.scale);
  switch (look.type) {
    case 'minecraft:painting':
      _painting(draw, settings, size);
    case 'minecraft:item_frame':
    case 'minecraft:glow_item_frame':
      _frame(draw, look.type.substring(10), settings, size);
    case 'minecraft:falling_block':
      // `FallingBlockRenderer`: the block's corner half a block back.
      draw.block('block', settings['block'] is String ? settings['block']! as String : 'minecraft:sand', size * Matrix4.translation(const Vector3(-0.5, 0, -0.5)));
    case 'minecraft:end_crystal':
      _crystal(draw, settings, size, time);
    case 'minecraft:block_display':
      if (settings['block'] case final String state) {
        draw.block('block', state, size);
      } else {
        draw.notes.add('A block display without a block shows nothing.');
      }
    case 'minecraft:item_display':
      final NpcItem? item = NpcItem.parse(settings['item']);
      if (item == null) {
        draw.notes.add('An item display without an item shows nothing.');
        break;
      }
      final McDisplayPose pose = _transforms[settings['transform']] ?? McDisplayPose.none;
      draw.item('item', item, pose, size * Matrix4.rotationY(180), leftHand: pose == McDisplayPose.thirdPersonLeftHand || pose == McDisplayPose.firstPersonLeftHand);
    case 'minecraft:text_display':
      if (_textOf(settings).isEmpty) draw.notes.add('A text display without text shows nothing.');
    case 'minecraft:item':
      _dropped(draw, NpcItem.parse(settings['item']), size, time);
    default:
      return false;
  }
  return true;
}

const Map<String, McDisplayPose> _transforms = <String, McDisplayPose>{
  'thirdperson_lefthand': McDisplayPose.thirdPersonLeftHand,
  'thirdperson_righthand': McDisplayPose.thirdPersonRightHand,
  'firstperson_lefthand': McDisplayPose.firstPersonLeftHand,
  'firstperson_righthand': McDisplayPose.firstPersonRightHand,
  'head': McDisplayPose.head,
  'gui': McDisplayPose.gui,
  'ground': McDisplayPose.ground,
  'fixed': McDisplayPose.fixed,
};

String _textOf(Map<String, Object?> settings) => settings['text'] is String ? settings['text']! as String : '';

/// What a text display shows at [place], or null for another body.
WorldText? objectText(String key, NpcLook look, Vector3 place, double yaw) {
  final Map<String, Object?> settings = look.settings;
  final String text = _textOf(settings);
  if (look.type != 'minecraft:text_display' || text.isEmpty) return null;
  return WorldText(
    key,
    place: place,
    rows: stageRows(<List<McTextRun>>[
      for (final List<List<McTextRun>> line in guiDisplayRows(<String>[for (final String line in text.split('\n')) guiColorize(line)], sample: false)) ...line,
    ]),
    billboard: billboardOf(settings),
    yaw: yaw,
    transform: look.scale == 1 ? null : sizedBy(look.scale),
    align: switch (settings['alignment']) {
      'left' => TextAlign.left,
      'right' => TextAlign.right,
      _ => TextAlign.center,
    },
    lineWidth: settings['lineWidth'] is int ? (settings['lineWidth']! as int).clamp(1, 1024).toDouble() : 200,
    shadow: settings['shadowed'] == true,
    seeThrough: settings['seeThrough'] == true,
  );
}

McResolvedModel _board(String id, List<double> to, Map<String, McResolvedFace> faces, {required bool shade}) => McResolvedModel(
      id: id,
      elements: <McResolvedElement>[McResolvedElement(from: const <double>[0, 0, 0], to: to, faces: faces, shade: shade)],
      textures: const <String, String>{},
      display: const {},
      generated: false,
      entityBuiltin: false,
      layers: const <String>[],
    );

/// `PaintingRenderer`: the art on the side it faces, the back texture behind
/// and round the edges, one sixteenth deep, centred on the hanging position:
/// half a block up, raised another half for an even height.
void _painting(FigureDrawing draw, Map<String, Object?> settings, Matrix4 size) {
  final String raw = settings['variant'] is String ? settings['variant']! as String : 'minecraft:kebab';
  final String id = raw.startsWith('minecraft:') ? raw.substring(10) : raw;
  final (int, int)? blocks = mcPaintings[id];
  final String facing = mcChoice(settings, 'facing', const <String>['south', 'north', 'west', 'east']);
  if (blocks == null) {
    draw.notes.add('${paintingName(raw)} is not a vanilla painting; the preview cannot draw it.');
    return;
  }
  final (int w, int h) = blocks;
  final List<double> to = <double>[w * 16.0, h * 16.0, 1];
  McResolvedFace face(List<double> uv) => McResolvedFace(texture: '#art', uv: uv, rotation: 0);
  final Mesh art = FigureModels.ownModel(_board('painting', to, <String, McResolvedFace>{'north': face(const <double>[0, 0, 16, 16])}, shade: false), 'painting/$w/$h');
  final Mesh back = FigureModels.ownModel(
    _board('painting/back', to, <String, McResolvedFace>{
      'south': face(const <double>[0, 0, 16, 16]),
      'up': face(const <double>[0, 0, 16, 1]),
      'down': face(const <double>[0, 0, 16, 1]),
      'east': face(const <double>[0, 0, 1, 16]),
      'west': face(const <double>[0, 0, 1, 16]),
    }, shade: true),
    'painting/back/$w/$h',
  );
  final (int dx, _, int dz) = _steps[facing]!;
  // `Painting.calculateBoundingBox`: an even size moves half a block to the
  // left of the art seen from the front, and up.
  final double left = w.isEven ? 0.5 : 0;
  final Vector3 centre = Vector3(dz * left, 0.5 + (h.isEven ? 0.5 : 0), -dx * left) - Vector3(dx * 0.46875, 0, dz * 0.46875);
  final Matrix4 at = size * Matrix4.translation(centre) * Matrix4.rotationY(180 - _yRot[facing]!.toDouble()) * Matrix4.translation(Vector3(-w / 2, -h / 2, -1 / 32));
  draw.parts
    ..add(FigurePart('art', mesh: art, texture: 'painting/$id', matrix: at))
    ..add(FigurePart('back', mesh: back, texture: 'painting/back', matrix: at));
}

/// `ItemFrameRenderer`: the frame model on the side it faces, the item a
/// sixteenth in front of the back at half size, turned by eighths.
void _frame(FigureDrawing draw, String kind, Map<String, Object?> settings, Matrix4 size) {
  final String facing = mcChoice(settings, 'facing', const <String>['south', 'north', 'west', 'east', 'up', 'down']);
  final (int dx, int dy, int dz) = _steps[facing]!;
  final bool upright = dy == 0;
  // The frame hangs in the middle of the block cell it sits in.
  final Matrix4 at = size *
      Matrix4.translation(Vector3(-dx * 0.03125, 0.5 - dy * 0.03125, -dz * 0.03125)) *
      Matrix4.rotationX(upright ? 0 : -90.0 * dy) *
      Matrix4.rotationY(upright ? 180.0 - _yRot[facing]! : 180);
  final ModelPieces? frame = draw.models?.blockModel('block/$kind');
  if (frame?.missing case final String reason) draw.undrawn.add((item: kind, reason: reason));
  if (frame != null) draw.parts.addAll(frame.parts('frame', at * Matrix4.translation(const Vector3(-0.5, -0.5, -0.5))));
  final NpcItem? item = NpcItem.parse(settings['item']);
  if (item == null) return;
  final int eighths = settings['rotation'] is int ? (settings['rotation']! as int).clamp(0, 7) : 0;
  draw.item('item', item, McDisplayPose.fixed, at * Matrix4.translation(const Vector3(0, 0, 0.4375)) * Matrix4.rotationZ(eighths * 45.0) * sizedBy(0.5), bright: kind == 'glow_item_frame');
}

/// A third of a turn about the diagonal the glass of a crystal hangs by.
final Matrix4 _tilt = quaternionTurn(<double>[math.sin(math.pi / 6) * math.sqrt1_2, 0, math.sin(math.pi / 6) * math.sqrt1_2, math.cos(math.pi / 6)]);

/// `EndCrystalModel` and its renderer: twice the model, half a block down.
/// Its Y runs up, unlike that of the bodies.
void _crystal(FigureDrawing draw, Map<String, Object?> settings, Matrix4 size, double time) {
  final McRig rig = mcVanilla.rig('end_crystal#main')!;
  final Matrix4 at = size * sizedBy(2) * Matrix4.translation(const Vector3(0, -0.5, 0));
  final Matrix4 spin = Matrix4.rotationY(time * 3 % 360);
  final double wave = math.sin(time * 0.2) / 2 + 0.5;
  final Matrix4 outer = at * Matrix4.translation(Vector3(0, 1.5 + ((wave * wave + wave) * 0.4 - 1.4) / 2, 0)) * spin * _tilt;
  final Matrix4 inner = outer * _tilt * spin * sizedBy(0.875);
  final Map<String, Matrix4> places = <String, Matrix4>{
    if (settings['base'] != 'hidden') 'base': at,
    'outer_glass': outer,
    'inner_glass': inner,
    'cube': inner * _tilt * spin * sizedBy(0.765625),
  };
  for (final McRigPart part in rig.allParts) {
    if (places[part.name] case final Matrix4 place) {
      draw.parts.add(FigurePart(part.name, mesh: mcRigPartMesh(rig, part), texture: 'entity/end_crystal/end_crystal', matrix: place));
    }
  }
}

/// `ItemClusterRenderState.getRenderedAmount`.
int _copies(int count) => count > 48 ? 5 : count > 32 ? 4 : count > 16 ? 3 : count > 1 ? 2 : 1;

/// `ItemEntityRenderer`: it turns and bobs a sixteenth above the ground, and
/// a bigger stack shows more copies.
void _dropped(FigureDrawing draw, NpcItem? item, Matrix4 size, double time) {
  if (item == null) {
    draw.notes.add('A dropped item without an item shows nothing.');
    return;
  }
  final ModelPieces? pieces = draw.models?.item(item.modelKey, McDisplayPose.ground, dye: item.dyedColor);
  Bounds3? all;
  for (final ModelPiece piece in pieces?.pieces ?? const <ModelPiece>[]) {
    final Bounds3 one = piece.place == null ? piece.mesh.bounds : piece.place!.applyBounds(piece.mesh.bounds);
    all = all?.union(one) ?? one;
  }
  final double lift = math.sin(time / 10) * 0.1 + 0.1 + 0.0625 - (all?.min.y ?? 0);
  final Matrix4 at = size * Matrix4.translation(Vector3(0, lift, 0)) * Matrix4.rotationY(time / 20 * 180 / math.pi % 360);
  final double deep = all == null ? 0 : all.max.z - all.min.z;
  final int copies = _copies(item.count);
  final math.Random spread = math.Random(item.key.length);
  double aside() => (spread.nextDouble() * 2 - 1) * 0.15;
  for (int i = 0; i < copies; i++) {
    final Vector3 off = deep > 0.0625
        ? (i == 0 ? Vector3.zero : Vector3(aside(), aside(), aside()))
        : Vector3(i == 0 ? 0 : aside() / 2, i == 0 ? 0 : aside() / 2, deep * 1.5 * (i - (copies - 1) / 2));
    draw.item(i == 0 ? 'item' : 'item:$i', item, McDisplayPose.ground, at * Matrix4.translation(off));
  }
}
