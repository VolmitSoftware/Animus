/// The tabs an NPC or trait group form is cut into, and which settings each
/// tab keeps behind Advanced. Simple shows the common fields; when a field
/// it hides holds a value, the tab counts it ("2 advanced settings") so
/// nothing that changes the NPC is out of sight. Pure Dart.
library;

import 'combat_settings.dart' show combatModule;
import 'health_settings.dart' show healthModule;
import 'npc_appearance.dart' show bodySettingsTypes, clickRedirectField, npcTraits;
import 'npc_attributes.dart' show attributesField;
import 'mount_seat.dart' show mountModuleKey, seatModuleKey;
import 'route_model.dart' show navigationModule;

const String shopModuleKey = 'animus:shop';

/// Root keys some tab edits; the rest show under Other fields on More.
final Set<String> npcLaidOut = <String>{
  'schemaVersion',
  'revision',
  'uuid',
  'id',
  'group',
  'name',
  'type',
  'spawned',
  'position',
  'skin',
  'behaviors',
  'modules',
  'tags',
  'equipment',
  'owner',
  'rig',
  'disguise',
  'pose',
  'armorStand',
  ...bodySettingsTypes.keys,
  'bossBar',
  'viewers',
  clickRedirectField,
  'hologram',
  'nameplate',
  'inventory',
  'poses',
  'anchors',
  'movement',
  'groups',
  'skins',
  attributesField,
  ...npcTraits,
};

/// Modules with a tab of their own (Movement, Talk and trade, Combat).
const Set<String> tabModules = <String>{navigationModule, combatModule, healthModule, shopModuleKey, mountModuleKey, seatModuleKey};

enum NpcTab {
  basics('Basics', advanced: false),
  members('Members', advanced: false),
  look('Look', advanced: false),
  movement('Movement', advanced: false),
  talk('Talk and trade', advanced: false),
  combat('Combat', advanced: false),
  more('More', advanced: true);

  const NpcTab(this.label, {required this.advanced});

  final String label;

  /// Shown in Advanced only.
  final bool advanced;

  /// The tab in the address: "Talk and trade" is `talk-and-trade`. More keeps
  /// the slug of its first name.
  String get slug => this == more ? 'modules' : label.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');

  /// The tab that slug [slug] names, also by the addresses of tabs that are
  /// now part of another one.
  static NpcTab? parse(String? slug) => switch (slug) {
        'attributes' => more,
        'integrations' => look,
        _ => values.where((NpcTab tab) => tab.slug == slug).firstOrNull,
      };
}

/// Root keys an importer writes for its own records, never a setting.
const Set<String> importRecordKeys = <String>{'migration'};
