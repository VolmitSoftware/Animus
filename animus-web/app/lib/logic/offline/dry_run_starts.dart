/// How a run can start, and what its event says.
part of 'dry_run.dart';

/// Events that no player is part of.
const Set<String> _playerless = <String>{
  'spawn', 'despawn', 'death', 'waypoint', 'timer', 'build_finished', 'build_paused', 'animation_finished', 'npc_proximity', 'npc_speech', 'server_start', //
};

/// An NPC is hurt by a mob here, unless the trigger asks for a player.
bool _carriesPlayer(JsonMap trigger) => !_playerless.contains(trigger['event']) && (trigger['event'] != 'damage' || trigger['players'] == true);

const String _samplePlayer = samplePlayerUuid;
final String _sampleNpc = sampleFacts['npc.uuid']! as String;
const String _otherNpc = '00000000-0000-4000-8000-000000000004', _sampleThing = '00000000-0000-4000-8000-000000000002';

const Map<String, Object?> _at = <String, Object?>{'x': 0.0, 'y': 64.0, 'z': 0.0};
const Map<String, Object?> _atBlock = <String, Object?>{'world': 'world', ..._at, 'location': '0.00,64.00,0.00,world'};

/// What a sensed trigger's run reads of the entity: the player, unless a mob
/// or vehicle has to be it.
Map<String, Object?> _entity([String type = 'minecraft:player']) => type == 'minecraft:player'
    ? <String, Object?>{..._at, 'entity': _samplePlayer, 'entity_type': type, 'entity_name': samplePlayerName}
    : <String, Object?>{..._at, 'entity': _sampleThing, 'entity_type': type, 'entity_name': ''};

/// A filter's first alternative without wildcards, namespaced like the value
/// a server reports.
String _sampleKey(Object? filter, String otherwise) {
  final String first = (asString(filter) ?? otherwise).split(',').first.replaceAll('*', '').trim();
  return withNamespace(first.isEmpty ? otherwise : first);
}

