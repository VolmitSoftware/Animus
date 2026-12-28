/// What a mob moves while it stands still, as its model's `setupAnim` does
/// with the age of the entity. A mob that is not here rests.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../rigs/mc_mob_body.dart' show mcFlag, mcNumber;

const double _degrees = 180 / math.pi;

/// Turns in degrees that take the place of those of the resting parts, and
/// moves away from where the parts rest, in pixels.
typedef MobIdle = ({Map<String, Vector3> turns, Map<String, Vector3> moves});

const MobIdle _still = (turns: <String, Vector3>{}, moves: <String, Vector3>{});

/// The idle of [type] at [time] in ticks; [holds] is true with something in
/// the hand.
MobIdle mcMobIdle(String type, Map<String, Object?> settings, double time, {bool holds = false}) => switch (type) {
      'minecraft:allay' => _allay(time, holds: holds),
      'minecraft:bat' => _bat(time),
      'minecraft:bee' => _bee(time, angry: mcFlag(settings, 'angry')),
      'minecraft:blaze' => _blaze(time),
      'minecraft:breeze' => _breeze(time),
      'minecraft:cod' => _tail('tail_fin', time),
      'minecraft:tropical_fish' => _tail('tail', time),
      'minecraft:endermite' => _worm(time, 4, turn: 1.8, move: 0.1),
      'minecraft:silverfish' => _silverfish(time),
      'minecraft:ghast' || 'minecraft:happy_ghast' => _ghast(time),
      'minecraft:parrot' => _parrot(time, sits: mcFlag(settings, 'sitting')),
      'minecraft:phantom' => _phantom(time),
      'minecraft:pufferfish' => _pufferfish(time),
      'minecraft:salmon' => (turns: <String, Vector3>{'body_back': Vector3(0, -1.3 * 0.25 * _degrees * math.sin(1.02 * time), 0)}, moves: const <String, Vector3>{}),
      'minecraft:shulker' => _shulker(time, mcNumber(settings, 'peek', 0, 0, 100) / 100),
      'minecraft:strider' => _strider(time),
      'minecraft:vex' => _vex(time),
      // `WitchModel`: it lifts its nose over what it drinks.
      'minecraft:witch' when holds => const (turns: <String, Vector3>{'nose': Vector3(-51.5662, 0, 0)}, moves: <String, Vector3>{'nose': Vector3(0, 3, -1.5)}),
      'minecraft:wither' => _wither(time),
      _ => _still,
    };

/// How a whole mob moves about its place, or null when it does not
/// (`setupRotations` of its renderer).
Matrix4? mcMobDrift(String type, double time) => switch (type) {
      'minecraft:cod' || 'minecraft:tropical_fish' => Matrix4.rotationY(4.3 * math.sin(0.6 * time)),
      'minecraft:salmon' => Matrix4.rotationY(1.3 * 4.3 * math.sin(1.02 * time)),
      'minecraft:pufferfish' => Matrix4.translation(Vector3(0, (math.cos(time * 0.05) - 1) * 0.08, 0)),
      _ => null,
    };

MobIdle _allay(double time, {required bool holds}) {
  final double flap = math.cos(time * 20 / _degrees) * 27, bob = time * 9 / _degrees;
  final double spread = 25 - (holds ? 0 : math.sin(bob) * 13.5);
  return (
    turns: <String, Vector3>{
      'right_wing': Vector3(25, -45 + flap, 0),
      'left_wing': Vector3(25, 45 - flap, 0),
      'right_arm': Vector3(holds ? -60 : 0, holds ? 16 : 0, spread),
      'left_arm': Vector3(holds ? -60 : 0, holds ? -16 : 0, -spread),
    },
    moves: <String, Vector3>{'root': Vector3(0, (math.cos(bob) - 1) * 0.25, 0)},
  );
}

typedef _Key = (double, Vector3);

