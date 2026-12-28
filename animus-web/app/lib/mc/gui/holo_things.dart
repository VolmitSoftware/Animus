/// What a hologram or a floating menu shows, as the things of a stage: each
/// piece as the renderer of its display entity draws it.
library;

import 'package:block_stage/block_stage.dart';

import '../../logic/gui/holo_piece.dart';
import '../../logic/motion/place.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../assets/mc_display_pose.dart';
import '../assets/mc_uv.dart' show mcBlockSheet, mcItemSheet;
import '../npc/figure_drawing.dart' show UndrawnItem;
import '../npc/mc_text.dart';
import '../npc/npc_look.dart';
import '../npc/npc_picture.dart';
import '../../logic/gui/gui_text.dart' show guiDisplayRows;
import '../scene/figure_models.dart';
import 'worn_head.dart';
import 'screen/screen_sheet.dart' show ScreenItem;

/// The things, and what of the document is not among them.
typedef HoloPicture = ({List<StageThing> things, List<String> notes, List<UndrawnItem> undrawn, bool waits});

/// Blocks that a view range of 1 stands for.
const double _viewRange = 64;

/// How solid the letters of a display with [opacity] are: the client takes 0
/// to 3 for none given, and its shader drops what is under a tenth.
double displayOpacity(int opacity) {
  if (opacity <= 3) return 1;
  final double alpha = opacity.clamp(0, 255) / 255;
  return alpha < 0.1 ? 0 : alpha;
}

/// [pieces] under [key] and their slots. [headSkin] is the picture of an
/// account's skin, when it is known. [time] moves the mobs.
HoloPicture holoPicture(Map<String, HoloPiece> pieces, {required String key, FigureModels? models, double time = 0, String? Function(String player)? headSkin}) {
  final _Drawing drawing = _Drawing(models, time, headSkin);
  pieces.forEach((String slot, HoloPiece piece) => drawing.add('$key/$slot', piece));
  return (things: drawing.things, notes: drawing.notes, undrawn: drawing.undrawn, waits: drawing.waits);
}

final class _Drawing {
  _Drawing(this.models, this.time, this.headSkin);

  final FigureModels? models;
  final double time;
  final String? Function(String player)? headSkin;
  final List<StageThing> things = <StageThing>[];
  final List<String> notes = <String>[];
  final List<UndrawnItem> undrawn = <UndrawnItem>[];
  bool waits = false;

  void add(String key, HoloPiece piece) {
    switch (piece) {
      case HoloText():
        _text(key, piece);
      case HoloItem():
        _item(key, piece);
      case HoloBlock():
        _block(key, piece);
      case HoloEntity():
        _entity(key, piece);
      case HoloBox():
        final double half = piece.width / 2;
        things.add(Figure(key, place: Matrix4.translation(vectorOf(piece.at)), press: Bounds3(Vector3(-half, 0, -half), Vector3(half, piece.height, half))));
    }
  }

  static Matrix4 _own(HoloDisplay piece) => Matrix4.translation(vectorOf(piece.move)) * Matrix4.scale(piece.scale.x, piece.scale.y, piece.scale.z);

  static Matrix4 _place(HoloPiece piece) => Matrix4.placed(vectorOf(piece.at), yaw: piece.yaw) * Matrix4.rotationX(piece.pitch);

  static StageLight? _light(HoloStyle style) => style.light == null ? null : StageLight(style.light!.sky.toDouble(), style.light!.block.toDouble());

  void _text(String key, HoloText piece) {
    final HoloStyle style = piece.style;
    things.add(WorldText(
      key,
      place: vectorOf(piece.at),
      rows: stageRows(guiDisplayRows(<String>[piece.text], sample: false).single),
      billboard: Billboard.values.byName(style.billboard.name),
      yaw: piece.yaw,
      pitch: piece.pitch,
      transform: _own(piece),
      align: TextAlign.values.byName(style.alignment.name),
      lineWidth: style.lineWidth.toDouble(),
      plate: style.background,
      shadow: style.shadow,
      seeThrough: style.seeThrough,
      opacity: displayOpacity(style.opacity),
      range: style.viewRange * _viewRange,
      light: _light(style),
    ));
    if (style.shadowRadius > 0) {
      things.add(Figure('$key/shadow', place: Matrix4.translation(vectorOf(piece.at)), parts: const <FigurePart>[], shadow: style.shadowRadius, shadowStrength: style.shadowStrength, pressable: false));
    }
  }

  void _pieces(String key, HoloDisplay piece, String id, ModelPieces? found, Matrix4 own, {bool glint = false, String? skin}) {
    if (found == null) return;
    waits = waits || found.waits;
    if (found.missing case final String reason) undrawn.add((item: id.startsWith('minecraft:') ? id.substring(10) : id, reason: reason));
    final HoloStyle style = piece.style;
    things.add(Figure(
      key,
      place: _place(piece),
      billboard: Billboard.values.byName(style.billboard.name),
      parts: wornHead(found, skin).parts('it', own, glint: glint),
      glow: style.glow == null ? null : 0xFF000000 | style.glow!,
      shadow: style.shadowRadius,
      shadowStrength: style.shadowStrength,
      range: style.viewRange * _viewRange,
      light: _light(style),
    ));
  }

