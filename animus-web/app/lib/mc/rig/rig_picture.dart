/// A sampled rig as the things of a stage, drawn the way the client draws the
/// display entities the server sends for it: one figure with a part for each
/// bone, and a text for each bone that shows one.
library;

import 'dart:typed_data';

import 'package:block_stage/block_stage.dart' hide Vector3;
import 'package:block_stage/block_stage.dart' as space show Vector3;

import '../../logic/data_folder_export.dart';
import '../../logic/gui/gui_text.dart';
import '../../logic/rig_edit.dart';
import '../../logic/rig_sampler.dart';
import '../assets/mc_display_pose.dart';
import '../assets/mc_model_json.dart';
import '../assets/mc_model_resolver.dart';
import '../assets/mc_tint.dart';
import '../npc/figure_drawing.dart';
import '../npc/mc_text.dart';
import '../npc/npc_look.dart';
import '../scene/figure_models.dart';
import '../scene/turns.dart';

/// How the caller names the texture of a file of the workspace.
typedef RigTextureId = String Function(String resourcePath);

final class RigPicture {
  const RigPicture(this.things, {this.notes = const <String>[], this.undrawn = const <UndrawnItem>[], this.waits = false});

  final List<StageThing> things;

  /// Bones that look different in the game, and why.
  final List<String> notes;
  final List<UndrawnItem> undrawn;

  /// A block is left out until its models are here.
  final bool waits;
}

/// The sampler's three rows as a matrix of the stage.
Matrix4 matrixOf(Affine affine) {
  final List<double> a = affine.m;
  return Matrix4.of(<double>[
    a[0], a[4], a[8], 0, //
    a[1], a[5], a[9], 0, //
    a[2], a[6], a[10], 0, //
    a[3], a[7], a[11], 1, //
  ]);
}

space.Vector3 originOf(Affine affine) => space.Vector3(affine.m[3], affine.m[7], affine.m[11]);

/// The bone a part of the figure belongs to; null for what hangs on a socket.
String? boneOfPart(String part) => part.startsWith(_socket) ? null : part.split(':').first;

const String _socket = '@';

/// `ItemDisplayRenderer` turns every item once around.
final Matrix4 _itemDisplayTurn = Matrix4.rotationY(180);

const Map<String, McDisplayPose> _contexts = <String, McDisplayPose>{
  'none': McDisplayPose.none,
  'fixed': McDisplayPose.fixed,
  'gui': McDisplayPose.gui,
  'ground': McDisplayPose.ground,
  'head': McDisplayPose.head,
  'thirdperson_righthand': McDisplayPose.thirdPersonRightHand,
  'thirdperson_lefthand': McDisplayPose.thirdPersonLeftHand,
  'firstperson_righthand': McDisplayPose.firstPersonRightHand,
  'firstperson_lefthand': McDisplayPose.firstPersonLeftHand,
};

/// Stand-in items the rig editor hangs on sockets, so a socket shows where
/// equipment goes before any NPC wears the rig.
const Map<String, NpcItem> socketSampleItems = <String, NpcItem>{
  'main_hand': NpcItem(id: 'minecraft:iron_sword'),
  'off_hand': NpcItem(id: 'minecraft:torch'),
  'head': NpcItem(id: 'minecraft:iron_helmet'),
  'chest': NpcItem(id: 'minecraft:iron_chestplate'),
  'legs': NpcItem(id: 'minecraft:iron_leggings'),
  'feet': NpcItem(id: 'minecraft:iron_boots'),
  'body': NpcItem(id: 'minecraft:white_carpet'),
  'saddle': NpcItem(id: 'minecraft:saddle'),
};

const Map<String, McDisplayPose> _socketPoses = <String, McDisplayPose>{
  'main_hand': McDisplayPose.thirdPersonRightHand,
  'off_hand': McDisplayPose.thirdPersonLeftHand,
  'head': McDisplayPose.head,
};