/// [keys] at [at] seconds, straight from one to the next.
Vector3 _between(List<_Key> keys, double at) {
  for (int index = 1; index < keys.length; index++) {
    final (double from, Vector3 before) = keys[index - 1];
    final (double to, Vector3 after) = keys[index];
    if (at <= to) return before + (after - before) * ((at - from) / (to - from));
  }
  return keys.last.$2;
}

/// `BatAnimation.BAT_FLYING`. Its heights run up, those of a model down.
const List<_Key> _batHeight = <_Key>[
  (0, Vector3.zero), (0.125, Vector3(0, -2, 0)), (0.25, Vector3(0, -1, 0)), (0.375, Vector3.zero), (0.4583, Vector3(0, 1, 0)), (0.5, Vector3.zero), //
];
const Map<String, List<_Key>> _batTurns = <String, List<_Key>>{
  'head': <_Key>[(0, Vector3.zero), (0.125, Vector3(20, 0, 0)), (0.5, Vector3.zero)],
  'body': <_Key>[(0, Vector3(40, 0, 0)), (0.25, Vector3(52.5, 0, 0)), (0.5, Vector3(40, 0, 0))],
  'feet': <_Key>[(0, Vector3(10, 0, 0)), (0.125, Vector3(-21.25, 0, 0)), (0.25, Vector3(-12.5, 0, 0)), (0.5, Vector3(10, 0, 0))],
  'right_wing': <_Key>[(0, Vector3(0, 85, 0)), (0.125, Vector3(0, -55, 0)), (0.25, Vector3(0, 50, 0)), (0.375, Vector3(0, 70, 0)), (0.5, Vector3(0, 85, 0))],
  'right_wing_tip': <_Key>[(0, Vector3(0, 10.5, 0)), (0.0417, Vector3(0, 65.5, 0)), (0.2083, Vector3(0, -135, 0)), (0.5, Vector3(0, 10.5, 0))],
};

MobIdle _bat(double time) {
  final double at = time / 20 % 0.5;
  final Vector3 height = _between(_batHeight, at);
  final Map<String, Vector3> turns = <String, Vector3>{for (final MapEntry<String, List<_Key>> part in _batTurns.entries) part.key: _between(part.value, at)};
  for (final String wing in const <String>['wing', 'wing_tip']) {
    turns['left_$wing'] = turns['right_$wing']! * -1;
  }
  return (turns: turns, moves: <String, Vector3>{'head': height, 'body': height});
}

/// `BeeModel`: it flies; an angry one does not bob.
MobIdle _bee(double time, {required bool angry}) {
  final double wings = math.cos(time * 120.32113 / _degrees) * 27, bob = math.cos(time * 0.18);
  return (
    turns: <String, Vector3>{
      'right_wing': Vector3(0, 0, wings),
      'left_wing': Vector3(0, 0, -wings),
      'middle_legs': const Vector3(45, 0, 0),
      'bone': Vector3(angry ? 0 : 0.1 * _degrees + bob * 4.5, 0, 0),
      'front_legs': Vector3(angry ? 45 : 22.5 - bob * 18, 0, 0),
      'back_legs': Vector3(angry ? 45 : 45 - bob * 9, 0, 0),
    },
    moves: <String, Vector3>{'bone': Vector3(0, angry ? 0.9 : (1 - bob) * 0.9, 0)},
  );
}

Vector3 _rod(int index, double time) {
  final (double from, double speed, double wide, double high, double wave, double shift) = switch (index ~/ 4) {
    0 => (0, -0.1, 9, -2, 0.25, 2),
    1 => (math.pi / 4, 0.03, 7, 2, 0.25, 2),
    _ => (0.47123894, -0.05, 5, 11, 0.5, 1.5),
  };
  final double angle = from + time * math.pi * speed + (index % 4) * math.pi / 2;
  return Vector3(math.cos(angle) * wide, high + math.cos((index * shift + time) * wave), math.sin(angle) * wide);
}

MobIdle _blaze(double time) => (turns: const <String, Vector3>{}, moves: <String, Vector3>{for (int index = 0; index < 12; index++) 'part$index': _rod(index, time) - _rod(index, 0)});

