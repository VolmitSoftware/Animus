/// The body of an NPC in its pose with what it wears and carries: the parts of
/// its figure.
library;

import 'package:block_stage/block_stage.dart' hide TextRow;

import '../../logic/item_ids.dart' show itemName;
import '../../logic/motion/body_motion.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../assets/mc_display_pose.dart';
import '../assets/mc_tint.dart';
import '../rigs/mc_armor_stand_rig.dart';
import '../rigs/mc_baby_bodies.dart';
import '../rigs/mc_body_size.dart';
import '../rigs/mc_item_layers.dart';
import '../rigs/mc_mob_bodies.dart';
import '../rigs/mc_mob_body.dart';
import '../rigs/mc_mob_worn.dart';
import '../rigs/mc_player_rig.dart';
import '../rigs/mc_rig.dart';
import '../rigs/mc_rig_mesher.dart';
import '../rigs/mc_rigs.dart';
import '../rigs/mc_trims.dart';
import '../rigs/mc_vanilla_layers.dart';
import '../scene/turns.dart';
import 'figure_drawing.dart';
import 'mob_idle.dart';
import 'mob_pose.dart';
import 'npc_armor.dart';
import 'npc_held.dart';
import 'npc_look.dart';
import 'npc_pose.dart';
import 'npc_seat.dart';
import 'npc_skin.dart';
import 'object_parts.dart';

final Map<String, McRig> _rigs = <String, McRig>{};

/// A rig that is built once: its meshes hang on its parts.
McRig _rig(String key, McRig Function() build) => _rigs.putIfAbsent(key, build);

/// The slots of armour and the layer of a body each one is worn on.
const Map<NpcSlot, String> _shells = <NpcSlot, String>{NpcSlot.head: 'helmet', NpcSlot.chest: 'chestplate', NpcSlot.legs: 'leggings', NpcSlot.feet: 'boots'};

/// Bodies that wear something on the head and no armour (`CustomHeadLayer`).
const Set<String> _crowned = <String>{'minecraft:villager', 'minecraft:wandering_trader', 'minecraft:sulfur_cube'};

const String _elytra = 'entity/equipment/wings/elytra', _riptide = 'entity/trident/trident_riptide';

final class NpcBody {
  NpcBody(this.look, this.motion, this.out, this.skin, this.time, {this.faint = false}) {
    _draw();
  }

  final NpcLook look;
  final BodyMotion motion;

  /// The parts drawn, and what of the definition is not.
  final FigureDrawing out;
  final NpcSkinChoice skin;
  final double time;

  /// Draws an invisible body too, so weak that one sees where it is.
  final bool faint;
  static const double _faintly = .15;

  /// False for a type no transport presents.
  bool known = true;

  /// Of the hit box, before the scale of the body.
  double height = 0, width = 0;
  double shadow = 0, shadowStrength = 1;

  /// How far its feet are below the seat it sits on, before the scale.
  double _sinks = 0;
  double get sinks => motion.pose == NpcPose.sitting ? _sinks : 0;

  bool get avatar => look.isPlayer || look.type == mcMannequin;
  bool get _stand => look.type == 'minecraft:armor_stand';
  bool get _small => look.armorStand?.small ?? false;

  /// From the feet of a rig to where the figure stands.
  late final Matrix4 _root;

  Matrix4 _rootOf(Matrix4 frame) => Matrix4.rotationY(-motion.bodyYaw) * sizedBy(look.scale) * frame;

  void _draw() {
    if (npcBodySize(look) case final McBodySize size) {
      height = size.height;
      width = size.width;
      shadow = size.shadow;
      shadowStrength = size.shadowStrength;
      _sinks = size.seat.attachment;
    }
    if (drawObject(out, look, time)) return;
    final McMobBody? young = look.baby ? mcBabyBody(look.type, look.settings) : null;
    final McMobBody? mob = young ?? mcMobBody(look.type, look.settings);
    if (mob != null) return _mob(mob, baby: young != null);
    if (mcBodyRig(look.type) == null) {
      known = false;
    } else if (avatar) {
      _avatar();
    } else {
      _handmade();
    }
  }