/// [rig] in [poses] with its feet at [place]. [equipment] maps the slots of
/// its sockets (`main_hand`, `head`) to what hangs there. Bones that are not
/// among [only] are left out.
RigPicture rigPicture(
  JsonMap rig,
  Map<String, BonePose> poses, {
  String key = 'rig',
  FigureModels? models,
  Map<String, Uint8List> resources = const <String, Uint8List>{},
  RigTextureId? textureId,
  Map<String, NpcItem> equipment = const <String, NpcItem>{},
  space.Vector3 place = space.Vector3.zero,
  double scale = 1,
  int? glow,
  Set<String>? only,
}) {
  final FigureDrawing draw = FigureDrawing(models);
  final List<StageThing> texts = <StageThing>[];
  final Matrix4 size = sizedBy(scale);
  for (final JsonMap bone in bonesOf(rig)) {
    final String id = '${bone['id']}';
    final Object? visual = bone['visual'];
    final BonePose? pose = poses[id];
    final Affine? at = pose?.visual;
    if (pose == null || !pose.visible || visual is! JsonMap || at == null || !(only?.contains(id) ?? true)) continue;
    final Matrix4 matrix = size * matrixOf(at);
    switch (visual['type']) {
      case 'item':
        _item(draw, id, visual, matrix * _itemDisplayTurn, resources, textureId);
      case 'block':
        draw.block(id, visual['block'] is String ? visual['block']! as String : 'minecraft:stone', matrix);
      case 'text':
        texts.add(_text('$key/$id', visual, matrix, place));
    }
  }
  final Object? sockets = rig['sockets'];
  if (sockets is JsonMap) {
    final List<String> worn = <String>[];
    for (final MapEntry<String, Object?> socket in sockets.entries) {
      final NpcItem? item = equipment[socket.key];
      final BonePose? pose = socket.value is String ? poses[socket.value] : null;
      if (item == null || pose == null || !pose.visible || !(only?.contains(socket.value) ?? true)) continue;
      draw.item('$_socket${socket.key}', item, _socketPoses[socket.key] ?? McDisplayPose.fixed, size * matrixOf(pose.model) * _itemDisplayTurn, leftHand: socket.key == 'off_hand');
      worn.add('${socket.key} on ${socket.value}');
    }
    if (worn.isNotEmpty) {
      draw.notes.add('Socket items (${worn.join(', ')}) show where equipment hangs. In game the NPC shows its own item for each socketed slot there.');
    }
  }
  return RigPicture(
    <StageThing>[
      if (draw.parts.isNotEmpty) Figure(key, place: Matrix4.translation(place), parts: draw.parts, glow: glow),
      ...texts,
    ],
    notes: draw.notes,
    undrawn: draw.undrawn,
    waits: draw.waits,
  );
}

WorldText _text(String key, JsonMap visual, Matrix4 matrix, space.Vector3 place) {
  final String text = visual['text'] is String ? visual['text']! as String : '';
  final String? background = visual['background'] is String ? visual['background']! as String : null;
  final Matrix4 turn = Matrix4.translation(matrix.translation * -1) * matrix;
  return WorldText(
    key,
    place: place + matrix.translation,
    rows: stageRows(<List<McTextRun>>[
      for (final List<List<McTextRun>> line in guiDisplayRows(<String>[for (final String line in text.split('\n')) guiColorize(line)], sample: false)) ...line,
    ]),
    billboard: Billboard.values.asNameMap()[visual['billboard']] ?? Billboard.fixed,
    transform: turn,
    lineWidth: visual['lineWidth'] is int ? (visual['lineWidth']! as int).toDouble() : 200,
    plate: argbOf(background) ?? WorldText.defaultPlate,
    shadow: visual['shadow'] == true,
  );
}

void _item(FigureDrawing draw, String bone, JsonMap visual, Matrix4 placed, Map<String, Uint8List> resources, RigTextureId? textureId) {
  final Object? json = visual['item'];
  final NpcItem item = NpcItem.parse(json) ?? const NpcItem(id: 'minecraft:stick');
  final String? named = itemModelOf(json);
  final McDisplayPose context = _contexts[visual['itemDisplay']] ?? McDisplayPose.none;
  if (named != null && !named.startsWith('minecraft:')) {
    final _OwnModel? own = textureId == null ? null : _OwnModel.of(resources, named);
    if (own != null && own.pieces.isNotEmpty) {
      final Matrix4 at = placed * own.poseOf(context);
      for (final (int index, (Mesh mesh, String path)) in own.pieces.indexed) {
        draw.parts.add(FigurePart(index == 0 ? bone : '$bone:$index', mesh: mesh, texture: textureId!(path), matrix: at, glint: item.glint ? Glint.item : Glint.none));
      }
      return;
    }
    draw.notes.add('$bone: $named is not in this workspace, so the stage shows ${item.id}.');
    return draw.item(bone, NpcItem(id: item.id), context, placed);
  }
  draw.item(bone, item, context, placed);
}

