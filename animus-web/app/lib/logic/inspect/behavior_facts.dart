/// What a server knows while a behavior runs. The dry run asks [sampleBook],
/// which knows one player and one NPC.
library;

import '../gui/gui_json.dart';

/// The player every preview and test run knows.
const String samplePlayerName = 'Steve', samplePlayerUuid = '8667ba71-b85a-4004-af54-457a9734eed7';

/// Sample answers to facts a server would give.
const Map<String, Object?> sampleFacts = <String, Object?>{
  'player.name': samplePlayerName,
  'player.uuid': samplePlayerUuid,
  'player.online': true,
  'player.health': 20.0,
  'player.max_health': 20.0,
  'player.food': 20.0,
  'player.level': 0.0,
  'player.world': 'world',
  'player.x': 0.0,
  'player.y': 64.0,
  'player.z': 0.0,
  'player.location': '0.00,64.00,0.00,world',
  'player.gamemode': 'survival',
  'player.op': false,
  'player.sneaking': false,
  'player.flying': false,
  'player.item_in_hand': 'minecraft:air',
  'player.item_in_hand_amount': 0.0,
  'npc.name': 'NPC',
  'npc.id': 'local/npc',
  'npc.uuid': '00000000-0000-4000-8000-000000000001',
  'npc.spawned': true,
  'npc.health': 20.0,
  'npc.world': 'world',
  'npc.x': 0.0,
  'npc.y': 64.0,
  'npc.z': 0.0,
  'npc.location': '0.00,64.00,0.00,world',
  'npc.citizens_id': '',
  'npc.behaviors': <Object?>[],
  'server.online_players': 1.0,
  'server.max_players': 20.0,
  'server.tick': 0.0,
  'server.time_millis': 0.0,
  'server.players': <Object?>[samplePlayerUuid],
};

/// The time the dry run reads as now(): noon on 1 January 2026, UTC.
const double sampleNow = 1767268800000.0;

/// The answers behind `player.`, `npc.` and `server.` facts, `player_info`,
/// `players_near` and the other functions that ask about the server. Ids are
/// UUIDs in lower case.
class FactBook {
  const FactBook({
    this.player,
    this.npc,
    this.players = const <String, JsonMap>{},
    this.npcs = const <String, JsonMap>{},
    this.server = const <String, Object?>{},
    this.worlds = const <String, String>{},
    this.now = 0,
    this.anyName,
    this.playerFlags = const <String, Object?>{},
    this.npcFlags = const <String, Object?>{},
    this.expiries = const <String, double>{},
    this.playerExpiries = const <String, double>{},
  });

  /// Who started the run, and the NPC it runs on; null where there is none.
  final String? player, npc;
  final Map<String, JsonMap> players, npcs;
  final JsonMap server;

  /// World names, keys and UUIDs in lower case to the name facts use.
  final Map<String, String> worlds;
  final double now;

  /// The player whom `player_named` finds by any name; null to look the
  /// name up.
  final String? anyName;

  /// `<uuid>/<name>` to a value or an expiry in epoch milliseconds.
  final Map<String, Object?> playerFlags, npcFlags;

  /// `<scope>/<name>` to an expiry in epoch milliseconds.
  final Map<String, double> expiries;
  final Map<String, double> playerExpiries;

  /// [reference] in the form the facts use; one no world has stays as it is.
  String world(String reference) => worlds[reference.toLowerCase()] ?? reference;

  static JsonMap _sample(String root) => <String, Object?>{
    for (final MapEntry<String, Object?> fact in sampleFacts.entries)
      if (fact.key.startsWith('$root.')) fact.key.substring(root.length + 1): fact.value,
  };
}

/// One player and one NPC on a server with the three vanilla worlds.
final FactBook sampleBook = FactBook(
  player: samplePlayerUuid,
  npc: sampleFacts['npc.uuid']! as String,
  players: <String, JsonMap>{samplePlayerUuid: FactBook._sample('player')},
  npcs: <String, JsonMap>{sampleFacts['npc.uuid']! as String: FactBook._sample('npc')},
  server: FactBook._sample('server'),
  worlds: const <String, String>{
    'minecraft:overworld': 'world',
    'overworld': 'world',
    'minecraft:the_nether': 'world_nether',
    'the_nether': 'world_nether',
    'minecraft:the_end': 'world_the_end',
    'the_end': 'world_the_end',
  },
  now: sampleNow,
  anyName: samplePlayerUuid,
);
