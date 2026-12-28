import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/minecraft_ids.dart';
import 'package:animus_editor/logic/motion/speech.dart';
import 'package:animus_editor/logic/offline/behavior_memory.dart';
import 'package:animus_editor/logic/offline/behavior_run.dart';
import 'package:animus_editor/logic/offline/builtin_steps.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/preview.dart';

const String _guide = '00000000-0000-4000-9000-000000000001', _steve = '00000000-0000-4000-8000-000000000001';

/// The server of the plugin's test, which writes down what a step asks of it.
final class _World extends BuiltinWorld {
  _World(this.settings, {required this.trigger});

  final JsonMap settings;
  final String? trigger;
  final List<JsonMap> calls = <JsonMap>[];

  bool _says(String key) => settings[key] as bool? ?? true;

  @override
  String? playerName(String player) => settings['unnamed'] == true
      ? null
      : player == _steve
      ? 'Steve'
      : 'Alex';

  @override
  bool inWorld(String npc, String world) => world == 'world';

  @override
  ({List<double> at, double? yaw}) anchor(String npc, String name) {
    calls.add(<String, Object?>{'do': 'anchor', 'anchor': name});
    return (at: const <double>[5, 64, 5], yaw: 90);
  }

  @override
  bool holds(BehaviorAsk ask) {
    final JsonMap given = ask.arguments;
    final Object? player = given['player'] ?? ask.subject.player;
    bool asked(String method, JsonMap fields, bool answer) {
      calls.add(<String, Object?>{'do': method, ...fields});
      return answer;
    }

    return switch (ask.capability) {
      'animus:has-permission' => asked('hasPermission', <String, Object?>{'player': player, 'node': given['permission']}, _says('permission')),
      'animus:can-afford' => asked('affordable', <String, Object?>{'player': player, ...stepCost(given)}, _says('afford')),
      'animus:can-fit' => asked('canFit', <String, Object?>{
        'player': player,
        'item': normalizeMinecraftId(asString(given['item'])),
        'amount': given['amount'] ?? 1,
        'lore': const <Object?>[],
        'enchantments': const <String, Object?>{},
      }, _says('fits')),
      'animus:player-in-range' => asked('playerInRange', <String, Object?>{
        if (given['anyPlayer'] != true) 'player': ?player,
        'radius': given['radius'],
      }, _says('range')),
      'animus:npc-state' => asked(
        'npcStatus',
        const <String, Object?>{},
        npcStateHolds(given, spawned: _says('spawned'), health: asDouble(settings['health']) ?? 20),
      ),
      'animus:quest-status' => (settings['quest'] ?? 'none') == given['status'],
      _ => _says('commands'),
    };
  }

  @override
  JsonMap result(BehaviorAsk ask, JsonMap usual) => switch (ask.capability) {
    'animus:give-item' => <String, Object?>{'given': settings['given'] ?? usual['given']},
    'animus:take-item' => <String, Object?>{'taken': settings['taken'] ?? usual['taken']},
    'animus:charge' => _charged(ask),
    'animus:resume-patrol' => _says('patrol') ? usual : const <String, Object?>{'result': 'nothing-to-resume'},
    'animus:read-inventory' => <String, Object?>{'items': asList(settings['held'])},
    'animus:ray-trace' => settings['hit'] as JsonMap? ?? usual,
    'animus:read-block' =>
      ask.arguments['location'] == null || ask.arguments['location'] == '' ? usual : <String, Object?>{'block': settings['block'] ?? 'minecraft:stone'},
    _ => usual,
  };

  /// A payment that is refused is asked for too, but leaves nothing to show.
  JsonMap _charged(BehaviorAsk ask) {
    if (_says('afford')) return const <String, Object?>{'charged': true};
    calls.add(<String, Object?>{'do': 'charge', 'player': trigger, ...stepCost(ask.arguments)});
    return const <String, Object?>{'charged': false};
  }

  @override
  ({int ticks, BehaviorAnswer? refused}) walk(BehaviorAsk ask, StageEvent event) => switch (settings['route']) {
    final String code => (ticks: 4, refused: BehaviorAnswer.refused('failed', code, 'blocked')),
    _ => (ticks: 4, refused: null),
  };

