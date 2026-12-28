/// The kinds of windows, holograms, menus, quests, behaviors and running texts,
/// for the test that finds settings nobody can see.
library;

import 'dart:convert';

import 'package:animus_editor/config/shared_schemas.g.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';

import 'animation_kind.dart';
import 'behavior_kind.dart';
import 'chest_gui_kind.dart';
import 'hologram_kind.dart';
import 'menu_kind.dart';
import 'quest_kind.dart';
import 'settings_walk.dart';
import 'shop_kind.dart';

/// The schemas by their files.
final Map<String, JsonMap> sharedSchemaMaps = <String, JsonMap>{
  for (final MapEntry<String, String> each in sharedSchemaSources.entries)
    if (each.key.endsWith('.schema.json')) each.key: jsonDecode(each.value) as JsonMap,
};

final List<SeenKind> tradeKinds = <SeenKind>[
  shopKind(sharedSchemaMaps),
  chestGuiKind(sharedSchemaMaps),
  hologramKind(sharedSchemaMaps),
  menuKind(sharedSchemaMaps),
  questKind(sharedSchemaMaps),
  behaviorKind(sharedSchemaMaps),
  animationKind,
];
