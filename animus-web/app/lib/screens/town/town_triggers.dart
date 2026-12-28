/// What starts the behaviors of the town, and when the server lets them, as
/// `TriggerDispatcher`.
library;

import '../../logic/gui/gui_json.dart';

/// `[behaviors.triggers]` as the server has it by default: the ticks between
/// two runs of a trigger, how many run and wait at once, and how long.
const int triggerCooldownTicks = 20, triggersPerNpc = 2, runsPerTrigger = 1, waitsPerNpc = 4, waitsPerTrigger = 2, triggerWaitTicks = 100;

/// Whether [text] fits [pattern], in which `*` stands for anything.
bool townMatches(String pattern, String text) =>
    RegExp('^${pattern.split('*').map(RegExp.escape).join('.*')}\$', caseSensitive: false, dotAll: true).hasMatch(text);

/// As [townMatches] for one of several patterns with commas between them. One
/// without a namespace fits every namespace.
bool townKeyMatches(String patterns, String text) => patterns
    .split(',')
    .any((String each) => townMatches(each, text) || !each.contains(':') && text.contains(':') && townMatches(each, text.substring(text.indexOf(':') + 1)));

/// A trigger of a behavior on one NPC, and what it did last.
final class TownTrigger {
  TownTrigger._(this.npc, this.behaviorId, this.behavior, this.json, this._due);

  final String npc, behaviorId;
  final JsonMap behavior, json;

  String get id => '${json['id']}';
  String get event => '${json['event']}';
  String get key => '$behaviorId#$id';

  int? _admitted, _player;
  final Map<String, int> _entities = <String, int>{};
  int _runs = 0, _waits = 0, _busy = 0;

  /// When a timer comes round next.
  int? _due;
}

/// Starts [trigger]; false when that does not work.
typedef TriggerStart = bool Function(TownTrigger trigger, {required JsonMap context, String? player});

final class _Waiting {
  const _Waiting(this.trigger, this.player, this.context, this.since);

  final TownTrigger trigger;
  final String? player;
  final JsonMap context;
  final int since;
}

final class TownTriggers {
  TownTriggers(this._start);

  final TriggerStart _start;
  final Map<String, List<TownTrigger>> _bound = <String, List<TownTrigger>>{};
  final List<_Waiting> _waiting = <_Waiting>[];

  /// The triggers of [behaviors], by their ids, on [npc] from [tick] on.
  void bind(String npc, Map<String, JsonMap> behaviors, {required int tick}) {
    unbind(npc);
    _bound[npc] = <TownTrigger>[
      for (final MapEntry<String, JsonMap>(key: String id, value: JsonMap behavior) in behaviors.entries)
        for (final JsonMap each in asList(behavior['triggers']).map(asMap))
          TownTrigger._(
            npc,
            id,
            behavior,
            each,
            each['event'] == 'timer' && asInt(each['intervalTicks']) != null ? tick + asInt(each['intervalTicks'])! : null,
          ),
    ];
  }

  void unbind(String npc) {
    _bound.remove(npc);
    _waiting.removeWhere((_Waiting each) => each.trigger.npc == npc);
  }

  Iterable<TownTrigger> of(String npc, [String? event]) => <TownTrigger>[
    for (final TownTrigger each in _bound[npc] ?? const <TownTrigger>[])
      if (event == null || each.event == event) each,
  ];

  /// Something that [trigger] listens to has happened. [entity] is who it was,
  /// for one that has a cooldown of its own.
  void fire(TownTrigger trigger, {required int tick, String? player, String? entity, JsonMap context = const <String, Object?>{}}) {
    final JsonMap json = trigger.json;
    final int? own = asInt(json['cooldownTicks']), each = asInt(json['playerCooldownTicks']);
    final bool clicked = trigger.event == 'interaction' && player != null, near = trigger.event == 'proximity' && each != null;
    bool cools(int? last, int ticks) => last != null && tick - last < ticks;
    if (cools(trigger._admitted, own ?? (clicked || near || entity != null || trigger.event == 'timer' ? 0 : triggerCooldownTicks))) return;
    final int spare = own == null ? triggerCooldownTicks : 0;
    if (entity != null && cools(trigger._entities[entity], asInt(json['entityCooldownTicks']) ?? spare)) return;
    if ((clicked || near) && cools(trigger._player, each ?? spare)) return;
    if (clicked && json['queue'] != true && trigger._busy > 0) return;
    if (trigger._waits >= waitsPerTrigger || _waiting.where((_Waiting each) => each.trigger.npc == trigger.npc).length >= waitsPerNpc) return;
    _waiting.add(_Waiting(trigger, player, context, tick));
    trigger
      .._waits += 1
      .._admitted = tick;
    if (clicked) trigger._busy++;
    if (clicked || near) trigger._player = tick;
    if (entity != null) trigger._entities[entity] = tick;
  }

  /// Timers that are due fire, and what waits starts as soon as it may.
  void pump(int tick) {
    for (final List<TownTrigger> bound in _bound.values) {
      for (final TownTrigger each in bound) {
        if (each._due case final int due when due <= tick) {
          each._due = tick + asInt(each.json['intervalTicks'])!;
          fire(each, tick: tick);
        }
      }
    }
    for (final _Waiting each in _waiting.toList()) {
      final TownTrigger trigger = each.trigger;
      final bool late = tick - each.since > triggerWaitTicks;
      final int runs = _bound[trigger.npc]!.fold(0, (int all, TownTrigger other) => all + other._runs);
      if (!late && (runs >= triggersPerNpc || trigger._runs >= runsPerTrigger)) continue;
      _waiting.remove(each);
      trigger._waits--;
      if (!late && _start(trigger, context: each.context, player: each.player)) {
        trigger._runs++;
      } else if (trigger.event == 'interaction' && each.player != null) {
        trigger._busy--;
      }
    }
  }

  /// The run that [trigger] started has ended.
  void ended(TownTrigger trigger) {
    trigger._runs--;
    if (trigger.event == 'interaction' && trigger._busy > 0) trigger._busy--;
  }
}
