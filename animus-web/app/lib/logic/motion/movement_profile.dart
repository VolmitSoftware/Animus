enum PathMode { walk, swim, fly }

const Set<String> _flyers = <String>{
  'minecraft:ender_dragon', 'minecraft:phantom', 'minecraft:bat', 'minecraft:parrot', 'minecraft:bee', 'minecraft:allay', 'minecraft:vex', //
  'minecraft:ghast', 'minecraft:happy_ghast', 'minecraft:blaze', 'minecraft:wither',
};
const Set<String> _divers = <String>{
  'minecraft:dolphin', 'minecraft:cod', 'minecraft:salmon', 'minecraft:tropical_fish', 'minecraft:pufferfish', 'minecraft:squid', //
  'minecraft:glow_squid', 'minecraft:guardian', 'minecraft:elder_guardian', 'minecraft:tadpole',
};

/// What one body can do on its way, as `MovementProfile` and `BodyMobility`
/// on the server hold it.
final class MovementProfile {
  const MovementProfile({
    required this.modes,
    required this.width,
    required this.height,
    required this.stepHeight,
    this.jumpHeight = 1.25,
    this.maximumFall = 3,
    this.diagonals = true,
    this.climbs = false,
    this.opensDoors = false,
  });

  /// A body of [type] steered by a player.
  factory MovementProfile.ofBody(String type, double width, double height) => MovementProfile._of(type, width, height, switch (type) {
    _ when _flyers.contains(type) => const <PathMode>{PathMode.fly},
    _ when _divers.contains(type) => const <PathMode>{PathMode.swim},
    _ when bodySinks(type) => const <PathMode>{PathMode.walk},
    _ => const <PathMode>{PathMode.walk, PathMode.swim},
  });

  /// A body of [type] on a route of [mode].
  factory MovementProfile.onRoute(String type, double width, double height, PathMode mode) => MovementProfile._of(type, width, height, switch (mode) {
    PathMode.swim when !_divers.contains(type) => const <PathMode>{PathMode.walk, PathMode.swim},
    _ => <PathMode>{mode},
  });

  MovementProfile._of(String type, double width, double height, Set<PathMode> modes)
    : this(modes: modes, width: width, height: height, stepHeight: width > 1 ? 1 : 0.6, climbs: !bodySinks(type) && modes.contains(PathMode.walk));

  final Set<PathMode> modes;
  final double width, height;

  /// Climbed without a jump, and with one.
  final double stepHeight, jumpHeight;
  final int maximumFall;
  final bool diagonals, climbs, opensDoors;

  bool get walks => modes.contains(PathMode.walk);
  bool get swims => modes.contains(PathMode.swim);
  bool get flies => modes.contains(PathMode.fly);

  MovementProfile copyWith({Set<PathMode>? modes, double? height, double? stepHeight, double? jumpHeight, int? maximumFall, bool? climbs, bool? opensDoors}) =>
      MovementProfile(
        modes: modes ?? this.modes,
        width: width,
        height: height ?? this.height,
        stepHeight: stepHeight ?? this.stepHeight,
        jumpHeight: jumpHeight ?? this.jumpHeight,
        maximumFall: maximumFall ?? this.maximumFall,
        diagonals: diagonals,
        climbs: climbs ?? this.climbs,
        opensDoors: opensDoors ?? this.opensDoors,
      );
}

/// Whether a body of [type] sinks in water.
bool bodySinks(String type) => type == 'minecraft:armor_stand';

/// Whether a body of [type] falls when nothing holds it.
bool bodyFalls(String type) => !_flyers.contains(type) && !_divers.contains(type);
