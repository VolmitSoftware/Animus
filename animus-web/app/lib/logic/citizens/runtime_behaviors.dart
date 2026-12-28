/// Port of core's `CitizensBehaviors`: waypoints become an `animus:navigation` route, look-close becomes
/// `animus:look-close`, and text and commands become generated behaviors under `behaviors/citizens/`.
library;

import 'dart:math' as math;

import '../words.dart';
import 'behavior_nodes.dart';
import 'destinations.dart' show destinationsProvider;
import 'citizens_command_lines.dart';
import 'citizens_stacks.dart';
import 'field_notes.dart';
import 'java_json.dart';
import 'java_lang.dart';
import 'presentation.dart' show roundThousandth;

part 'runtime_looks.dart';
part 'runtime_commands.dart';

const double citizensWalkSpeed = 4.3;
const int _legHorizontal = 32;
const int _legVertical = 8;
const int _maxPoints = 256;
const int _maxCentres = 64;
const int _maxGuides = 1024;
const int _maxWait = 12000;
const int _maxCooldown = 72000;
const int _maxChoices = 125;
const int _maxText = 1024;
const int _maxProximity = 32;
const int _maxLookRange = 64;
const String _namespace = 'citizens';
const double _defaultLinkDistance = 75;
const int _defaultWanderWait = 60;

/// Lookclose booleans Citizens writes only when they differ from the server default, with Citizens' own defaults.
const Map<String, bool> lookDefaults = <String, bool>{'enabled': false, 'realisticlooking': false, 'disablewhilenavigating': true};

/// Citizens' rotation defaults: 40 degrees of yaw and 10 of pitch a tick.
const double _rotationYaw = 40;
const double _rotationPitch = 10;

/// `BigDecimal.valueOf(value).setScale(3, HALF_UP).doubleValue()`.

/// Citizens' default random look delay in ticks.
const int _defaultRandomLookDelay = 60;

/// `CitizensBehaviors.speed`: blocks per second for a Citizens speed modifier, within Animus' 1..5.
double citizensSpeed(double factor) {
  final double speed = javaRound(citizensWalkSpeed * factor * 100).toDouble() / 100.0;
  final double capped = speed < 5.0 ? speed : 5.0;
  return capped > 1.0 ? capped : 1.0;
}

class BehaviorDocument {
  const BehaviorDocument(this.path, this.content);

  final String path;
  final String content;
}

class RuntimeResult {
  const RuntimeResult(this.navigation, this.lookClose, this.behaviors, this.documents, this.warnings, this.converted, this.notes, this.points, this.guides);

  final JObject? navigation;
  final JObject? lookClose;
  final List<String> behaviors;
  final List<BehaviorDocument> documents;
  final List<String> warnings;
  final Set<String> converted;
  final Map<String, FieldNote> notes;
  final int points;
  final int guides;
}

/// `CitizensBehaviors.defaults`: the value an unset lookclose boolean had on the server that wrote the save.
JObject citizensDefaults(JObject npcs) {
  final Map<String, Set<bool>> written = <String, Set<bool>>{for (final String field in lookDefaults.keys) field: <bool>{}};
  for (final MapEntry<String, JElement> npc in npcs.entries) {
    final JObject? record = objectOf(npc.value);
    final JObject? traits = record == null ? null : objectOf(record.get('traits'));
    final JObject? look = traits == null ? null : objectOf(traits.get('lookclose'));
    if (look == null) continue;
    for (final String field in lookDefaults.keys) {
      final JElement? value = look.get(field);
      if (value is JBool) written[field]!.add(value.value);
    }
  }
  final JObject values = JObject();
  final JArray inferred = JArray();
  for (final MapEntry<String, bool> field in lookDefaults.entries) {
    final Set<bool> seen = written[field.key]!;
    if (seen.length == 1) {
      values.addBool(field.key, !seen.first);
      inferred.addString(field.key);
    } else {
      values.addBool(field.key, field.value);
    }
  }
  return JObject()
    ..add('lookclose', values)
    ..add('inferred', inferred);
}