/// `BreezeAnimation.IDLE`.
const List<_Key> _windTop = <_Key>[
  (0, Vector3(0.5, 0, 0)), (0.25, Vector3(0.5, 0, -0.5)), (0.75, Vector3(-0.5, 0, -0.5)), (1.25, Vector3(-0.5, 0, 0.5)), (1.75, Vector3(0.5, 0, 0.5)), (2, Vector3(0.5, 0, 0)), //
];
const List<_Key> _windMid = <_Key>[
  (0, Vector3(0.5, 0, -0.5)), (0.5, Vector3(-0.5, 0, -0.5)), (1, Vector3(-0.5, 0, 0.5)), (1.5, Vector3(0.5, 0, 0.5)), (2, Vector3(0.5, 0, -0.5)), //
];

MobIdle _breeze(double time) {
  final double at = time / 20 % 2, half = at % 1;
  // The head goes up and down on a Catmull-Rom curve between 0 and 1.
  final double rise = 0.5 * (half + 4 * half * half - 3 * half * half * half), fall = 0.5 * (2 - half - 4 * half * half + 3 * half * half * half);
  return (
    turns: <String, Vector3>{'rods': Vector3(0, at * 540 % 360, 0)},
    moves: <String, Vector3>{
      'wind_top': _between(_windTop, at),
      'wind_mid': _between(_windMid, at),
      'head': Vector3(0, -(at < 1 ? rise : fall), 0),
      'rods': Vector3(0, at < 1 ? at : 2 - at, 0),
    },
  );
}

/// Fish on land beat their tails half as far again.
MobIdle _tail(String name, double time) => (turns: <String, Vector3>{name: Vector3(0, -1.5 * 0.45 * _degrees * math.sin(0.6 * time), 0)}, moves: const <String, Vector3>{});

double _wormTurn(int index, double time, double degrees) => math.cos(time * 0.9 + index * 0.15 * math.pi) * degrees * (1 + (index - 2).abs());

double _wormMove(int index, double time, double share) => math.sin(time * 0.9 + index * 0.15 * math.pi) * math.pi * share * (index - 2).abs();

Vector3 _wormMoved(int index, double time, double share) => Vector3(_wormMove(index, time, share) - _wormMove(index, 0, share), 0, 0);

/// `EndermiteModel` and `SilverfishModel`: a wave that runs through the
/// segments.
MobIdle _worm(double time, int segments, {required double turn, required double move}) => (
      turns: <String, Vector3>{for (int index = 0; index < segments; index++) 'segment$index': Vector3(0, _wormTurn(index, time, turn), 0)},
      moves: <String, Vector3>{for (int index = 0; index < segments; index++) 'segment$index': _wormMoved(index, time, move)},
    );

MobIdle _silverfish(double time) {
  final MobIdle worm = _worm(time, 7, turn: 9, move: 0.2);
  const Map<String, String> follows = <String, String>{'layer0': 'segment2', 'layer1': 'segment4', 'layer2': 'segment1'};
  return (
    turns: <String, Vector3>{...worm.turns, for (final MapEntry<String, String> layer in follows.entries) layer.key: worm.turns[layer.value]!},
    moves: <String, Vector3>{...worm.moves, for (final MapEntry<String, String> layer in follows.entries) layer.key: worm.moves[layer.value]!},
  );
}

MobIdle _ghast(double time) => (
      turns: <String, Vector3>{for (int index = 0; index < 9; index++) 'tentacle$index': Vector3((0.2 * math.sin(time * 0.3 + index) + 0.4) * _degrees, 0, 0)},
      moves: const <String, Vector3>{},
    );

/// `ParrotModel` in its flying pose: what is drawn until it lands.
MobIdle _parrot(double time, {required bool sits}) {
  if (sits) return _still;
  final double flap = math.sin(time * 1.8) + 1;
  final Vector3 bob = Vector3(0, flap * 0.3, 0);
  return (
    turns: <String, Vector3>{
      'left_wing': Vector3(-39.9982, -180, -5.0019 - flap * _degrees),
      'right_wing': Vector3(-39.9982, -180, 5.0019 + flap * _degrees),
      'left_leg': const Vector3(38.2869, 0, 0),
      'right_leg': const Vector3(38.2869, 0, 0),
    },
    moves: <String, Vector3>{for (final String part in const <String>['head', 'body', 'tail', 'left_wing', 'right_wing', 'left_leg', 'right_leg']) part: bob},
  );
}

