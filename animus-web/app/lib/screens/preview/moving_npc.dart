import 'package:block_stage/block_stage.dart' show Vector3;

import '../../frame/editor_scope.dart' hide Place;
import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/rig_show.dart';
import '../../logic/recording/recording_play.dart' show RecordedItems;
import '../../logic/rig_sampler.dart' show Rig;
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../mc/rigs/mc_rigs.dart' show mcMannequin;
import '../../mc/scene/figure_models.dart';
import 'npc_mount.dart' show rigOf;
import 'npc_subject.dart';
import 'worn_skin.dart';

/// An NPC on its way, such as along a route: its body with skin, items and rig
/// at any moment of it.
final class MovingNpc {
  MovingNpc(Editor editor, void Function() changed) : skin = WornSkin(editor, changed);

  final WornSkin skin;
  final RecordedItems _items = RecordedItems();
  NpcSubject? _npc;
  NpcRig? _rig;
  RigShow? _bones;
  bool Function(int tick)? _walking;
  (JsonMap, NpcLook)? _dressed;

  NpcSubject get npc => _npc!;
  NpcLook get look => _npc!.look;

  /// Whether it turns as a mob does, and not as a player.
  bool get mob => !look.isPlayer && look.type != mcMannequin;

  void take(NpcSubject next) {
    if (identical(next, _npc)) return;
    _npc = next;
    _rig = rigOf(next);
    _dressed = null;
    _show();
  }

  /// A way begins. Its rig shows by itself whether it is [walking].
  void go(bool Function(int tick) walking) {
    _walking = walking;
    _show();
  }

  void _show() => _bones = switch (_rig?.rig) {
    final Rig rig => RigShow(rig, _npc!.clip, walking: _walking ?? (int _) => false),
    null => null,
  };

  NpcLook _lookIn(Map<String, JsonMap?> items) {
    if (items.isEmpty) return look;
    final JsonMap json = _items.on(npc.json, items);
    if (_dressed case (final JsonMap of, final NpcLook made) when identical(of, json)) return made;
    final NpcLook made = NpcLook.fromDefinition(json);
    _dressed = (json, made);
    return made;
  }

  /// It at [tick] of its way doing [motion], whose place is one of the world,
  /// on a stage with its zero at [origin]. [items] is what a recording has put
  /// on it.
  NpcPicture at(
    double tick,
    BodyMotion motion, {
    required Vector3 origin,
    String key = 'npc',
    FigureModels? models,
    double? time,
    Map<String, JsonMap?> items = const <String, JsonMap?>{},
  }) => npcWithRig(
    _lookIn(items),
    motion.copyWith(place: motion.place - placeOf(origin)),
    key: key,
    models: models,
    skin: skin.choose(npc),
    time: time ?? tick,
    rig: _rig,
    bones: _bones?.posesAt(tick),
    faint: true,
  );
}