/// `CitizensBehaviors.map`.
RuntimeResult mapRuntime(String key, String name, String world, JObject traits, JObject record, JObject defaults) {
  final _Runtime mapping = _Runtime(key, name, world, traits, record, defaults);
  final JObject? navigation = mapping.navigation();
  final JObject? look = mapping.lookClose();
  mapping.text();
  mapping.commands();
  final List<String> sorted = List<String>.of(mapping.warnings)..sort();
  return RuntimeResult(navigation, look, mapping.behaviors, mapping.documents, sorted, mapping.converted, Map<String, FieldNote>.of(mapping.notes), mapping.points,
      mapping.guides);
}

class _Command {
  const _Command(this.id, this.hand, this.node);

  final int id;
  final String hand;
  final JObject node;
}

/// One cost: checked part by part so the player hears which part is missing, then taken at once.
class _Charge {
  _Charge(this.runtime, this.arguments);

  final _Runtime runtime;
  final JObject arguments;

  JObject take() => actionNode('animus:charge', arguments.deepCopy());

  JObject afford(JObject then) {
    JObject node = then;
    final JElement? items = arguments.get('items');
    if (items is JArray) {
      for (int index = items.length - 1; index >= 0; index--) {
        final JObject item = items[index] as JObject;
        final JObject part = JObject()..add('items', JArray(<JElement>[item.deepCopy()]));
        final String id = (item.get('item')! as JObject).get('id')!.asPrimitive.asString;
        node = _otherwise(_condition('animus:can-afford', part, node), runtime._message('MISSING_ITEM', _readable(id), item.get('amount')!.asPrimitive.asString));
      }
    }
    if (arguments.has('levels')) {
      node = _otherwise(_condition('animus:can-afford', _only('levels'), node), runtime._message('MISSING_EXPERIENCE', arguments.get('levels')!.asPrimitive.asString, ''));
    }
    if (arguments.has('money')) {
      node = _otherwise(_condition('animus:can-afford', _only('money'), node), runtime._message('MISSING_MONEY', plainNumber(arguments.get('money')!), ''));
    }
    return node;
  }

  JObject gate(JObject body) => afford(_sequence(<JObject>[take(), body]));

  JObject _only(String field) => JObject()..add(field, arguments.get(field)!.deepCopy());
}

const String _commandBase = '/traits/commandtrait';
const int _maxExpiry = 31536000;
/// At most this many temporary permissions, for at most this many ticks, as `animus:command` lends them.
const int _maxLent = 16;
const int _maxLentTicks = 72000;
/// `TriggerCompiler.PERMISSION`.
final RegExp _permissionNode = RegExp(r'^[A-Za-z0-9_-]+(\.[A-Za-z0-9_*-]+)*$');
final RegExp _placeholderApi = RegExp(r'%[^%\s]+%');
const String _filled =
    'PlaceholderAPI placeholders are filled for the clicking player; a value with characters other than letters, digits and _ . : + - stops the command unless the behavior is on rawTextBehaviors';
/// Citizens' default error messages, by its error name.
const Map<String, String> _commandMessages = <String, String>{
  'NO_PERMISSION': "You don't have permission to do that.",
  'ON_COOLDOWN': 'Please wait before using this again.',
  'ON_GLOBAL_COOLDOWN': 'Please wait before using this again.',
  'MAXIMUM_TIMES_USED': 'You have reached the maximum number of uses ({0}).',
  'GLOBAL_MAXIMUM_TIMES_USED': 'You have reached the maximum number of uses ({0}).',
  'MISSING_MONEY': r'You need at least ${0}.',
  'MISSING_EXPERIENCE': 'You need at least {0} experience.',
  'MISSING_ITEM': 'Missing {1} {0}',
};

String _readable(String id) {
  final String path = id.substring(id.indexOf(':') + 1).replaceAll('_', ' ');
  return path.isEmpty ? id : capital(path);
}

JObject _plain(String text) => actionNode('animus:message', _arguments('text', text.length > _maxText ? text.substring(0, _maxText) : text));

JObject _otherwise(JObject condition, JObject? otherwise) {
  if (otherwise != null) condition.add('else', otherwise);
  return condition;
}

