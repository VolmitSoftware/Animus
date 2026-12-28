/// Runs the action lists of a chest GUI, a hologram or a menu for the player
/// who tries it, as `GuiActions` does on a server.
library;

import 'dart:math' as math;

import '../../minecraft_ids.dart';
import '../../offline/stage_event.dart';
import '../gui_json.dart';
import '../gui_layout.dart' show guiToggled;
import '../gui_values.dart';
import '../gui_expression.dart' show guiNumber;
import '../window_item.dart';
import 'sample_player.dart';

/// How a player clicks, as `trigger` names it.
enum GuiClick {
  left('left_click'),
  right('right_click'),
  shiftLeft('shift_left_click'),
  shiftRight('shift_right_click');

  const GuiClick(this.word);

  final String word;
  bool get shift => this == shiftLeft || this == shiftRight;

  static GuiClick of({required bool shift, bool right = false}) => right ? (shift ? shiftRight : GuiClick.right) : (shift ? shiftLeft : left);

  /// Whether an action with this `trigger` hears the click.
  bool fits(Object? trigger) => switch (trigger) {
    null || 'any' => true,
    final String only => only == word,
    final List<Object?> several => several.isEmpty || several.contains('any') || several.contains(word),
    _ => true,
  };
}

/// What one document lets its actions do, and what they leave behind.
abstract class ActionHost {
  /// Begins at [tick], and goes on in the [events] and with the [player] of
  /// whoever opened it.
  ActionHost({List<StageEvent>? events, SamplePlayer? player, this._tick = 0}) : events = events ?? <StageEvent>[], player = player ?? SamplePlayer();

  /// What happened, in order. The kinds are those of a behavior's steps, and
  /// `effect`, `money`, `close` and `missing`, which only windows have.
  final List<StageEvent> events;

  final SamplePlayer player;
  final Map<String, String> session = <String, String>{};
  final Map<Object, int> _cooling = <Object, int>{};
  final List<({int at, void Function() work})> _later = <({int at, void Function() work})>[];

  int get tick => _tick;
  int _tick;

  math.Random get random;
  bool get open;

  /// Nothing waits for its tick.
  bool get idle => _later.isEmpty;

  /// Whether [step] has something to do in each tick.
  bool get steps => false;
  void step() {}

  /// The document does `navigate` itself. Answers whether the list goes on.
  bool navigate(String mode, String target);
  void inventory(String id, Map<String, String> args);
  void shop(String id);
  void close();

  /// The player was taken to another place.
  void teleported() {}

  /// The list of actions that `call` names.
  JsonList named(String name);

  void tell(String kind, JsonMap values) => events.add(StageEvent(_tick, '', kind, values));

  /// True when [key] is not cooling down, and starts it.
  bool cooldown(Object key, int ticks) {
    if ((_cooling[key] ?? 0) > _tick) return false;
    _cooling[key] = _tick + ticks;
    return true;
  }

  static const int _mostWaiting = 64;

  void later(int ticks, void Function() work) {
    if (open && _later.length < _mostWaiting) _later.add((at: _tick + math.max(1, ticks), work: work));
  }

  void forgetLater() => _later.clear();

  /// Lets the time pass until [tick]. Answers whether something was done.
  bool passTo(int tick) {
    bool did = false;
    while (_tick < tick) {
      if (_later.isEmpty && !steps) {
        _tick = tick;
        break;
      }
      _tick++;
      final List<({int at, void Function() work})> due = <({int at, void Function() work})>[
        for (final ({int at, void Function() work}) each in _later)
          if (each.at <= _tick) each,
      ];
      _later.removeWhere(due.contains);
      for (final ({int at, void Function() work}) each in due) {
        if (!open) return true;
        each.work();
        did = true;
      }
      if (steps) step();
    }
    return did;
  }
}

/// What a press on [component] runs.
JsonList pressedActions(JsonMap component, GuiValues values) => switch (component['type']) {
  'button' => asList(component['actions']),
  'toggle' => asList(component[guiToggled(component, values) ? 'trueActions' : 'falseActions']),
  _ => const <Object?>[],
};

final class ActionRun {
  ActionRun(this.host);

  static const int mostActions = 1024, mostCalls = 32;

  final ActionHost host;
  int _left = 0;

  /// Runs what [click] sets off in [actions]. True when none of them ended the
  /// list.
  bool click(JsonList actions, GuiClick click, GuiValues Function() values) {
    _left = mostActions;
    return _run(actions, 0, click, values, 0);
  }

  void _afterwards(int ticks, void Function() work) => host.later(ticks, () {
    _left = mostActions;
    work();
  });

