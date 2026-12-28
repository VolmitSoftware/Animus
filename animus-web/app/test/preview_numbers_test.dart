import 'package:animus_editor/logic/gui/gui_expr.dart';
import 'package:animus_editor/logic/gui/gui_expression.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/hologram_layout.dart';
import 'package:animus_editor/logic/gui/menu_layout.dart';
import 'package:animus_editor/logic/inspect/behavior_eval.dart';
import 'package:animus_editor/logic/motion/look_close.dart';
import 'package:animus_editor/logic/motion/motion_check.dart';
import 'package:animus_editor/logic/motion/movement.dart';
import 'package:animus_editor/logic/motion/movement_profile.dart';
import 'package:animus_editor/logic/motion/path_planner.dart';
import 'package:animus_editor/logic/motion/proximity.dart';
import 'package:animus_editor/logic/motion/reach.dart';
import 'package:animus_editor/logic/motion/rig_playback.dart';
import 'package:animus_editor/logic/motion/route_pause.dart';
import 'package:animus_editor/logic/motion/schedule_plan.dart';
import 'package:animus_editor/logic/motion/viewers.dart';
import 'package:animus_editor/logic/npc/mount_seat.dart';
import 'package:animus_editor/logic/npc/npc_appearance.dart';
import 'package:animus_editor/logic/npc/npc_ranges.dart';
import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/logic/offline/behavior_run.dart';
import 'package:animus_editor/logic/offline/builtin_steps.dart';
import 'package:animus_editor/logic/offline/dry_run.dart';
import 'package:animus_editor/logic/quest/quest_marks.dart';
import 'package:animus_editor/screens/town/town_home.dart';
import 'package:animus_editor/screens/town/town_person.dart';
import 'package:animus_editor/screens/town/town_run.dart';
import 'package:animus_editor/screens/town/town_triggers.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

JsonMap _way(PathLimits limits) => <String, Object?>{
  'visited': limits.visited,
  'frontier': limits.frontier,
  'length': limits.length,
  'partial': limits.partial,
};

JsonMap _profile(MovementProfile body) => <String, Object?>{
  'modes': <String>[for (final PathMode mode in body.modes) mode.name]..sort(),
  'step': body.stepHeight,
  'jump': body.jumpHeight,
  'fall': body.maximumFall,
  'diagonals': body.diagonals,
  'climbs': body.climbs,
  'doors': body.opensDoors,
};

/// Whether a run of [event] has a player: a hit when players are asked for, an
/// answer always, as it starts from the prompt a player got.
bool _carriesPlayer(String event) =>
    event == 'dialogue_choice' ||
    dryRunStarts(<String, Object?>{
      'entry': 'main',
      'triggers': <Object?>[
        <String, Object?>{'id': 'test', 'event': event, 'players': true},
      ],
    }).singleWhere((DryRunStart start) => start.id == 'test').carriesPlayer;