/// An item model of the workspace with a mesh for each of its textures.
final class _OwnModel {
  _OwnModel(this._model, this.pieces);

  static final Expando<Map<String, _OwnModel?>> _kept = Expando<Map<String, _OwnModel?>>('own models');

  /// The model [name] of [resources], read once.
  static _OwnModel? of(Map<String, Uint8List> resources, String name) => (_kept[resources] ??= <String, _OwnModel?>{}).putIfAbsent(name, () => _read(resources, name));

  final JsonMap _model;

  /// Each mesh with the file of its texture.
  final List<(Mesh, String)> pieces;

  final Map<McDisplayPose, Matrix4> _poses = <McDisplayPose, Matrix4>{};

  Matrix4 poseOf(McDisplayPose context) => _poses.putIfAbsent(context, () {
        final Object? display = _model['display'];
        final Object? transform = display is JsonMap && context != McDisplayPose.none ? display[context.key] : null;
        return Matrix4.translation(const space.Vector3(-0.5, -0.5, -0.5)) * mcDisplayPoseMatrix(transform is JsonMap ? McDisplayTransformJson.fromJson(transform) : null);
      });

  static _OwnModel? _read(Map<String, Uint8List> resources, String name) {
    final ResolvedItemModel? resolved = resolveWorkspaceItemModel(resources, name);
    final Object? raw = resolved?.model['elements'];
    if (resolved == null || raw is! List<Object?>) return null;
    final Map<String, List<McResolvedElement>> byTexture = <String, List<McResolvedElement>>{};
    for (final Object? each in raw) {
      if (each is! JsonMap) continue;
      final McElementJson element = McElementJson.fromJson(each);
      final Map<String, Map<String, McResolvedFace>> faces = <String, Map<String, McResolvedFace>>{};
      for (final MapEntry<String, McFaceJson> face in element.faces.entries) {
        final String variable = face.value.texture.startsWith('#') ? face.value.texture.substring(1) : face.value.texture;
        if (!resolved.textures.containsKey(variable)) continue;
        (faces[variable] ??= <String, McResolvedFace>{})[face.key] = McResolvedFace(
          texture: variable,
          uv: face.value.uv ?? _defaultUv(face.key, element.from, element.to),
          rotation: face.value.rotation,
          tintIndex: face.value.tintIndex,
        );
      }
      for (final MapEntry<String, Map<String, McResolvedFace>> group in faces.entries) {
        (byTexture[group.key] ??= <McResolvedElement>[]).add(McResolvedElement(from: element.from, to: element.to, faces: group.value, shade: element.shade, rotation: element.rotation));
      }
    }
    final int source = Object.hashAll(resources[resolved.paths[1]] ?? Uint8List(0));
    return _OwnModel(resolved.model, <(Mesh, String)>[
      for (final MapEntry<String, List<McResolvedElement>> group in byTexture.entries)
        (
          FigureModels.ownModel(
            McResolvedModel(
              id: name,
              elements: group.value,
              textures: const <String, String>{},
              display: const <String, McDisplayTransformJson>{},
              generated: false,
              entityBuiltin: false,
              layers: const <String>[],
            ),
            '$name#${group.key}#$source',
          ),
          resolved.textures[group.key]!,
        ),
    ]);
  }
}

/// The client's default face UV: the element's bounds projected on the face.
List<double> _defaultUv(String face, List<double> from, List<double> to) => switch (face) {
      'up' || 'down' => <double>[from[0], from[2], to[0], to[2]],
      'north' || 'south' => <double>[from[0], 16 - to[1], to[0], 16 - from[1]],
      _ => <double>[from[2], 16 - to[1], to[2], 16 - from[1]],
    };
