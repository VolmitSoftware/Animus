import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_tabs.dart' show shopModuleKey;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';

/// Vanilla villager professions, for the title of the trading screen.
const List<String> villagerProfessions = <String>[
  'minecraft:none',
  'minecraft:armorer',
  'minecraft:butcher',
  'minecraft:cartographer',
  'minecraft:cleric',
  'minecraft:farmer',
  'minecraft:fisherman',
  'minecraft:fletcher',
  'minecraft:leatherworker',
  'minecraft:librarian',
  'minecraft:mason',
  'minecraft:nitwit',
  'minecraft:shepherd',
  'minecraft:toolsmith',
  'minecraft:weaponsmith',
];

/// The levels as the title of the trading screen has them, from 1.
const List<String> villagerLevels = <String>['Novice', 'Apprentice', 'Journeyman', 'Expert', 'Master'];

/// Whether an NPC looks like a villager, the only body with a profession.
bool isVillagerBody(JsonMap npc) => const <String>{'minecraft:villager', 'villager'}.contains(npc['type']);

/// The shop module of an NPC, or of the values that a trait group shares.
JsonMap shopModuleIn(DocumentKind kind, Object? json) {
  final JsonMap holder = kind == DocumentKind.group ? asMap(asMap(json)['values']) : asMap(json);
  return asMap(asMap(holder['modules'])[shopModuleKey]);
}

/// [json] with [module] as its shop module, or without one.
JsonMap withShopModule(DocumentKind kind, JsonMap json, JsonMap? module) {
  JsonMap put(JsonMap holder) {
    final JsonMap modules = <String, Object?>{...asMap(holder['modules'])};
    if (module == null) {
      modules.remove(shopModuleKey);
    } else {
      modules[shopModuleKey] = module;
    }
    final JsonMap out = <String, Object?>{...holder, 'modules': modules};
    if (modules.isEmpty) out.remove('modules');
    return out;
  }

  return kind == DocumentKind.group ? <String, Object?>{...json, 'values': put(asMap(json['values']))} : put(json);
}

/// The NPCs and trait groups that open [shop].
List<AnimusDocument> shopUsers(Iterable<AnimusDocument> documents, String shop) => <AnimusDocument>[
      for (final AnimusDocument document in documents)
        if ((document.kind == DocumentKind.npc || document.kind == DocumentKind.group) && shopModuleIn(document.kind, document.json)['shop'] == shop) document,
    ];

/// [json] with [value] under [key], or without it for null.
JsonMap withField(JsonMap json, String key, Object? value) {
  final JsonMap out = <String, Object?>{...json};
  if (value == null) {
    out.remove(key);
  } else {
    out[key] = value;
  }
  return out;
}
