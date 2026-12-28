/// One thing a behavior step does to what players see.
library;

import '../gui/gui_json.dart';

final class StageEvent {
  const StageEvent(this.tick, this.npc, this.kind, this.values);

  final int tick;

  /// The NPC it happens to, by UUID; '' in a server behavior.
  final String npc;

  /// The step's capability without `animus:`, such as `say` or `play-sound`.
  final String kind;

  /// The step's arguments as the server uses them: defaults filled in, ids
  /// with their namespace, `location` read into `at`, `[x, y, z]`. `player`
  /// is who sees or gets it; without one a `radius` says how near.
  ///
  /// `say` has `bubbleTicks` and `chat`, `look` has `at` or `player`,
  /// `play-sound` and `spawn-particle` have `atPlayer` when they happen at a
  /// player instead of the NPC, `sidebar` has the whole sidebar as it stands
  /// afterwards or neither `title` nor `lines`, and `navigate` and
  /// `play-recording` have `wait`.
  final JsonMap values;

  @override
  String toString() => '$tick $kind $values';
}