/// `node` only when the behavior may run commands, checked before it takes anything for one.
JObject _allowed(JObject node) => _condition('animus:commands-allowed', JObject(), node);

/// Whether `node` or a step inside it runs `animus:command`.
bool _runsCommand(JElement? node) => _runs(node, const <String>{'animus:command'});

/// Capabilities that run only for behaviors on the command allow-list.
const Set<String> _privileged = <String>{'animus:command', 'mythic:cast-skill'};

/// Whether `node` or a step inside it uses one of [capabilities].
bool _runs(JElement? node, Set<String> capabilities) {
  if (node is JArray) {
    for (final JElement step in node.elements) {
      if (_runs(step, capabilities)) return true;
    }
    return false;
  }
  if (node is! JObject) return false;
  final JElement? capability = node.get('capability');
  if (capability is JPrimitive && capabilities.contains(capability.asString)) return true;
  for (final String field in const <String>['steps', 'then', 'else']) {
    if (_runs(node.get(field), capabilities)) return true;
  }
  return false;
}

JObject _check(String capability, JObject arguments) => JObject()
  ..addString('type', 'condition')
  ..addString('capability', capability)
  ..add('arguments', arguments);

JObject _stage(String name, String scope, int atLeast) => _check('animus:quest-state', _quest(name, scope)..addInt('atLeast', atLeast));

JObject _setFlag(String name, String scope, int seconds) {
  final JObject arguments = _quest(name, scope);
  if (seconds > 0) arguments.addInt('expireSeconds', seconds < 1 ? 1 : seconds);
  return actionNode('animus:set-flag', arguments);
}

bool _sameNodes(List<JObject> a, List<JObject> b) {
  if (a.length != b.length) return false;
  for (int index = 0; index < a.length; index++) {
    if (writeJson(a[index]) != writeJson(b[index])) return false;
  }
  return true;
}

/// What [citizensBehaviorSlug] removes from a name: `&#rrggbb`, a legacy `&` or `§` code, and tags.
final RegExp _hexColour = RegExp(r'&#[0-9a-fA-F]{6}');
final RegExp _colourCode = RegExp('[&§][0-9a-fA-Fk-oK-OrRxX]');
final RegExp _tag = RegExp(r'<[^>]*>');
const int _maxSlug = 40;

/// `CitizensBehaviors.behaviorPath`: the path of the generated behavior `<kind>-<id>/<name>-<what>`, whose last segment
/// the editor shows in words. A name with nothing left to keep leaves `<kind>-<id>/<what>`.
String citizensBehaviorPath(String kind, String key, String name, String what) {
  final String slug = citizensBehaviorSlug(name);
  return '$kind-$key/${slug.isEmpty ? what : '$slug-$what'}';
}

/// `CitizensBehaviors.slug`: an NPC name without colour codes and tags, ASCII lowercase, every run of other characters
/// one dash, at most 40 characters.
String citizensBehaviorSlug(String name) {
  final String plain = name.replaceAll(_hexColour, '').replaceAll(_colourCode, '').replaceAll(_tag, '');
  final String lower = String.fromCharCodes(plain.codeUnits.map((int unit) => unit >= 0x41 && unit <= 0x5A ? unit + 0x20 : unit));
  final String slug = lower.replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.length > _maxSlug ? slug.substring(0, _maxSlug).replaceAll(RegExp(r'-+$'), '') : slug;
}

class _Runtime {
  _Runtime(this.key, this.name, this.world, this.traits, this.record, this.defaults);

  final String key;
  final String name;
  final String world;
  final JObject traits;
  final JObject record;
  final JObject defaults;
  final List<String> warnings = <String>[];
  final Set<String> converted = <String>{};
  final Map<String, FieldNote> notes = <String, FieldNote>{};
  final List<String> behaviors = <String>[];
  final List<BehaviorDocument> documents = <BehaviorDocument>[];
  int points = 0;
  int guides = 0;
  /// What each converted route point runs on arrival, by its index: chat and command waypoint triggers.
  final Map<int, JObject> arrivals = <int, JObject>{};
  bool waypointCommands = false;