/// Sample values of the event of [trigger], read as `context.<key>`, that
/// pass the trigger's own filters.
Map<String, Object?> sampleContext(JsonMap trigger) {
  String given(String key, String otherwise) => asString(trigger[key]) ?? otherwise;
  String named(String key, String otherwise) => _sampleKey(trigger[key], otherwise);
  String said(String otherwise) => given('pattern', otherwise).replaceAll('*', '');
  Map<String, Object?> shot() => <String, Object?>{'projectile': named('projectile', 'arrow'), 'projectile_uuid': _sampleThing, 'shooter': named('shooter', 'player'), 'shooter_uuid': _samplePlayer};
  final String event = given('event', '');
  switch (event) {
    case 'interaction':
      final String action = given('action', 'interact');
      return <String, Object?>{'action': action == 'any' ? 'interact' : action.replaceFirst('sneak_', ''), 'sneaking': action.startsWith('sneak_'), 'hand': 'main_hand'};
    case 'damage':
      final bool player = trigger['players'] == true;
      return <String, Object?>{'damage': 2.0, 'attacker': player ? _samplePlayer : _sampleThing, 'attacker_type': player ? 'player' : 'mob'};
    case 'death':
      return const <String, Object?>{'killer': '', 'killer_type': ''};
    case 'entity_proximity':
      return <String, Object?>{..._entity(), 'phase': given('phase', 'enter')};
    case 'entity_collide':
      return <String, Object?>{..._entity(), 'contact': given('contact', 'side') == 'top' ? 'top' : 'side'};
    case 'hit_by_projectile':
      return <String, Object?>{..._entity(), 'projectile': named('projectile', 'arrow'), 'projectile_uuid': _sampleThing, 'stopped': false};
    case 'item_dropped':
      return <String, Object?>{..._entity(), 'item': named('item', 'bread'), 'amount': 1, 'item_entity': _sampleThing, 'thrown': trigger['thrown'] == true};
    case 'vehicle_bump':
      return <String, Object?>{..._entity('minecraft:minecart'), 'speed': 0.4, 'rider': _samplePlayer};
    case 'leash_tie' || 'leash_pass':
      return <String, Object?>{..._entity('minecraft:sheep'), 'holder': _samplePlayer, 'holder_type': 'minecraft:player'};
    case 'npc_proximity':
      return <String, Object?>{..._at, 'npc': 'guard', 'npc_uuid': _otherNpc, 'phase': given('phase', 'enter')};
    case 'npc_speech':
      return <String, Object?>{'npc': 'guard', 'npc_uuid': _otherNpc, 'text': said('Hello')};
    case 'player_join':
      return <String, Object?>{'first': trigger['first'] is bool ? trigger['first'] : true};
    case 'player_chat':
      return <String, Object?>{'message': said('hello')};
    case 'player_death':
      return const <String, Object?>{'message': 'Player fell from a high place'};
    case 'command':
      return <String, Object?>{'command': given('name', 'command'), 'alias': given('name', 'command'), 'args': const <Object?>[], 'raw_args': ''};
    case 'player_world_change':
      return <String, Object?>{'from': given('from', 'world'), 'to': given('to', 'world_nether')};
    case 'player_area':
      return <String, Object?>{'phase': given('phase', 'enter'), 'area': given('area', 'area'), 'world': given('world', 'world'), 'cause': 'move'};
    case 'player_inventory_open' || 'player_inventory_close':
      return <String, Object?>{'inventory_type': given('inventory', 'chest'), 'inventory_items': const <Object?>[], 'inventory_location': ''};
    case 'player_inventory_click':
      return <String, Object?>{'inventory_type': given('inventory', 'chest'), 'click': given('click', 'left'), 'slot': 0, 'item': named('item', 'bread')};
    case 'player_item_drop' || 'player_item_pickup' || 'player_item_consume':
      return <String, Object?>{'item': named('item', 'bread'), 'amount': 1};
    case 'player_block_click':
      return <String, Object?>{'block': named('block', 'stone'), ..._atBlock, 'click': given('click', 'right'), 'hand': 'main_hand'};
    case 'player_block_place' || 'player_block_break':
      return <String, Object?>{'block': named('block', 'stone'), ..._atBlock};
    case 'player_damaged':
      return <String, Object?>{'cause': given('cause', 'fall'), 'damage': 2.0, 'damager': trigger['damager'] == null ? '' : named('damager', 'zombie')};
    case 'player_damage_entity':
      return <String, Object?>{'entity': named('entity', 'zombie'), 'entity_uuid': _sampleThing, 'cause': 'entity_attack', 'damage': 2.0};
    case 'player_kill':
      return <String, Object?>{'entity': named('entity', 'zombie'), 'entity_uuid': _sampleThing};
    case 'projectile_launch':
      return <String, Object?>{..._atBlock, ...shot()};
    case 'projectile_hit':
      return <String, Object?>{'block': trigger['block'] == null ? '' : named('block', 'stone'), ..._atBlock, ...shot(), 'entity': trigger['entity'] == null ? '' : named('entity', 'zombie'), 'entity_uuid': ''};
    case 'entity_shoot_bow':
      return <String, Object?>{..._atBlock, ...shot(), 'bow': named('bow', 'bow'), 'force': 1.0, 'hand': 'main_hand'};
    case 'quest_started' || 'quest_stage' || 'quest_completed':
      return <String, Object?>{'quest': given('quest', 'quest'), 'stage': event == 'quest_started' ? 1 : 2, 'title': given('quest', 'quest')};
    default:
      return const <String, Object?>{};
  }
}