  /// What the plugin calls on its platform for [event].
  void did(StageEvent event) {
    final JsonMap v = event.values;
    final Object? npc = event.npc == _guide
        ? null
        : event.npc == ''
        ? 'none'
        : event.npc;
    void call(String method, JsonMap fields) =>
        calls.add(<String, Object?>{'do': method, for (final MapEntry<String, Object?> field in fields.entries) field.key: ?field.value});
    JsonMap pick(List<String> keys) => <String, Object?>{for (final String key in keys) key: ?v[key]};
    final JsonMap heard = <String, Object?>{'player': v['player'], 'radius': v['radius'] ?? 0};
    switch (event.kind) {
      case 'say':
        if (asInt(v['bubbleTicks']) case final int ticks) {
          call('bubble', <String, Object?>{'text': SpeechBubble.said(asString(v['text'])!, ticks: ticks, tick: 0).text, 'ticks': ticks});
        }
        if (v['chat'] == true) call('say', <String, Object?>{...heard, 'text': v['text']});
      case 'choices':
        call('presentChoices', <String, Object?>{
          ...pick(<String>['player', 'prompt']),
          'options': <Object?>[
            for (final JsonMap option in asList(v['options']).map(asMap))
              <String, Object?>{for (final MapEntry<String, Object?> field in option.entries) field.key == 'color' ? 'colour' : field.key: field.value},
          ],
        });
      case 'message':
        v['to'] == 'nearby' ? call('messageNearby', pick(<String>['radius', 'text'])) : call('message', <String, Object?>{'npc': npc, ...v});
      case 'title' || 'actionbar' || 'sidebar':
        call(event.kind, v);
      case 'bossbar':
        call('bossBar', v);
      case 'navigate':
        v.containsKey('route') ? call('followRoute', pick(<String>['route'])) : call('navigate', pick(<String>['at', 'mode', 'speed']));
        if (v['wait'] == true) call('routeFinished', const <String, Object?>{});
      case 'play-recording':
        call('playRecording', pick(<String>['recording', 'playback']));
        if (v['wait'] == true) call('routeFinished', const <String, Object?>{});
      case 'stop-navigation':
        call('stopNavigation', v);
      case 'resume-patrol':
        call('resumePatrol', v);
      case 'look':
        v.containsKey('player') ? call('lookAtPlayer', <String, Object?>{'npc': npc, ...v}) : call('look', v);
      case 'look-close':
        call('lookClose', <String, Object?>{'npc': npc, ...v});
      case 'pose' || 'animate':
        call(event.kind, <String, Object?>{'npc': npc, ...v});
      case 'teleport':
        final JsonMap to = <String, Object?>{
          'position': v['at'],
          ...pick(<String>['to', 'world', 'yaw', 'pitch']),
        };
        v['target'] == 'npc' ? call('teleportNpc', to) : call('teleportPlayer', <String, Object?>{'player': v['player'], ...to});
      case 'set-appearance':
        call('setAppearance', v);
      case 'set-equipment':
        call('setEquipment', v);
      case 'set-attribute':
        call('setAttribute', v);
      case 'play-animation':
        call('playAnimation', v);
      case 'stop-animation':
        call('stopAnimation', v);
      case 'combat-control':
        call('combat', v);
      case 'build':
        call('build', v);
      case 'play-sound' || 'spawn-particle':
        final String method = event.kind == 'play-sound' ? 'playSound' : 'spawnParticle';
        final JsonMap fields = <String, Object?>{...v, ...heard}..remove('atPlayer');
        v.containsKey('atPlayer')
            ? call('${method}AtPlayer', <String, Object?>{'at': v['atPlayer'], ...fields})
            : call(method, <String, Object?>{'npc': npc, ...fields});
      case 'explode':
        call('explode', <String, Object?>{'point': v['at'], 'world': v['world'], 'power': v['power'], 'fire': false, 'breakBlocks': false});
      case 'open-shop' || 'open-gui':
        call('openScreen', <String, Object?>{...v, 'kind': v['kind'] == 'inventory' ? 'gui' : v['kind']});
      case 'start-quest' || 'advance-quest' || 'complete-quest':
        call(event.kind.replaceFirst('-q', 'Q'), v);
      case 'quest-objective':
        call('questObjective', v);
      case 'give-item':
        call('giveItem', v);
      case 'take-item':
        call('takeItem', v);
      case 'give-book':
        call('giveBook', v);
      case 'charge':
        call('charge', v);
      case 'read-inventory':
        call('inventory', v);
      case 'ray-trace':
        call('rayTrace', v);
      case 'read-block':
        call('blockAt', v);
      case 'command':
        call('runCommand', <String, Object?>{
          'source': v['as'],
          ...pick(<String>['player', 'command', 'permissions', 'permissionTicks']),
          'operator': v['asOperator'],
          'filledFor': trigger,
          'rawText': false,
        });
      default:
        fail('No call for ${event.kind}');
    }
  }
}

JsonMap _run(PreviewCase entry) {
  final JsonMap input = entry.input;
  final bool server = input['server'] == true;
  final String capability = asString(input['capability'])!;
  final _World world = _World(asMap(input['world']), trigger: asString(input['player']));
  final BehaviorMemory memory = BehaviorMemory(now: 1000000)..values.addAll(asMap(input['stored']));
  final BuiltinSteps steps = BuiltinSteps(memory: memory, random: entry.draws, world: world);
  final BehaviorRun run = BehaviorRun(
    id: 0,
    behavior: <String, Object?>{'id': 'example:test', if (server) 'server': true},
    routine: 'main',
    subject: (npc: server ? '' : _guide, player: asString(input['player'])),
    context: const <String, Object?>{},
    started: 0,
    limits: const BehaviorLimits(),
  );
  final bool condition = BuiltinSteps.knows(capability, condition: true);
  BuiltinOutcome play(JsonMap arguments) => steps.run(
    BehaviorAsk(
      run: run,
      tick: 0,
      capability: capability,
      condition: condition,
      arguments: arguments,
      subject: run.subject,
      path: r'$',
      depth: 0,
      fiber: 0,
      node: arguments,
    ),
  );
  asList(input['before']).forEach((Object? arguments) => play(asMap(arguments)));
  world.calls.clear();
  final BuiltinOutcome outcome = play(asMap(input['arguments']));
  if (outcome.event case final StageEvent event) world.did(event);
  final BehaviorAnswer answer = outcome.answer;
  return <String, Object?>{
    'calls': world.calls,
    if (answer.code != null) ...<String, Object?>{'refused': answer.code, 'status': answer.status} else 'result': answer.value,
    if (memory.values.isNotEmpty) 'stored': memory.values,
    if (memory.expiries.isNotEmpty) 'expiries': memory.expiries,
  };
}

void main() {
  test('should do what the plugin asks of a server for every step', () => comparePreview('builtin-steps', _run));

  test('should know every capability a behavior can use', () {
    final String schema = jsonEncode(readJson('generated/behavior.schema.json'));
    final Set<String> named = <String>{for (final RegExpMatch match in RegExp('"(animus:[a-z-]+)"').allMatches(schema)) match[1]!};
    expect(BuiltinSteps.capabilities.toSet(), named);
    expect(named, hasLength(52));
  });
}
