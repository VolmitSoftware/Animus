import '../../model/document_kind.dart';
import '../../screens/behavior/list.dart';
import '../../screens/chest_gui/list.dart';
import '../../screens/conversation/list.dart';
import '../../screens/hologram/list.dart';
import '../../screens/menu/list.dart';
import '../../screens/npc/group/list.dart';
import '../../screens/pack/list.dart';
import '../../screens/quest/list.dart';
import '../../screens/recording/list.dart';
import '../../screens/rig/list.dart';
import '../../screens/route/list.dart';
import '../../screens/shop/list.dart';
import '../../screens/skin/list.dart';
import '../../screens/text_animation/list.dart';
import '../editor_view.dart';
import 'list_spec.dart';

/// The list for [list]. NPCs have a tab of their own, and the presets and the
/// server behaviors are one file each.
ListSpec? specOf(LibraryList list) => switch (list.kind) {
      DocumentKind.behavior => list.conversations ? conversationList : behaviorList,
      DocumentKind.quest => questList,
      DocumentKind.shop => shopList,
      DocumentKind.hologram => hologramList,
      DocumentKind.inventory => chestGuiList,
      DocumentKind.menu => menuList,
      DocumentKind.textAnimation => textAnimationList,
      DocumentKind.route => routeList,
      DocumentKind.recording => recordingList,
      DocumentKind.skin => skinList,
      DocumentKind.rig => rigList,
      DocumentKind.animation => animationList,
      DocumentKind.group => groupList,
      DocumentKind.pack => packList,
      DocumentKind.npc || DocumentKind.presets || DocumentKind.serverBehaviors => null,
    };