JsonMap _numbers(PreviewCase entry) {
  const BehaviorLimits run = BehaviorLimits();
  return switch (entry.name) {
    'pressing' => <String, Object?>{'reach': pressReach, 'ticks': pressTicks},
    'coming near' => <String, Object?>{'every': nearTicks, 'most': nearMost},
    'looking' => <String, Object?>{'every': LookClose.intervalTicks, 'sightChecks': LookClose.sightChecks},
    'looking without settings' => <String, Object?>{
      'range': const LookClose().range,
      'switchTicks': const LookClose().switchTicks,
      'active': const RandomLook().active,
      'delayTicks': const RandomLook().delayTicks,
      'yaw': <double>[const RandomLook().yaw.$1, const RandomLook().yaw.$2],
      'pitch': <double>[const RandomLook().pitch.$1, const RandomLook().pitch.$2],
    },
    'moving without settings' => <String, Object?>{
      'gravity': const MovementSettings().gravity,
      'avoidWater': const MovementSettings().avoidWater,
      'openDoors': const MovementSettings().openDoors,
      'style': const MovementSettings().style.name,
      'swims': const MovementSettings().autoSwim,
      'crawls': const MovementSettings().autoCrawl,
    },
    'pausing a route' => <String, Object?>{'every': RoutePause.checkTicks},
    'a route' => <String, Object?>{
      'points': routeMaxPoints,
      'centres': routeMaxWanderCentres,
      'guides': routeMaxGuides,
      'coordinates': routeMaxCoordinates,
      'wait': routeMaxWait,
      'jitter': routeMaxJitter,
      'weight': routeMaxWeight,
      'junctions': routeMaxJunctions,
      'linkDistance': routeDefaultLinkDistance,
      'orders': routeOrders,
      'seeds': routeSeeds,
      'starts': routeStartOffsets,
      'modes': routeModes,
      'fields': routeFields.toList()..sort(),
      'styles': movementStyles,
    },
    'moving' => <String, Object?>{'slowest': minimumSpeed, 'fastest': maximumSpeed, 'crawlHeight': crawlHeight, 'segment': motionSegment, 'cells': motionCells},
    'a way all the way' => _way(const PathLimits()),
    'a way as far as it goes' => _way(const PathLimits(partial: true)),
    'rigs' => <String, Object?>{'layers': rigLayers, 'sampleTicks': rigSampleTicks},
    'holograms' => <String, Object?>{
      'row': holoRow,
      'reach': hologramReach,
      'slack': hologramSlack,
      'letter': menuLetter,
      'menuReach': menuReach,
      'readEvery': menuContentTicks,
    },
    'quest marks' => <String, Object?>{
      'lift': questMarkLift,
      'range': questMarkRange,
      'scale': questMarkScale,
      'offer': QuestMark.offer.text,
      'task': QuestMark.task.text,
    },
    'a day' => <String, Object?>{
      'ticks': dayTicks,
      'every': scheduleStepTicks,
      'retrySeconds': scheduleRetrySeconds,
      'speed': scheduleSpeed,
      'eyes': scheduleEyes,
      'facing': scheduleFacing,
    },
    'how far' => <String, Object?>{
      'look': <double>[const LookClose().range, rangeBounds['look']!.$1, rangeBounds['look']!.$2],
      'pause': rangeBounds['pause']!.$2,
      'mount': <double>[mountRange, rangeBounds['mount']!.$2],
      'viewers': rangeBounds['viewers']!.$2,
      'text': <double>[rangeBounds['text']!.$1, rangeBounds['text']!.$2],
      'bossBar': <double>[bossBarRange, rangeBounds['bossBar']!.$2],
    },
    'a town' => <String, Object?>{
      'viewDistance': townViewDistance,
      'wakeTicks': patrolWakeTicks,
      'homeTicks': homeTicks,
      'fightTicks': fightTicks,
      'atHome': atHome,
      'homeSpeed': homeSpeed,
      'rideSpeed': rideSpeed,
      'ridePermission': ridePermission,
      'seatPermission': seatPermission,
      'answerRange': TownRun.answerRange,
      'answerSeconds': TownRun.answerSeconds,
      'cooldownTicks': triggerCooldownTicks,
      'perNpc': triggersPerNpc,
      'perTrigger': runsPerTrigger,
      'waitsPerNpc': waitsPerNpc,
      'waitsPerTrigger': waitsPerTrigger,
      'waitTicks': triggerWaitTicks,
    },
    'a behavior' => <String, Object?>{
      'executions': run.executions,
      'fibers': run.fibers,
      'inFlight': run.inFlight,
      'workPerTick': run.workPerTick,
      'totalSteps': run.totalSteps,
      'lifetimeTicks': run.lifetimeTicks,
      'callDepth': run.callDepth,
      'walkTicks': builtinWaitTicks,
      'npcOnly': npcOnlyCapabilities.toList()..sort(),
    },
    'expressions' => <String, Object?>{
      'visits': behaviorMaxSteps,
      'text': behaviorMaxText,
      'items': behaviorMaxItems,
      'keyLength': behaviorMaxKeyLength,
      'nesting': behaviorMaxNesting,
      'valueBytes': behaviorMaxValueBytes,
      'players': behaviorMaxPlayers,
      'npcs': behaviorMaxNpcs,
      'guiLength': guiExpressionMaxLength,
      'guiDepth': previewMaxExprDepth,
    },
    'text filled into steps' => <String, Object?>{for (final String capability in entry.output.keys) capability: BuiltinSteps.holes(capability).name},
    'events' => <String, Object?>{for (final String event in entry.output.keys) event: _carriesPlayer(event)},
    'babies' => <String, Object?>{'types': babyBodies.toList()..sort()},
    'bodies' => <String, Object?>{'poses': npcPoses, 'living': livingBodies.toList()..sort(), 'lines': hologramMaxLines},
    _ => throw StateError('Nobody holds the numbers of ${entry.name}'),
  };
}

Object? _answer(PreviewCase entry) {
  if (entry.input['do'] == 'numbers') return _numbers(entry);
  final String type = entry.input['type']! as String;
  final double width = entry.number('width'), height = entry.number('height');
  return <String, Object?>{
    'own': _profile(MovementProfile.ofBody(type, width, height)),
    'routes': <Object?>[for (final PathMode mode in PathMode.values) _profile(MovementProfile.onRoute(type, width, height, mode))],
    'falls': bodyFalls(type),
    'sinks': bodySinks(type),
  };
}

void main() {
  test('should hold the numbers and lists of the plugin', () => comparePreview('numbers', _answer));
}