  bool _hide = false;
  final Map<String, String> _custom = <String, String>{};
  /// The trait's temporary permissions, lent to each command the clicking player runs.
  List<String> _lent = const <String>[];
  int _lentTicks = 0;
  bool _lentUsed = false;

  JObject? navigation() {
    final JObject? waypoints = objectOf(traits.get('waypoints'));
    if (waypoints == null) return null;
    const String base = '/traits/waypoints';
    final String provider = _string(waypoints.get('provider'), 'linear');
    if (waypoints.has('provider')) converted.add('$base/provider');
    final JObject data = objectOf(waypoints.get(provider)) ?? JObject();
    final String at = '$base/${pointerKey(provider)}';
    for (final String other in waypoints.keys) {
      if (other != 'provider' && other != provider) {
        notes['$base/${pointerKey(other)}'] = FieldNote(unsupportedPreserved, 'settings of the $other waypoint provider, which this NPC does not use');
      }
    }
    if (data.isEmpty) converted.add(at);
    final String order;
    final JArray route = JArray();
    final JArray helpers = JArray();
    int dropped = 0;
    final List<String> unsupported = <String>[];
    JObject? wander;
    int waitTicks = 0;
    double? link;
    switch (provider) {
      case 'linear':
        order = _bool(data.get('cycle'), false) ? 'pingpong' : 'sequence';
        if (data.has('cycle')) converted.add('$at/cycle');
        if (!_bool(data.get('pathfind'), true)) warnings.add('$at/pathfind: straight-line movement is not supported; the NPC plans paths');
        dropped += _points(data.get('points'), '$at/points', _maxPoints, route, true, true, unsupported);
      case 'guided':
        order = 'random';
        final String destinations = data.has('availablewaypoints') ? 'availablewaypoints' : 'destinations';
        final String helper = data.has('helperwaypoints') ? 'helperwaypoints' : 'guides';
        dropped += _points(data.get(destinations), '$at/$destinations', _maxPoints, route, true, true, unsupported);
        dropped += _points(data.get(helper), '$at/$helper', _maxGuides, helpers, true, false, unsupported);
        final JElement? distance = data.get('distance');
        final JObject? navigator = objectOf(record.get('navigator'));
        final JElement? range = navigator?.get('pathfindingrange');
        double value;
        if (isPositiveNumber(distance)) {
          value = distance!.asPrimitive.asDouble;
          converted.add('$at/distance');
        } else if (isPositiveNumber(range)) {
          value = range!.asPrimitive.asDouble;
          converted.add('/navigator/pathfindingrange');
        } else {
          value = _defaultLinkDistance;
        }
        if (value > 256) {
          warnings.add('$at/distance: guide links longer than 256 blocks became 256');
          value = 256.0;
        }
        if (value < 1) value = 1.0;
        link = value;
      case 'wander':
        order = 'wander';
        dropped += _points(data.get('regionCentres'), '$at/regionCentres', _maxCentres, route, false, false, unsupported);
        final JElement? xrange = data.get('xrange');
        final JElement? yrange = data.get('yrange');
        final JElement? delay = data.get('delay');
        final int radius = isFiniteNumber(xrange) ? _clamp(javaRound(xrange!.asPrimitive.asDouble), 1, _legHorizontal) : 25;
        final int height = isFiniteNumber(yrange) ? _clamp(javaRound(yrange!.asPrimitive.asDouble), 0, _legVertical) : 3;
        if (isFiniteNumber(xrange)) {
          converted.add('$at/xrange');
          if (xrange!.asPrimitive.asDouble > _legHorizontal) warnings.add('$at/xrange: wander ranges above 32 blocks became 32');
        }
        if (isFiniteNumber(yrange)) {
          converted.add('$at/yrange');
          if (yrange!.asPrimitive.asDouble > _legVertical) warnings.add('$at/yrange: wander heights above 8 blocks became 8');
        }
        if (isFiniteNumber(delay)) converted.add('$at/delay');
        waitTicks = isFiniteNumber(delay) && delay!.asPrimitive.asDouble >= 0 ? _floorClamp(delay.asPrimitive.asDouble, 0, _maxWait) : _defaultWanderWait;
        if (!_bool(data.get('pathfind'), true)) warnings.add('$at/pathfind: straight-line movement is not supported; the NPC plans paths');
        if (data.has('worldguardRegion') && data.get('worldguardRegion') is! JNull) {
          warnings.add('$at/worldguardRegion: WorldGuard wander regions are not supported; the NPC wanders around its centres');
        }
        wander = JObject()
          ..addInt('radius', radius)
          ..addInt('height', height);
      case destinationsProvider:
        // NPC Destinations walks the NPC itself; its trait converts to animus:schedule.
        return null;
      default:
        warnings.add('$base/provider: waypoint provider $provider is not supported; kept in citizens:review');
        return null;
    }
    final List<String> triggers = unsupported.toSet().toList()..sort();
    for (final String trigger in triggers) {
      warnings.add('$at: $trigger');
    }
    if (dropped > 0) warnings.add('$at: $dropped points in another world or without usable coordinates were left out');
    if (world.isEmpty) {
      if (route.isNotEmpty) warnings.add('$base: the NPC has no world, so its route was not converted');
      return null;
    }
    if (route.isEmpty && order != 'wander') return null;
    points = route.length;
    guides = helpers.length;
    _arrivals();
    final JObject module = JObject();
    module.addBool('enabled', true);
    module.addString('mode', 'walk');
    module.addDouble('speed', _speed());
    module.addString('order', order);
    if (order == 'sequence') module.addBool('loop', route.length > 1);
    module.addInt('waitTicks', waitTicks);
    module.add('points', route);
    if (order == 'random') {
      module.add('guides', helpers);
      module.addDouble('linkDistance', link!);
    } else if (order == 'wander') {
      module.add('wander', wander);
    }
    return module;
  }

