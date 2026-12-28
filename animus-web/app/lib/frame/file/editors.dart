import '../../model/document_kind.dart';
import '../../screens/behavior/behavior_editor.dart';
import '../../screens/chest_gui/chest_gui_editor.dart';
import '../../screens/hologram/hologram_editor.dart';
import '../../screens/menu/menu_editor.dart';
import '../../screens/npc/group/group_editor.dart';
import '../../screens/npc/npc_editor.dart';
import '../../screens/pack/pack_editor.dart';
import '../../screens/presets/presets_editor.dart';
import '../../screens/quest/quest_editor.dart';
import '../../screens/recording/recording_editor.dart';
import '../../screens/rig/rig_editor.dart';
import '../../screens/route/route_editor.dart';
import '../../screens/server_behaviors/server_behaviors_editor.dart';
import '../../screens/shop/shop_editor.dart';
import '../../screens/skin/skin_editor.dart';
import '../../screens/text_animation/text_animation_editor.dart';
import 'file_editor.dart';

/// How the files of each kind are edited.
FileEditor editors(DocumentKind kind) => switch (kind) {
      DocumentKind.npc => const NpcEditor(),
      DocumentKind.group => const GroupEditor(),
      DocumentKind.skin => const SkinEditor(),
      DocumentKind.behavior => const BehaviorEditor(),
      DocumentKind.serverBehaviors => const ServerBehaviorsEditor(),
      DocumentKind.quest => const QuestEditor(),
      DocumentKind.shop => const ShopEditor(),
      DocumentKind.inventory => const ChestGuiEditor(),
      DocumentKind.menu => const MenuEditor(),
      DocumentKind.hologram => const HologramEditor(),
      DocumentKind.textAnimation => const TextAnimationEditor(),
      DocumentKind.presets => const PresetsEditor(),
      DocumentKind.route => const RouteEditor(),
      DocumentKind.recording => const RecordingEditor(),
      DocumentKind.rig || DocumentKind.animation => RigEditor(kind),
      DocumentKind.pack => const PackEditor(),
    };