  void _avatar() {
    final bool slim = look.isPlayer && skin.slim, ghost = look.isPlayer && look.settings['gameMode'] == 'spectator';
    height = mcPoseHeight(motion.pose);
    _root = _rootOf(mcBodyFrame(motion, time));
    final McRig rig = _rig('player:$slim', () => mcPlayerRig(slim: slim));
    final ItemUse? using = motion.using ?? (look.usingItem ? ItemUse(time) : null);
    ArmHold hold(NpcSlot slot, SwingHand hand) => armHoldOf(look.equipment[slot], used: using?.hand == hand);
    final McRigPose posed = mcHumanoidPose(
      using == null ? motion : motion.copyWith(using: using),
      time,
      right: hold(NpcSlot.mainHand, SwingHand.main),
      left: hold(NpcSlot.offHand, SwingHand.off),
    );
    if (ghost) {
      // A spectator is a head that one sees through (`AvatarRenderer`).
      final McRigPose head = posed.copyWith(
        partOffsetsPx: const <String, Vector3>{},
        hidden: const <String>{'body', 'right_arm', 'left_arm', 'right_leg', 'left_leg'},
      );
      out.rig('', rig, head, skin.textureId, _root, tint: 0x26FFFFFF, surface: Surface.mixed);
      shadow = 0;
      return;
    }
    final McRigPose pose = posed.copyWith(
      hidden: <String>{
        for (final MapEntry<String, String> layer in mcPlayerLayers.entries)
          if (look.isPlayer && look.settings[layer.key] == 'hidden') layer.value,
      },
    );
    out.rig('', rig, pose, look.isPlayer ? skin.textureId : mcBodyTexture(look.type)!, _root);
    if (_cape case final String cape when look.equipment[NpcSlot.chest]?.key != 'elytra') {
      final double lean = motion.walkSpeed * 37;
      out.rig('', mcCapeRig, posed.copyWith(partRotationsDeg: <String, Vector3>{...posed.partRotationsDeg, 'cape': Vector3(-6 - lean, 180, 0)}), cape, _root);
    }
    if (motion.pose == NpcPose.spinning) _spin(rig.scale);
    _wear(rig, pose, armor: 'player');
  }

  String? get _cape => look.isPlayer && look.settings['cape'] != 'hidden' ? skin.cape : null;

  /// `SpinAttackEffectModel`: two shells that turn against each other.
  void _spin(double scale) => out.rig(
    'riptide',
    _rig('spin:$scale', () => mcVanilla.rig('spin_attack#main')!.copyWith(scale: scale)),
    McRigPose(partRotationsDeg: <String, Vector3>{'box0': Vector3(0, time * -50 % 360, 0), 'box1': Vector3(0, time * -55 % 360, 0)}),
    _riptide,
    _root,
  );

  /// The bodies with a rig written by hand.
  void _handmade() {
    final McRig rig = _rig('${look.type}:$_small', () => mcBodyRig(look.type, small: _small)!);
    // `EnderDragonRenderer` moves the model one block back along its facing.
    _root = _rootOf(_fallen(_stand ? Matrix4.identity() : Matrix4.translation(const Vector3(0, 0, -1))));
    final McRigPose pose = _stand ? mcArmorStandPose(look.armorStand ?? const NpcArmorStand()) : McRigPose.rest;
    final bool hidden = look.armorStand?.invisible ?? false;
    if (!hidden || faint) out.rig('', rig, pose, mcBodyTexture(look.type)!, _root, opacity: hidden ? _faintly : 1);
    if (look.settings['phase'] case final String phase when !_stand) {
      out.notes.add("The dragon's ${phase.replaceAll('_', ' ')} phase shows in game while it rests; the preview does not animate it.");
    }
    if (_stand) return _wear(rig, pose);
    for (final NpcItem item in look.equipment.values) {
      _notWorn(item);
    }
  }

  Matrix4 _seated(Matrix4 frame) => sinks == 0 ? frame : Matrix4.translation(Vector3(0, -sinks, 0)) * frame;

  Matrix4 _fallen(Matrix4 frame) {
    final Matrix4? fallen = mcDeathFrame(motion.death, flip: look.type.endsWith('spider') ? 180 : 90);
    return fallen == null ? frame : fallen * frame;
  }

  /// `FoxRenderer.setupRotations`: a fox that leaps or is stuck in the snow
  /// goes along with its head.
  Matrix4 _leapt(Matrix4 frame) => look.type == 'minecraft:fox' && (look.settings['pouncing'] == true || look.settings['faceplanted'] == true)
      ? Matrix4.rotationX(motion.headPitch) * frame
      : frame;

  void _notWorn(NpcItem item) => out.notes.add('${itemName(item.id)} is not drawn on ${bodyLabel(look.type).toLowerCase()} bodies.');