  /// False when a stop, a refusal or a wait ended the list.
  bool _run(JsonList actions, int from, GuiClick click, GuiValues Function() values, int depth) {
    for (int at = from; at < actions.length; at++) {
      if (!host.open || --_left < 0) return false;
      final JsonMap action = asMap(actions[at]);
      final bool branches = action['type'] == 'if';
      if (!click.fits(action['trigger'])) continue;
      if (!branches && action['when'] is String && !values().holds(action['when'])) continue;
      final int cools = asInt(action['cooldownTicks']) ?? 0;
      if (cools > 0 && !host.cooldown(action, cools)) continue;
      if (action['type'] == 'delay') {
        _afterwards(asInt(action['ticks']) ?? 1, () => _run(actions, at + 1, click, values, depth));
        return false;
      }
      if (!_do(action, click, values, depth)) return false;
    }
    return true;
  }

  bool _do(JsonMap action, GuiClick click, GuiValues Function() values, int depth) {
    String text(String key, [String otherwise = '']) => values().text(asString(action[key]) ?? otherwise);
    bool list(Object? actions) => _run(asList(actions), 0, click, values, depth);
    int number(String key, int otherwise) => asInt(action[key]) ?? otherwise;
    switch (action['type']) {
      case 'command':
        host.tell('command', <String, Object?>{'as': action['source'] == 'player' ? 'player' : 'console', 'command': text('command')});
      case 'sound':
        host.tell('play-sound', <String, Object?>{
          'atPlayer': true,
          'sound': normalizeMinecraftId(asString(action['sound'])),
          'source': action['source'] ?? 'master',
          'volume': action['volume'] ?? 1,
          'pitch': action['pitch'] ?? 1,
        });
      case 'message':
        host.tell('message', <String, Object?>{'to': 'player', 'text': text('message')});
      case 'broadcast':
        host.tell('message', <String, Object?>{
          'to': switch (action['scope']) {
            'world' => 'world',
            'radius' => 'nearby',
            _ => 'all',
          },
          if (action['scope'] == 'radius') 'radius': action['radius'] ?? 16,
          'permission': ?action['permission'],
          'text': text('message'),
        });
      case 'title':
        host.tell('title', <String, Object?>{
          'title': text('title'),
          if (action['subtitle'] is String) 'subtitle': text('subtitle'),
          'fadeIn': number('fadeInTicks', 10),
          'stay': number('stayTicks', 70),
          'fadeOut': number('fadeOutTicks', 20),
        });
      case 'actionbar':
        host.tell('actionbar', <String, Object?>{'text': text('text')});
      case 'bossbar':
        host.tell('bossbar', <String, Object?>{
          'id': action['id'],
          'remove': false,
          'title': text('title'),
          'progress': (double.tryParse(text('progress', '1').trim()) ?? 1).clamp(0, 1),
          'color': action['color'] ?? 'pink',
          'style': action['style'] ?? 'solid',
          'ticks': number('ticks', 100),
        });
      case 'effect':
        host.tell('effect', <String, Object?>{
          'effect': normalizeMinecraftId(asString(action['effect'])),
          'ticks': number('ticks', 1),
          'amplifier': number('amplifier', 0),
        });
      case 'particle':
        host.tell('spawn-particle', <String, Object?>{
          'atPlayer': action['at'] != 'location',
          'particle': normalizeMinecraftId(asString(action['particle'])),
          'count': number('count', 1),
          'spread': action['offset'] ?? 0,
          'speed': 0,
        });
      case 'teleport':
        host.tell('teleport', <String, Object?>{
          'target': 'player',
          'at': <Object?>[action['x'], action['y'], action['z']],
          'world': action['world'],
          'yaw': action['yaw'],
          'pitch': action['pitch'],
        });
        host.teleported();
      case 'close':
        host.close();
        return false;
      case 'navigate':
        return host.navigate(asString(action['mode']) ?? 'push', text('target').trim());
      case 'inventory':
        host.inventory(text('id').trim(), <String, String>{
          for (final MapEntry<String, Object?> each in asMap(action['args']).entries) each.key: values().text('${each.value}'),
        });
        return false;
      case 'animus:open-shop':
        host.shop(asString(action['shop']) ?? '');
        return false;
      case 'setSession':
        host.session[asString(action['var']) ?? ''] = text('value');
      case 'give':
        return _give(action, values());
      case 'take':
        return _take(action, values());
      case 'economy':
        return _money(action, values());
      case 'stop':
        return false;
      case 'call':
        return depth < mostCalls && _run(host.named(asString(action['action']) ?? ''), 0, click, values, depth + 1);
      case 'if':
        return list(action[values().holds(action['when'] ?? false) ? 'then' : 'else']);
      case 'switch':
        final Object? value = values().value(asString(action['on']) ?? "''");
        final JsonMap cases = asMap(action['cases']);
        return list(cases['${value is double ? jsonNumber(value) : value ?? ''}'] ?? action['default']);
      case 'chance':
        return list(action[host.random.nextDouble() * 100 < (asDouble(action['percent']) ?? 0) ? 'then' : 'else']);
      case 'cooldown':
        return list(action[host.cooldown('key:${action['key']}', number('ticks', 1)) ? 'then' : 'else']);
      case 'parallel':
        for (final Object? branch in asList(action['branches'])) {
          if (!host.open) return false;
          list(branch);
        }
      case 'sequence':
        for (final JsonMap step in asList(action['steps']).map(asMap)) {
          final int at = asInt(step['atTicks']) ?? 0;
          if (at > 0) {
            _afterwards(at, () => _do(step, click, values, depth));
          } else if (!_do(step, click, values, depth)) {
            return false;
          }
        }
      case 'repeat':
        return _repeat(action, 0, click, values, depth);
      default:
        // One the server refuses. The checks of the file say so.
        break;
    }
    return true;
  }