  void _block(String key, HoloBlock piece) {
    final String state = piece.block.startsWith('minecraft:') ? piece.block.substring(10) : piece.block;
    final String id = state.split('[').first;
    final ModelPieces? coded = models?.block(id).missing == null ? null : models?.item(id, McDisplayPose.none);
    if (coded != null && coded.pieces.isNotEmpty && coded.pieces.every((ModelPiece each) => each.texture != mcItemSheet && each.texture != mcBlockSheet)) {
      return _pieces(key, piece, state, coded, _own(piece) * Matrix4.translation(const Vector3(.5, .5, .5)) * Matrix4.rotationY(_turnOf(id, state)));
    }
    _pieces(key, piece, state, models?.block(state), _own(piece));
  }

  /// How far `BuiltInBlockModels` turns a block that the client draws with code
  /// from the way its item stands.
  static double _turnOf(String id, String state) {
    String? value(String property) => RegExp('[\\[,]$property=([a-z0-9]+)').firstMatch(state)?.group(1);
    final double facing = const <String, double>{'south': 0, 'west': 90, 'east': 270}[value('facing')] ?? 180;
    if (id.endsWith('chest')) return -facing;
    if (id == 'decorated_pot') return 180 - facing;
    return -22.5 * (int.tryParse(value('rotation') ?? '') ?? 0);
  }

  static McDisplayPose _posed(HoloItemPose pose) => switch (pose) {
        HoloItemPose.none => McDisplayPose.none,
        HoloItemPose.gui => McDisplayPose.gui,
        // The plugin shows heads in the pose of an item frame.
        HoloItemPose.head => McDisplayPose.fixed,
      };

  void _item(String key, HoloItem piece) {
    final ScreenItem look = ScreenItem.of(piece.item.id, components: piece.item.components);
    if (piece.item.model case final int model) notes.add('A resource pack may give ${look.key} another look for the model $model.');
    final String? player = piece.item.head;
    // `ItemDisplayRenderer` turns the item to face the viewer.
    _pieces(key, piece, look.key, models?.item(look.key, _posed(piece.pose), dye: look.dye), _own(piece) * Matrix4.rotationY(180), glint: look.glint, skin: player == null ? null : headSkin?.call(player));
  }

  void _entity(String key, HoloEntity piece) {
    final NpcLook look = NpcLook(type: piece.entity, name: '', nameplateVisible: false, yawDeg: piece.yaw);
    final NpcPicture mob = npcPicture(look, motionOf(look).copyWith(place: piece.at), key: key, models: models, time: time);
    if (!mob.presentable) {
      notes.add('${bodyLabel(piece.entity)} is not a mob the preview knows.');
      return;
    }
    notes.addAll(mob.notes);
    undrawn.addAll(mob.undrawn);
    waits = waits || mob.waits;
    things.addAll(mob.things);
  }
}

/// Where displays are on their way to a new place: the client takes the ticks
/// of the piece for it.
final class HoloGlide {
  final Map<String, ({HoloDisplay from, HoloDisplay to, double since})> _ways = <String, ({HoloDisplay from, HoloDisplay to, double since})>{};

  /// Whether something is still on its way at [tick].
  bool moves(double tick) => _ways.values.any((({HoloDisplay from, HoloDisplay to, double since}) way) => !identical(way.from, way.to) && tick < way.since + way.to.ticks);

  /// [pieces] as they stand at [tick].
  Map<String, HoloPiece> at(Map<String, HoloPiece> pieces, double tick) {
    _ways.removeWhere((String slot, _) => pieces[slot] is! HoloDisplay);
    return <String, HoloPiece>{
      for (final MapEntry<String, HoloPiece> each in pieces.entries)
        each.key: switch (each.value) {
          final HoloDisplay piece => _at(each.key, piece, tick),
          final HoloPiece other => other,
        },
    };
  }

  static bool _alike(HoloDisplay a, HoloDisplay b) => a.at == b.at && a.scale == b.scale && a.move == b.move;

  HoloDisplay _at(String slot, HoloDisplay piece, double tick) {
    final ({HoloDisplay from, HoloDisplay to, double since})? way = _ways[slot];
    if (way == null || tick < way.since) {
      _ways[slot] = (from: piece, to: piece, since: tick);
      return piece;
    }
    if (!_alike(way.to, piece)) {
      _ways[slot] = (from: _between(way, tick, way.to), to: piece, since: tick);
    }
    return _between(_ways[slot]!, tick, piece);
  }

  static HoloDisplay _between(({HoloDisplay from, HoloDisplay to, double since}) way, double tick, HoloDisplay look) {
    final double share = way.to.ticks <= 0 ? 1 : ((tick - way.since) / way.to.ticks).clamp(0, 1);
    Place mixed(Place from, Place to) => from.towards(to, share);
    if (share >= 1) return look;
    return look.placed(mixed(way.from.at, way.to.at), scale: mixed(way.from.scale, way.to.scale), move: mixed(way.from.move, way.to.move));
  }
}