  /// A mob built from the client's layers: each layer over the same pose, the
  /// blocks it carries, then what it wears.
  void _mob(McMobBody mob, {required bool baby}) {
    height *= mob.growth;
    width *= mob.growth;
    shadow *= mob.growth;
    final Matrix4 frame = mob.frame ?? Matrix4.identity(), drift = mcMobDrift(look.type, time) ?? Matrix4.identity();
    _root = _rootOf(_seated(_fallen(_leapt(drift * frame))));
    McRig rigOf(String layer) => _rig('$layer*${mob.scale}+${mob.offsetPx}', () => mcMobRig(layer, scale: mob.scale, offsetPx: mob.offsetPx));
    McRigPose posed(String layer, List<String> poses) => mcMobMotion(
      look.type,
      rigOf(layer),
      mcMobPose(layer, poses),
      motion,
      time,
      settings: look.settings,
      holds: look.equipment.containsKey(NpcSlot.mainHand),
    );
    final McMobLayer first = mob.layers.first;
    final NpcItem? body = look.equipment[NpcSlot.body];
    final List<McMobLayer> worn = body == null ? const <McMobLayer>[] : mcMobBodyArmor(look.type, body.key, body.dyedColor, baby: baby);
    void draw(String name, McMobLayer layer, {Glint glint = Glint.none}) => out.rig(
      name,
      rigOf(layer.layer),
      posed(layer.layer, layer.poses.isEmpty ? first.poses : layer.poses),
      layer.texture,
      _root,
      tint: layer.tint,
      opacity: layer.opacity,
      bright: layer.bright,
      glint: glint,
    );
    for (final (int index, McMobLayer layer) in mob.layers.indexed) {
      // A carpet takes the place of what a trader's llama has on its back.
      if (worn.isNotEmpty && worn.first.layer == layer.layer) continue;
      draw(index == 0 ? '' : 'body:$index', layer);
    }
    for (final (int index, McMobLayer layer) in worn.indexed) {
      draw(index == 0 ? 'equipment:body' : 'equipment:body:overlay', layer, glint: body!.glint ? Glint.armour : Glint.none);
    }

    final McRig rig = rigOf(first.layer);
    final McRigPose pose = posed(first.layer, first.poses);
    if (mob.blocks.isNotEmpty) {
      final Matrix4 model = _root * mcRigModelToWorld(rig);
      final Map<String, Matrix4> parts = mcRigPartMatrices(rig, pose);
      for (final (int index, McMobBlock block) in mob.blocks.indexed) {
        out.block('body:block:$index', block.blockKey, model * (parts[block.part] ?? Matrix4.identity()) * block.transform);
      }
    }
    _wear(rig, pose, armor: mob.armor, baby: baby, dressed: worn.isNotEmpty, layerOf: rigOf, poseOf: (String layer) => posed(layer, first.poses));
  }

  /// What the body has on and holds. [armor] names the layers it wears armour
  /// on, [dressed] is true when its body slot is drawn already.
  void _wear(
    McRig rig,
    McRigPose pose, {
    String? armor,
    bool baby = false,
    bool dressed = false,
    McRig Function(String layer)? layerOf,
    McRigPose Function(String layer)? poseOf,
  }) {
    final bool humanoid = armor != null || _stand;
    // Every part, visible or not: an armless stand still holds items
    // (`ArmorStandModel.translateToHand`).
    final Map<String, Matrix4> parts = mcRigPartMatrices(rig, pose.copyWith(hidden: const <String>{}));
    final Matrix4 model = _root * mcRigModelToWorld(rig);
    for (final MapEntry<NpcSlot, NpcItem> worn in look.equipment.entries) {
      final NpcSlot slot = worn.key;
      final NpcItem item = worn.value;
      switch (slot) {
        case NpcSlot.mainHand || NpcSlot.offHand:
          final double raised = pose.partRotationsDeg['right_arm']?.x ?? rig.part('right_arm')?.rotationDeg.x ?? 0;
          final Held? held = mcHeld(look.type, slot, item, parts, look.settings, slim: look.isPlayer && skin.slim, baby: baby, raised: raised);
          if (held == null) {
            _notWorn(item);
          } else {
            out.item('equipment:${slot.key}', item, held.pose, model * held.at, leftHand: slot == NpcSlot.offHand);
          }
        case NpcSlot.body when dressed:
          break;
        case NpcSlot.saddle when !baby && item.key == 'saddle' && mcMobSaddles.containsKey(look.type):
          final (String layer, String texture) = mcMobSaddles[look.type]!;
          out.rig('equipment:saddle', layerOf!(layer), poseOf!(layer), texture, _root, glint: item.glint ? Glint.armour : Glint.none);
        case NpcSlot.chest when item.key == 'elytra' && humanoid:
          _wings(item, rig.scale, baby: baby || _small);
        default:
          final McArmorPiece? piece = mcArmorPiece(item);
          if (piece != null && piece.slot == slot && humanoid) {
            _armor(piece, item, pose, armor: armor, baby: baby, layerOf: layerOf, poseOf: poseOf);
          } else if (slot == NpcSlot.head && (humanoid || _crowned.contains(look.type)) && parts.containsKey('head')) {
            _headItem(model * parts['head']!, item, mcHeadFit(look.type, baby: baby));
          } else if (piece != null && humanoid) {
            out.notes.add('${itemName(item.id)} is not drawn: the client shows only ${piece.slot.key} armour in this slot.');
          } else {
            _notWorn(item);
          }
      }
    }
  }