  int _points(JElement? list, String path, int limit, JArray out, bool waypoint, bool triggers, List<String> unsupported) {
    int dropped = 0;
    for (final MapEntry<String, JElement> entry in listEntries(list)) {
      final String at = '$path/${entry.key}';
      final JObject? item = objectOf(entry.value);
      final JObject? location = waypoint ? objectOf(item?.get('location')) : item;
      final String locationPath = identical(location, item) ? at : '$at/location';
      if (location == null ||
          !isFiniteNumber(location.get('x')) ||
          !isFiniteNumber(location.get('y')) ||
          !isFiniteNumber(location.get('z')) ||
          world != _string(location.get('world'), '')) {
        dropped++;
        continue;
      }
      final double x = location.get('x')!.asPrimitive.asDouble;
      final double y = location.get('y')!.asPrimitive.asDouble;
      final double z = location.get('z')!.asPrimitive.asDouble;
      if (x.abs() > 29999984 || y.abs() > 29999984 || z.abs() > 29999984) {
        dropped++;
        continue;
      }
      if (out.length == limit) {
        warnings.add('$path: only the first $limit points were converted');
        break;
      }
      final JObject point = JObject();
      point.addDouble('x', x.floorToDouble() + 0.5);
      point.addBig('y', javaDoubleToLong(y.floorToDouble()));
      point.addDouble('z', z.floorToDouble() + 0.5);
      for (final String axis in const <String>['world', 'x', 'y', 'z']) {
        converted.add('$locationPath/$axis');
      }
      // Citizens walks to the block centre and never turns to a waypoint's facing; the world UUID only names the world.
      for (final String unused in const <String>['yaw', 'pitch', 'worldid']) {
        if (location.has(unused)) converted.add('$locationPath/$unused');
      }
      if (!triggers && item != null && item.has('triggers')) {
        notes['$at/triggers'] = const FieldNote(statusConverted, 'Citizens never runs triggers on guide waypoints');
      }
      if (triggers && item != null && item.has('triggers')) {
        int delay = 0;
        final List<JObject> steps = <JObject>[];
        for (final MapEntry<String, JElement> trigger in listEntries(item.get('triggers'))) {
          final JObject? data = objectOf(trigger.value);
          final String type = data == null ? '' : _string(data.get('type'), '');
          final String triggerPath = '$at/triggers/${trigger.key}';
          if (type == 'delay' && (isFiniteNumber(data!.get('delay')) || !data.has('delay'))) {
            // Citizens leaves out a delay of 0, its default.
            if (data.has('delay')) {
              final int added = delay + _floorClamp(data.get('delay')!.asPrimitive.asDouble, 0, _maxWait + 1);
              delay = added < _maxWait + 1 ? added : _maxWait + 1;
            }
            converted.add('$triggerPath/type');
            converted.add('$triggerPath/delay');
          } else if (type == 'speed') {
            // Citizens sets the navigator's speed for every later leg; a SpeedTrigger saves 1 when left at its default.
            point.addDouble('speed', citizensSpeed(isPositiveNumber(data!.get('speed')) ? data.get('speed')!.asPrimitive.asDouble : 1));
            converted.add('$triggerPath/type');
            converted.add('$triggerPath/speed');
          } else if (type == 'teleport') {
            _teleportTrigger(data!, triggerPath, point);
          } else if (type == 'chat') {
            _chatTrigger(data!, triggerPath, steps);
          } else if (type == 'command') {
            _commandTrigger(data!, triggerPath, steps);
          } else if (type == 'animation') {
            _animationTrigger(data!, triggerPath, point, steps);
          } else {
            unsupported.add('${type.isEmpty ? 'unknown' : type} waypoint triggers are not supported; kept in citizens:review');
          }
        }
        if (delay > _maxWait) warnings.add('$at/triggers: delays above 12000 ticks became 12000');
        if (delay > 0) point.addInt('waitTicks', delay > _maxWait ? _maxWait : delay);
        if (steps.isNotEmpty) arrivals[out.length] = _sequence(steps);
      }
      out.add(point);
    }
    return dropped;
  }

