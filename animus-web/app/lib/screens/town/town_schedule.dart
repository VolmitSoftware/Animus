/// Where an NPC spends its day in the town, as `ScheduleService` leads it.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/movement.dart' show MovementSettings;
import '../../logic/motion/place.dart';
import '../../logic/motion/schedule_plan.dart';
import '../../logic/npc/schedule_model.dart' show scheduleModule;

/// What a schedule can do with a body.
abstract interface class ScheduledBody {
  /// Sends it to [goal]. [then] hears at which tick it got there, or null when
  /// something else led it away.
  void walk(Place goal, double speed, void Function(int? tick) then);
  void look(Place at);

  /// Its file as it is now, and with something else in it.
  JsonMap get file;
  set file(JsonMap next);
  void command(String command);
}

enum _Phase { idle, travels, stays, wanders, waits }

final class TownSchedule {
  TownSchedule._(this._locations, this._speed, this._own, this._body, this._random);

  /// Null for an NPC without places to go to.
  static TownSchedule? of(JsonMap npc, ScheduledBody body, math.Random random) {
    final JsonMap module = asMap(asMap(npc['modules'])[scheduleModule]);
    final List<JsonMap> locations = asList(module['locations']).map(asMap).toList();
    if (module['enabled'] == false || locations.isEmpty) return null;
    return TownSchedule._(locations, asDouble(module['speed']) ?? MovementSettings.of(npc).speed ?? scheduleSpeed, npc['pose'], body, random);
  }

  final List<JsonMap> _locations;
  final double _speed;

  /// The pose of its own file.
  final Object? _own;
  final ScheduledBody _body;
  final math.Random _random;

  _Phase _phase = _Phase.idle;
  int _at = -1, _slot = -1;
  bool _posed = false;

  /// When it may leave, wander on and try again.
  int? _leaves, _wanders;
  int _retries = 0;

  /// Whether the weather makes a difference.
  bool get minds => _locations.any((JsonMap each) => each['weather'] == 'clear' || each['weather'] == 'storm');

  /// Looks at the clock: [time] of the day, at [tick].
  void step(int tick, {required int time, required bool storm}) {
    if (tick % scheduleStepTicks != 0) return;
    final int? slot = scheduleSlot(_locations, time, storm: storm);
    if (slot == null) return;
    final List<int> open = scheduleCandidates(_locations, slot, storm: storm);
    final bool restless = _phase == _Phase.stays && open.length > 1 && _leaves != null && tick >= _leaves!;
    if (slot != _slot || !open.contains(_at) || restless || _phase == _Phase.idle) {
      final int next = schedulePick(_locations, open, _random);
      _slot = slot;
      if (next != _at || _phase == _Phase.idle) return _depart(next, tick);
      _leaves = _stay(_locations[next], tick);
    }
    if (_phase == _Phase.waits && tick >= _retries) return _depart(_at, tick);
    if (_phase == _Phase.stays) _wander(tick);
  }

  int? _stay(JsonMap location, int tick) => location['staySeconds'] == null ? null : tick + scheduleWait(location['staySeconds'], _random);
  int? _next(JsonMap location, int tick) => location['wander'] is JsonMap ? tick + scheduleWait(asMap(location['wander'])['waitSeconds'], _random) : null;

  /// It stands up in its own pose before it goes.
  void _stand() {
    if (!_posed) return;
    _posed = false;
    _put('pose', _own);
  }

  void _put(String key, Object? value) => _body.file = <String, Object?>{..._body.file, key: value};

  void _depart(int index, int tick) {
    final JsonMap location = _locations[index];
    _at = index;
    _stand();
    if (location['skinOnDeparture'] == true && location['skin'] is String) _put('skin', location['skin']);
    _phase = _Phase.travels;
    _body.walk(scheduleGoal(location), _speed, (int? arrived) {
      if (arrived != null) return _arrive(location, arrived);
      _phase = _Phase.waits;
      _retries = tick + scheduleRetrySeconds * 20;
    });
  }

  void _arrive(JsonMap location, int tick) {
    if (asDouble(location['yaw']) case final double yaw) {
      _body.look(facingPlace(scheduleGoal(location) + const Place(0, scheduleEyes, 0), yaw, asDouble(location['pitch']) ?? 0));
    }
    final JsonMap worn = asMap(location['equipment']);
    if (location['clearEquipment'] == true || worn.isNotEmpty) {
      _put('equipment', <String, Object?>{if (location['clearEquipment'] != true) ...asMap(_body.file['equipment']), ...worn});
    }
    if (location['skinOnDeparture'] != true && location['skin'] is String) _put('skin', location['skin']);
    if (location['pose'] case final String pose) {
      _put('pose', pose);
      _posed = pose != _own;
    }
    jsonStrings(location['commands']).forEach(_body.command);
    _phase = _Phase.stays;
    _leaves = _stay(location, tick);
    _wanders = _next(location, tick);
  }

  void _wander(int tick) {
    if (_wanders == null || tick < _wanders!) return;
    final JsonMap location = _locations[_at];
    _stand();
    _phase = _Phase.wanders;
    _body.walk(scheduleWander(location, _random), _speed, (int? arrived) {
      _phase = _Phase.stays;
      _wanders = _next(location, arrived ?? tick);
    });
  }
}