MobIdle _phantom(double time) {
  final double at = time * 7.448451 / _degrees, wing = math.cos(at) * 16, tail = -(5 + math.cos(at * 2) * 5);
  return (
    turns: <String, Vector3>{
      'left_wing_base': Vector3(0, 0, wing),
      'left_wing_tip': Vector3(0, 0, wing),
      'right_wing_base': Vector3(0, 0, -wing),
      'right_wing_tip': Vector3(0, 0, -wing),
      'tail_base': Vector3(tail, 0, 0),
      'tail_tip': Vector3(tail, 0, 0),
    },
    moves: const <String, Vector3>{},
  );
}

MobIdle _pufferfish(double time) {
  final Vector3 right = Vector3(0, 0, (-0.2 + 0.4 * math.sin(time * 0.2)) * _degrees), left = right * -1;
  return (turns: <String, Vector3>{'right_blue_fin': right, 'left_blue_fin': left, 'right_fin': right, 'left_fin': left}, moves: const <String, Vector3>{});
}

/// `ShulkerModel`: the lid goes up by [peek] and turns.
MobIdle _shulker(double time, double peek) {
  final double open = (0.5 + peek) * math.pi, lift = -1 + math.sin(open);
  final double sway = open > math.pi ? math.sin(time * 0.1) * 0.7 : 0;
  return (
    turns: <String, Vector3>{'lid': Vector3(0, peek > 0.3 ? lift * lift * lift * lift * 22.5 : 0, 0)},
    moves: <String, Vector3>{'lid': Vector3(0, lift * 8 + sway, 0)},
  );
}

/// Bristles of the grown one, which hang to both sides, and of the young one.
MobIdle _strider(double time) {
  final List<double> waves = <double>[0.1 * _degrees * math.sin(time * 0.4), 0.1 * _degrees * math.sin(time * 0.2), -0.05 * _degrees * math.sin(time * 0.4)];
  const List<(String, double)> rows = <(String, double)>[('top', 50), ('middle', 65), ('bottom', 70)];
  return (
    turns: <String, Vector3>{
      for (final (int index, (String row, double hang)) in rows.indexed) ...<String, Vector3>{
        'left_${row}_bristle': Vector3(0, 0, hang + waves[index]),
        'right_${row}_bristle': Vector3(0, 0, -hang + waves[index]),
        'bristle${2 - index}': Vector3(waves[index], 0, 0),
      },
    },
    moves: const <String, Vector3>{},
  );
}

MobIdle _vex(double time) {
  final double arm = 36 + math.cos(time * 5.5 / _degrees) * 0.1 * _degrees, wing = 63 + math.cos(time * 45.836624 / _degrees) * 16.2;
  return (
    turns: <String, Vector3>{
      'right_arm': Vector3(0, 0, arm),
      'left_arm': Vector3(0, 0, -arm),
      'left_wing': Vector3(27, wing, -27),
      'right_wing': Vector3(27, -wing, 27),
    },
    moves: const <String, Vector3>{},
  );
}

MobIdle _wither(double time) {
  double chest(double at) => (0.065 + 0.05 * math.cos(at * 0.1)) * math.pi;
  Vector3 end(double turn) => Vector3(0, math.cos(turn) * 10, math.sin(turn) * 10);
  return (
    turns: <String, Vector3>{
      'ribcage': Vector3(chest(time) * _degrees, 0, 0),
      'tail': Vector3((0.265 + 0.1 * math.cos(time * 0.1)) * 180, 0, 0),
    },
    moves: <String, Vector3>{'tail': end(chest(time)) - end(chest(0))},
  );
}