/// Every way to start [behavior]: its triggers (dialogue answers start from
/// prompts instead) and the entry routine.
List<DryRunStart> dryRunStarts(JsonMap behavior) {
  final String entry = asString(behavior['entry']) ?? 'main';
  final List<DryRunStart> starts = <DryRunStart>[];
  for (final Object? raw in asList(behavior['triggers'])) {
    final JsonMap trigger = asMap(raw);
    final String? id = asString(trigger['id']);
    final String event = asString(trigger['event']) ?? '?';
    if (id == null || event == 'dialogue_choice') continue;
    starts.add(DryRunStart(id, '$id: ${_eventLine(trigger)}', asString(trigger['routine']) ?? entry,
        carriesPlayer: _carriesPlayer(trigger), context: sampleContext(trigger)));
  }
  starts.add(DryRunStart(null, 'Entry routine ($entry)', entry, carriesPlayer: behavior['server'] != true));
  return starts;
}

String _eventLine(JsonMap trigger) {
  final String event = asString(trigger['event']) ?? '?';
  return switch (event) {
    'interaction' => switch (asString(trigger['action'])) {
        'attack' => 'a player left-clicks the NPC',
        'any' => 'a player clicks the NPC',
        'sneak_interact' => 'a sneaking player right-clicks the NPC',
        'sneak_attack' => 'a sneaking player left-clicks the NPC',
        'drop' => 'a player presses drop at the NPC',
        'sneak_drop' => 'a sneaking player presses drop at the NPC',
        'swap_hands' => 'a player presses swap hands at the NPC',
        'sneak_swap_hands' => 'a sneaking player presses swap hands at the NPC',
        _ => 'a player right-clicks the NPC',
      },
    'proximity' => 'a player comes within ${_number(trigger['radius']) ?? '?'} blocks',
    'timer' => 'every ${_ticks(trigger['intervalTicks'])}',
    'spawn' => 'the NPC spawns',
    'despawn' => 'the NPC despawns',
    'damage' => damageClause(trigger),
    'death' => 'the NPC dies',
    'waypoint' => 'the NPC reaches a waypoint',
    'player_join' => trigger['first'] == true ? 'a player joins for the first time' : (trigger['first'] == false ? 'a returning player joins' : 'a player joins'),
    'player_quit' => 'a player leaves',
    'player_chat' => trigger['pattern'] is String ? 'a player says "${trigger['pattern']}"' : 'a player chats',
    'command' => 'someone runs /${asString(trigger['name']) ?? '?'}',
    'server_start' => 'the server starts',
    'player_death' => 'a player dies',
    'player_respawn' => 'a player respawns',
    'player_world_change' => 'a player changes world',
    'entity_proximity' => 'an entity ${asString(trigger['phase']) == 'leave' ? 'leaves' : 'comes within'} ${_number(trigger['radius']) ?? '?'} blocks',
    'entity_collide' => asString(trigger['contact']) == 'top' ? 'an entity stands on the NPC' : 'an entity touches the NPC',
    'hit_by_projectile' => 'a projectile hits the NPC',
    'item_dropped' => trigger['thrown'] == true ? 'an item is thrown at the NPC' : 'an item is dropped within ${_number(trigger['radius']) ?? '?'} blocks',
    'vehicle_bump' => 'a minecart or boat runs into the NPC',
    'leash_tie' => 'a player leading a mob clicks the NPC',
    'leash_pass' => 'a mob on a lead comes within ${_number(trigger['radius']) ?? '?'} blocks',
    'npc_proximity' => 'another NPC ${asString(trigger['phase']) == 'leave' ? 'leaves' : 'comes within'} ${_number(trigger['radius']) ?? '?'} blocks',
    'npc_speech' => 'another NPC speaks within ${_number(trigger['radius']) ?? '?'} blocks',
    _ => event.replaceAll('_', ' '),
  };
}

String? _number(Object? value) {
  if (value is! num) return null;
  return value == value.roundToDouble() ? '${value.toInt()}' : '$value';
}

String _ticks(Object? value) {
  if (value is Map && value['expression'] is String) return '${value['expression']} ticks';
  final num ticks = value is num ? value : 0;
  final double seconds = ticks / 20;
  final String shown = seconds == seconds.roundToDouble() ? '${seconds.toInt()}' : seconds.toStringAsFixed(ticks % 2 == 0 ? 1 : 2);
  return '$ticks ${ticks == 1 ? 'tick' : 'ticks'} (${shown}s)';
}