  /// A teleport trigger moves the NPC on arrival to the trigger's exact position and facing; one in another world names
  /// that world, and the route goes on there.
  void _teleportTrigger(JObject data, String path, JObject point) {
    if (_teleportTo(objectOf(data.get('location')), '$path/location', point)) converted.add('$path/type');
  }

  /// Writes the point's teleport from a Citizens location; false, with a warning, when it has no usable position.
  bool _teleportTo(JObject? location, String path, JObject point) {
    if (location == null || !isFiniteNumber(location.get('x')) || !isFiniteNumber(location.get('y')) || !isFiniteNumber(location.get('z'))) {
      warnings.add('$path: a teleport without a location was left out');
      return false;
    }
    final String target = _string(location.get('world'), '');
    if (target.isEmpty) {
      warnings.add('$path: a teleport without a world was left out');
      return false;
    }
    final JObject teleport = JObject();
    for (final String axis in const <String>['x', 'y', 'z']) {
      final double value = location.get(axis)!.asPrimitive.asDouble;
      if (value.abs() > 29999984) {
        warnings.add('$path: the teleport lies outside the world and was left out');
        return false;
      }
      teleport.addDouble(axis, value);
    }
    if (isFiniteNumber(location.get('yaw'))) teleport.addDouble('yaw', roundThousandth(location.get('yaw')!.asPrimitive.asDouble.remainder(360)));
    if (isFiniteNumber(location.get('pitch'))) {
      final double pitch = location.get('pitch')!.asPrimitive.asDouble;
      teleport.addDouble('pitch', roundThousandth(pitch > 90 ? 90 : (pitch < -90 ? -90 : pitch)));
    }
    if (target != world) teleport.addString('world', target);
    point.add('teleport', teleport);
    for (final String field in const <String>['world', 'x', 'y', 'z', 'yaw', 'pitch', 'worldid']) {
      if (location.has(field)) converted.add('$path/$field');
    }
    return true;
  }

