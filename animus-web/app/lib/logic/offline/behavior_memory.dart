/// What behaviors keep beyond one run: scoped variables, flags and quest
/// stages, each under the key the plugin files them by.
library;

/// Whose behavior keeps a value: the NPC it runs on and the player it runs
/// for, if any.
typedef BehaviorSubject = ({String npc, String? player});

final class BehaviorMemory {
  BehaviorMemory({this.now = 0});

  /// Epoch milliseconds that expiries are compared with.
  double now;
  final Map<String, Object?> values = <String, Object?>{};
  final Map<String, double> expiries = <String, double>{};

  /// The part of a behavior id that shares flags and quests.
  static String pack(String behavior) => behavior.contains(':') ? behavior.substring(0, behavior.indexOf(':')) : behavior;
  static String flags(String behavior) => 'animus:flags/${pack(behavior)}';
  static String quests(String behavior) => 'animus:quests/${pack(behavior)}';

  static bool needsPlayer(String scope) => scope == 'player' || scope == 'relationship';

  /// The key of [name] with [scope] (`npc`, `player`, `relationship` or
  /// `global`) for [subject]. [owner] is a behavior id, [flags] or [quests].
  static String key(String owner, String scope, String name, BehaviorSubject subject) {
    final String npc = 'npc:${subject.npc}', player = 'player:${subject.player ?? ''}';
    return '$owner/${switch (scope) {
      'global' => 'global',
      'npc' => npc,
      'relationship' => '$npc+$player',
      _ => player,
    }}/$name';
  }

  /// The value under [key]; null when it was never written or has expired.
  Object? read(String key) {
    final double? expires = expiries[key];
    return expires != null && expires <= now ? null : values[key];
  }

  /// When the value under [key] expires; null when it does not or is gone.
  double? expiry(String key) => read(key) == null ? null : expiries[key];

  /// Without [expires] an earlier expiry goes.
  void write(String key, Object? value, {double? expires}) {
    values[key] = value;
    if (expires == null) {
      expiries.remove(key);
    } else {
      expiries[key] = expires;
    }
  }

  void clear(String key) {
    values.remove(key);
    expiries.remove(key);
  }

  /// `<uuid>/<name>` to the value of every flag of [behavior]'s pack that a
  /// player (`player`) or an NPC (`npc`) has.
  Map<String, Object?> flagsOf(String kind, String behavior) => <String, Object?>{
    for (final MapEntry<String, String> found in _owned(kind, behavior)) found.key: values[found.value],
  };

  /// `<scope>/<name>` to when a flag that [subject] sees expires.
  Map<String, double> flagExpiries(String behavior, BehaviorSubject subject) => <String, double>{
    for (final String scope in const <String>['npc', 'player', 'relationship', 'global'])
      if (!needsPlayer(scope) || subject.player != null)
        for (final String key in expiries.keys)
          if (key.startsWith(BehaviorMemory.key(flags(behavior), scope, '', subject)) && read(key) != null)
            '$scope/${key.substring(key.lastIndexOf('/') + 1)}': expiries[key]!,
  };

  Map<String, double> playerExpiries(String behavior) => <String, double>{
    for (final MapEntry<String, String> found in _owned('player', behavior))
      if (expiries[found.value] case final double at) found.key: at,
  };

  Iterable<MapEntry<String, String>> _owned(String kind, String behavior) sync* {
    final String start = '${flags(behavior)}/$kind:';
    for (final String key in values.keys) {
      if (key.startsWith(start) && !key.contains('+player:') && read(key) != null) yield MapEntry<String, String>(key.substring(start.length), key);
    }
  }
}