  bool _repeat(JsonMap action, int done, GuiClick click, GuiValues Function() values, int depth) {
    final int times = asInt(action['times']) ?? 1, every = asInt(action['everyTicks']) ?? 0;
    for (int pass = done; pass < times; pass++) {
      if (!host.open || _left <= 0) return false;
      if (action['while'] is String && !values().holds(action['while'])) return true;
      if (every > 0 && pass > done) {
        final int next = pass;
        _afterwards(every, () => _repeat(action, next, click, values, depth));
        return false;
      }
      if (!_run(asList(action['steps']), 0, click, values, depth)) return false;
    }
    return true;
  }

  static int _amount(JsonMap action, WindowItem item, GuiValues values) => switch (action['amount']) {
    final String source => ((guiNumber(values.value(source)) ?? 0).floor()).clamp(0, 2304),
    final num fixed => fixed.floor().clamp(0, 2304),
    _ => item.count,
  };

  bool _give(JsonMap action, GuiValues values) {
    final WindowItem item = WindowItem.of(asMap(action['item']), values);
    final int amount = _amount(action, item, values);
    if (amount <= 0) return false;
    final bool drops = action['dropIfFull'] == true;
    final int before = host.player.room(item);
    if (!drops && before < amount) {
      host.tell('refused', <String, Object?>{'of': 'give', 'item': item.id, 'amount': amount});
      return false;
    }
    final int dropped = host.player.add(item, amount);
    host.tell('give-item', <String, Object?>{'item': item.id, 'amount': amount, if (dropped > 0) 'dropped': dropped, 'name': ?item.name, 'lore': item.lore});
    return true;
  }

  bool _take(JsonMap action, GuiValues values) {
    final JsonMap icon = asMap(action['item']);
    final WindowItem item = WindowItem.of(icon, values);
    final int amount = _amount(action, item, values);
    final bool strict = icon['name'] is String || asList(icon['lore']).isNotEmpty || icon['customModelValue'] != null;
    if (amount <= 0 || !host.player.remove(item, amount, strict: strict)) {
      return _deny('take', action, values, <String, Object?>{'item': item.id, 'amount': amount});
    }
    host.tell('take-item', <String, Object?>{'item': item.id, 'amount': amount});
    return true;
  }

  bool _money(JsonMap action, GuiValues values) {
    final Object? written = action['amount'];
    final double amount = math.max(0, written is num ? written.toDouble() : (written is String ? guiNumber(values.value(written)) ?? 0 : 0));
    final String op = asString(action['op']) ?? 'has';
    if (op != 'deposit' && host.player.money < amount) return _deny('money', action, values, <String, Object?>{'amount': amount});
    if (op == 'withdraw') host.player.money -= amount;
    if (op == 'deposit') host.player.money += amount;
    if (op != 'has' && amount > 0) host.tell('money', <String, Object?>{'op': op, 'amount': amount});
    return true;
  }

  /// The list ends here; the message says why, when there is one.
  bool _deny(String of, JsonMap action, GuiValues values, JsonMap about) {
    host.tell('refused', <String, Object?>{'of': of, ...about});
    if (action['denyMessage'] case final String message) host.tell('message', <String, Object?>{'to': 'player', 'text': values.text(message)});
    return false;
  }
}

/// The items that the actions of a document take, so that whoever tries it
/// carries some.
List<WindowItem> takenItems(Object? json, GuiValues values) {
  final List<WindowItem> found = <WindowItem>[];
  void look(Object? value) {
    if (value is List<Object?>) value.forEach(look);
    if (value is! JsonMap) return;
    if (value['type'] == 'take') {
      final WindowItem item = WindowItem.of(asMap(value['item']), values);
      if (!found.any((WindowItem other) => SamplePlayer.alike(other, item))) found.add(item);
    }
    value.values.forEach(look);
  }

  look(json);
  return <WindowItem>[for (final WindowItem item in found.take(18)) item.times(math.max(item.count * 4, stackOf(item.id)))];
}