  /// Animation trigger animations run in order on arrival; Citizens' `at` becomes the point's teleport when it has none.
  void _animationTrigger(JObject data, String path, JObject point, List<JObject> steps) {
    final int before = steps.length;
    for (final MapEntry<String, JElement> line in listEntries(data.get('animations'))) {
      final String name = line.value is JPrimitive ? line.value.asPrimitive.asString.toUpperCase() : '';
      final String? animation = citizensAnimations[name];
      if (animation == null) {
        warnings.add('$path/animations/${line.key}: the $name animation has no Animus animation; left out');
        continue;
      }
      steps.add(actionNode('animus:animate', _arguments('animation', animation)));
      converted.add('$path/animations/${line.key}');
    }
    final JObject? at = objectOf(data.get('at'));
    if (at != null && !point.has('teleport')) {
      _teleportTo(at, '$path/at', point);
    } else if (at != null) {
      warnings.add("$path/at: the point already teleports; the animation's own position was left out");
    }
    if (steps.length > before) converted.add('$path/type');
  }

  /// Chat trigger lines go to players within its radius, or to the NPC's world when Citizens' radius is unset.
  void _chatTrigger(JObject data, String path, List<JObject> steps) {
    double radius = isFiniteNumber(data.get('radius')) ? data.get('radius')!.asPrimitive.asDouble : -1;
    if (radius > _maxLookRange) {
      warnings.add('$path/radius: chat radii above 64 blocks became 64');
      radius = _maxLookRange.toDouble();
    }
    final int before = steps.length;
    for (final MapEntry<String, JElement> line in listEntries(data.get('lines'))) {
      if (line.value is! JPrimitive) continue;
      String text = line.value.asPrimitive.asString;
      if (text.contains('<p>') || text.contains('<player>')) {
        warnings.add('$path/lines/${line.key}: a waypoint has no player to name; left out');
        continue;
      }
      text = _placeholders(text, '$path/lines/${line.key}');
      if (text.isEmpty || text.length > _maxText) {
        warnings.add('$path/lines/${line.key}: empty or longer than 1024 characters; left out');
        continue;
      }
      final JObject arguments = _arguments('text', text)..addString('to', radius > 0 ? 'nearby' : 'world');
      if (radius > 0) arguments.addDouble('radius', math.max(1.0, radius));
      steps.add(actionNode('animus:message', arguments));
      converted.add('$path/lines/${line.key}');
    }
    if (steps.length > before) {
      converted.add('$path/type');
      if (data.has('radius')) converted.add('$path/radius');
    }
  }

  /// Command trigger commands run from the console, as Citizens runs them with no player.
  void _commandTrigger(JObject data, String path, List<JObject> steps) {
    final int before = steps.length;
    for (final MapEntry<String, JElement> line in listEntries(data.get('commands'))) {
      if (line.value is! JPrimitive) continue;
      String command = line.value.asPrimitive.asString;
      if (command.startsWith('/')) command = command.substring(1);
      if (command.contains('<p>') || command.contains('<player>')) {
        warnings.add('$path/commands/${line.key}: a waypoint has no player to name; left out');
        continue;
      }
      command = _placeholders(command, '$path/commands/${line.key}');
      if (command.isEmpty || command.length > _maxText) {
        warnings.add('$path/commands/${line.key}: empty or longer than 1024 characters; left out');
        continue;
      }
      steps.add(actionNode('animus:command', _arguments('command', command)..addString('as', 'console')));
      waypointCommands = true;
      converted.add('$path/commands/${line.key}');
    }
    if (steps.length > before) converted.add('$path/type');
  }

  /// The behavior `citizens:waypoints-<id>/<name>-route-stops`: one routine per point with chat or command triggers, run on arrival.
  void _arrivals() {
    if (arrivals.isEmpty) return;
    final JObject routines = JObject();
    final JArray triggers = JArray();
    final List<int> indexes = arrivals.keys.toList()..sort();
    for (final int index in indexes) {
      final String routine = 'point-$index';
      routines.add(routine, arrivals[index]);
      triggers.add(JObject()
        ..addString('id', routine)
        ..addString('event', 'waypoint')
        ..addInt('waypoint', index)
        ..addString('routine', routine));
    }
    final String id = citizensBehaviorPath('waypoints', key, name, 'route-stops');
    if (waypointCommands) {
      warnings.add('/traits/waypoints: waypoint commands stay denied until $_namespace:$id is on the [behaviors.actions] commandBehaviors list in config.toml');
    }
    _behavior(id, 'point-${indexes.first}', routines, triggers);
  }
}