  void _armor(
    McArmorPiece piece,
    NpcItem item,
    McRigPose pose, {
    String? armor,
    bool baby = false,
    McRig Function(String layer)? layerOf,
    McRigPose Function(String layer)? poseOf,
  }) {
    final String shell = '$armor#${_shells[piece.slot]}';
    final McRig rig =
        layerOf?.call(shell) ??
        _rig('armor:$_stand:$_small:${piece.layer.name}', () {
          final McRig full = mcHumanoidArmorRig(piece.layer, scale: _stand ? 1 : 0.9375, headPivotY: _stand ? 1 : 0, legPivotY: _stand ? 11 : 12);
          return _small ? mcSmallTransform(full) : full;
        });
    final McRigPose worn = poseOf?.call(shell) ?? pose.copyWith(hidden: const <String>{});
    final String name = 'equipment:${piece.slot.key}', texture = piece.texture(baby: baby);
    // The young wear no trims. A trim is drawn last and has the glint.
    final String? trim = baby ? null : mcTrimTexture(item, material: piece.material, legs: piece.slot == NpcSlot.legs);
    final Glint shine = item.glint ? Glint.armour : Glint.none, glint = trim == null ? shine : Glint.none;
    out.rig(name, rig, worn, texture, _root, tint: piece.dyeable ? mcOpaque(item.dyedColor ?? mcLeatherColor) : mcTintNone, glint: glint);
    if (piece.dyeable) out.rig('$name:overlay', rig, worn, '${texture}_overlay', _root, glint: glint);
    if (trim != null) out.rig('$name:trim', rig, worn, trim, _root, glint: shine);
  }

  /// `WingsLayer`: folded on the back, in the picture of a cape where there is
  /// one.
  void _wings(NpcItem item, double scale, {required bool baby}) {
    final String layer = baby ? 'elytra_baby#main' : 'elytra#main';
    final String pose = motion.gait == Gait.gliding ? 'gliding' : (motion.pose == NpcPose.sneaking ? 'sneaking' : '');
    out.rig(
      'equipment:chest',
      _rig('$layer*$scale', () => mcVanilla.rig(layer)!.copyWith(scale: scale)),
      mcMobPose(layer, <String>[pose]),
      _cape ?? _elytra,
      _root * Matrix4.translation(Vector3(0, 0, -0.125 * scale)),
      glint: item.glint ? Glint.armour : Glint.none,
    );
  }

  /// `CustomHeadLayer`: another head over the own one, 1.1875 times its size,
  /// or an item a quarter block up, turned to face forward and scaled 0.625,
  /// at the `head` display pose.
  void _headItem(Matrix4 bare, NpcItem item, HeadFit fit) {
    final Matrix4 head = bare * sizedBy(fit.scale);
    final McItemLayer? worn = mcWornHead(item);
    if (item.key == 'player_head' && item.component('profile') != null) {
      out.notes.add('${itemName(item.id)} wears its own skin in game; the preview draws the default one.');
    }
    if (worn == null) {
      return out.item(
        'equipment:head',
        item,
        McDisplayPose.head,
        head * Matrix4.translation(Vector3(0, fit.item - 0.25, 0)) * Matrix4.rotationY(180) * Matrix4.scale(0.625, -0.625, -0.625),
      );
    }
    // A rig stands on its feet; the scale and the move take that back.
    out.rig(
      'equipment:head',
      worn.rig,
      worn.pose,
      worn.textureId,
      head *
          Matrix4.translation(Vector3(0, fit.skull, 0)) *
          Matrix4.scale(1.1875, -1.1875, -1.1875) *
          Matrix4.translation(const Vector3(0, -mcRigFeetPx / 16, 0)),
      glint: item.glint ? Glint.item : Glint.none,
    );
  }
}
