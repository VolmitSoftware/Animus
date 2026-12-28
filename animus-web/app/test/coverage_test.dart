import 'package:test/test.dart';

import 'support/coverage/file_kinds.dart';
import 'support/coverage/npc_kind.dart';
import 'support/coverage/rig_kind.dart';
import 'support/coverage/settings_walk.dart';
import 'support/coverage/trade_kinds.dart';
import 'support/coverage/way_kinds.dart';

void main() {
  final List<SeenKind> kinds = <SeenKind>[
    npcKind(sharedSchemaMaps),
    groupKind(sharedSchemaMaps),
    rigKind(sharedSchemaMaps),
    clipKind(sharedSchemaMaps),
    presetsKind(sharedSchemaMaps),
    packKind(sharedSchemaMaps),
    serverBehaviorsKind(sharedSchemaMaps),
    routeKind(sharedSchemaMaps),
    recordingKind(sharedSchemaMaps),
  ];

  test('should look at the settings of every schema', () {
    final Set<String> seen = <String>{
      for (final SeenKind kind in kinds.followedBy(tradeKinds)) kind.schema,
      // What the editor and the server say to each other, no file of a workspace.
      'editor-v1.schema.json',
      // The chests of Gloss, which Animus writes with a schema of its own.
      'gloss/gloss-inventories.schema.json',
    };
    expect(sharedSchemaMaps.keys.toSet().difference(seen), isEmpty);
  });

  for (final SeenKind kind in kinds) {
    test('should show every setting of a ${kind.name}, or say why it does not', () {
      final SettingsSeen found = walkSettings(kind);
      expect(found.missing.entries.map((MapEntry<String, String> each) => '${each.key}: ${each.value}').join('\n'), '');
      expect(found.stale, isEmpty);
    });
  }
}