final RegExp _newline = RegExp('<br>|\\n');
final RegExp _untranslated = RegExp(r'<[a-z_]+>|%[a-z_]+%');
final RegExp _citizensPlaceholder = RegExp(r'<[a-z_]+>');
final RegExp _listKey = RegExp(r'^(?:0|[1-9][0-9]{0,8})$');

/// A player casting a MythicMobs skill, `mm test cast <skill>`, which `mythic:cast-skill` does without the command permission.
final RegExp _mythicCast = RegExp(r'^(?:mythicmobs:)?(?:mm|mythicmobs)\s+(?:test|t)\s+(?:cast|c)\s+([A-Za-z0-9_.-]{1,128})(?:\s+-s)?\s*$', caseSensitive: false);
const Set<String> _hands = <String>{'LEFT', 'RIGHT', 'BOTH', 'SHIFT_LEFT', 'SHIFT_RIGHT', 'SHIFT_BOTH'};

/// The commands one click runs: those for that hand and those for both.
List<_Command> _clicks(List<_Command> commands, String hand, String both) =>
    commands.where((_Command command) => command.hand == hand || command.hand == both).toList();

bool _sameCommands(List<_Command> a, List<_Command> b) {
  if (a.length != b.length) return false;
  for (int index = 0; index < a.length; index++) {
    if (!identical(a[index], b[index])) return false;
  }
  return true;
}

JObject _select(List<JObject> choices, String quest, String scope, bool random) {
  if (choices.length == 1) return choices.first;
  final List<JObject> steps = <JObject>[];
  if (random) steps.add(actionNode('animus:set-quest-state', _quest(quest, scope)..addInt('random', choices.length)));
  for (int index = 0; index < choices.length; index++) {
    steps.add(_condition('animus:quest-state', _quest(quest, scope)..addInt('equals', index), choices[index]));
  }
  if (!random) {
    steps.add(actionNode('animus:advance-quest-state', _quest(quest, scope)..addInt('maximum', choices.length)));
    steps.add(_condition('animus:quest-state', _quest(quest, scope)..addInt('atLeast', choices.length),
        actionNode('animus:set-quest-state', _quest(quest, scope)..addInt('value', 0))));
  }
  return _sequence(steps);
}

JObject _quest(String name, String scope) => JObject()
  ..addString('name', name)
  ..addString('scope', scope);

JObject _condition(String capability, JObject arguments, JObject then) => JObject()
  ..addString('type', 'condition')
  ..addString('capability', capability)
  ..add('arguments', arguments)
  ..add('then', then);

JObject _sequence(List<JObject> steps) {
  if (steps.length == 1) return steps.first;
  return JObject()
    ..addString('type', 'sequence')
    ..add('steps', JArray(<JElement>[...steps]));
}

JObject _arguments(String field, String value) => JObject()..addString(field, value);

/// `CitizensBehaviors.entries`: items of a YAML sequence, or of a mapping with integer keys in numeric order.
List<MapEntry<String, JElement>> listEntries(JElement? value) {
  final List<MapEntry<String, JElement>> result = <MapEntry<String, JElement>>[];
  if (value is JArray) {
    for (int index = 0; index < value.length; index++) {
      result.add(MapEntry<String, JElement>('$index', value[index]));
    }
  } else if (value is JObject) {
    for (final MapEntry<String, JElement> entry in value.entries) {
      if (_listKey.hasMatch(entry.key)) result.add(entry);
    }
    result.sort((MapEntry<String, JElement> a, MapEntry<String, JElement> b) => int.parse(a.key).compareTo(int.parse(b.key)));
  }
  return result;
}

final RegExp _material = RegExp(r'^[a-z0-9_]+$');

String _string(JElement? value, String fallback) => value is JString ? value.value : fallback;
bool _bool(JElement? value, bool fallback) => value is JBool ? value.value : fallback;
int _clamp(BigInt value, int minimum, int maximum) {
  if (value < BigInt.from(minimum)) return minimum;
  if (value > BigInt.from(maximum)) return maximum;
  return value.toInt();
}

int _floorClamp(double value, int minimum, int maximum) => _clamp(javaDoubleToLong(value.floorToDouble()), minimum, maximum);
