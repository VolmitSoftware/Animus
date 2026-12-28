/// Where an NPC looks, and what it says to those who come near.
part of 'runtime_behaviors.dart';

extension _Looks on _Runtime {
  double _speed() {
    final JObject? navigator = objectOf(record.get('navigator'));
    final JElement? modifier = navigator?.get('speedmodifier');
    double factor = 1;
    if (isPositiveNumber(modifier)) {
      factor = modifier!.asPrimitive.asDouble;
      converted.add('/navigator/speedmodifier');
    }
    return citizensSpeed(factor);
  }

  /// The NPC is an armor stand: Citizens' `type` trait, with or without its namespace.
  bool _armorStand() {
    final JElement? type = traits.get('type');
    if (type is! JPrimitive) return false;
    final String key = type.asString.toLowerCase();
    return key == 'armor_stand' || key == 'minecraft:armor_stand';
  }

  JObject? lookClose() {
    final JObject? look = objectOf(traits.get('lookclose'));
    if (look == null) return null;
    const String base = '/traits/lookclose';
    final JObject values = defaults.get('lookclose')! as JObject;
    bool enabled = _flag(look, 'enabled', values.get('enabled')!.asPrimitive.asBoolean, base);
    // A posed stand that turns to players breaks the scene it was posed for; only a save that turns it on explicitly does.
    if (enabled && _armorStand() && !look.has('enabled')) {
      enabled = false;
      warnings.add("$base/enabled: an armor stand keeps its own facing and pose, so the server's look-close default is not applied; "
          'set enabled in animus:look-close to turn it toward players');
    }
    final bool realistic = _flag(look, 'realisticlooking', values.get('realisticlooking')!.asPrimitive.asBoolean, base);
    final bool disabled = _flag(look, 'disablewhilenavigating', values.get('disablewhilenavigating')!.asPrimitive.asBoolean, base);
    double range = 10;
    if (isPositiveNumber(look.get('range'))) {
      range = look.get('range')!.asPrimitive.asDouble;
      converted.add('$base/range');
    }
    if (range > _maxLookRange) {
      warnings.add('$base/range: look ranges above 64 blocks became 64; lower it in animus:look-close if that is too far');
      range = _maxLookRange.toDouble();
    }
    if (range < 1) range = 1;
    final bool npcs = _flag(look, 'targetnpcs', false, base);
    // A linked body turns with the head, as Animus turns every NPC; head-only looking leaves the body where it stands.
    final bool linked = _flag(look, 'linkedbody', false, base);
    final bool headOnly = _flag(look, 'headonly', false, base) && !linked;
    final bool perPlayer = _flag(look, 'perplayer', false, base);
    final JObject module = JObject()
      ..addBool('enabled', enabled)
      ..addDouble('range', range)
      ..addBool('lineOfSight', realistic)
      ..addBool('whileNavigating', !disabled);
    if (npcs) module.addBool('npcs', true);
    if (headOnly) module.addBool('headOnly', true);
    if (perPlayer) module.addBool('perPlayer', true);
    final JArray? permissions = _filter(look, base);
    if (permissions == null) {
      module.addBool('enabled', false);
      warnings.add('$base/filter: the filter admits no players, so look-close is off');
    } else if (permissions.isNotEmpty) {
      module.add('permissions', permissions);
    }
    final JObject? turn = _turnRate();
    if (turn != null) module.add('turnRate', turn);
    // Citizens switches to a random player in range every random look delay.
    if (_flag(look, 'randomSwitchTargets', false, base)) {
      final String delayKey = look.has('randomlookdelay') ? 'randomlookdelay' : 'randomLookDelay';
      final JElement? delay = look.get(delayKey);
      module.addInt('switchTicks', isFiniteNumber(delay) ? _floorClamp(delay!.asPrimitive.asDouble, 1, _maxWait) : _defaultRandomLookDelay);
      if (isFiniteNumber(delay)) converted.add('$base/$delayKey');
    }
    final JObject? random = _randomLook(look, base);
    if (random != null) module.add('randomLook', random);
    return module;
  }

  /// Citizens' look-close filter as the permissions a player must hold; a group becomes `group.<name>`. Null when no player passes.
  JArray? _filter(JObject look, String base) {
    final JArray permissions = JArray();
    final JElement? value = look.get('filter');
    if (value is! JPrimitive || value.asString.trim().isEmpty) return permissions;
    final String path = '$base/filter';
    bool groups = false;
    bool players = true;
    for (final String argument in value.asString.trim().split(RegExp(' +'))) {
      final int split = argument.indexOf('=');
      final String name = split < 0 ? argument : argument.substring(0, split);
      final List<String> values = split < 0 ? <String>[] : argument.substring(split + 1).split(',');
      switch (name.toLowerCase()) {
        case 'type':
          bool player = false;
          for (final String type in values) {
            player |= type.trim().toLowerCase() == 'player' || type.trim().toLowerCase() == 'minecraft:player';
          }
          players &= player;
        case 'permission' || 'perm':
          for (final String node in values) {
            if (node.trim().isNotEmpty && permissions.length < 8) permissions.addString(node.trim());
          }
        case 'group':
          for (final String group in values) {
            if (group.trim().isNotEmpty && permissions.length < 8) {
              permissions.addString('group.${group.trim().toLowerCase()}');
              groups = true;
            }
          }
        default:
          notes[path] = FieldNote(requiresReview, 'filter part $name is not known; the NPC looks at any player');
          return permissions;
      }
    }
    if (!players) {
      notes[path] = const FieldNote(requiresReview, 'the filter admits no players, so look-close is off');
      return null;
    }
    notes[path] = FieldNote(statusConverted, groups ? 'groups became group.<name> permissions, which LuckPerms and most permission plugins grant to group members' : '');
    return permissions;
  }

  /// Citizens' gradual rotation as the most a look turns each tick; null for its defaults or immediate turning.
  JObject? _turnRate() {
    final JObject? rotation = objectOf(traits.get('rotationtrait'));
    final JObject? parameters = rotation == null ? null : objectOf(rotation.get('globalParameters'));
    if (parameters == null || _bool(parameters.get('immediate'), false)) return null;
    final double yaw = isFiniteNumber(parameters.get('maxYawPerTick')) ? math.max(0.0, math.min(360.0, parameters.get('maxYawPerTick')!.asPrimitive.asDouble)) : _rotationYaw;
    double pitch = isFiniteNumber(parameters.get('maxPitchPerTick')) ? math.max(0.0, math.min(180.0, parameters.get('maxPitchPerTick')!.asPrimitive.asDouble)) : _rotationPitch;
    if (_bool(parameters.get('lockPitch'), false)) pitch = 0;
    if (yaw == _rotationYaw && pitch == _rotationPitch) return null;
    return JObject()
      ..addDouble('yaw', yaw)
      ..addDouble('pitch', pitch);
  }

  JObject? _randomLook(JObject look, String base) {
    bool declared = false;
    for (final String key in const <String>['enableRandomLook', 'randomlookdelay', 'randomLookDelay', 'randomYawRange', 'randomPitchRange']) {
      declared |= look.has(key);
    }
    if (!declared) return null;
    final JObject random = JObject();
    random.addBool('enabled', _flag(look, 'enableRandomLook', false, base));
    final String delayKey = look.has('randomlookdelay') ? 'randomlookdelay' : 'randomLookDelay';
    final JElement? delay = look.get(delayKey);
    int ticks = _defaultRandomLookDelay;
    if (isFiniteNumber(delay)) {
      ticks = _floorClamp(delay!.asPrimitive.asDouble, 1, _maxWait);
      converted.add('$base/$delayKey');
    }
    random.addInt('delayTicks', ticks);
    random.add('yaw', _angles(look, 'randomYawRange', -360, 360, 0, 360, base));
    random.add('pitch', _angles(look, 'randomPitchRange', -90, 90, 0, 0, base));
    return random;
  }

  JArray _angles(JObject look, String key, double minimum, double maximum, double low, double high, String base) {
    final List<MapEntry<String, JElement>> bounds = listEntries(look.get(key));
    if (bounds.length == 2 && isFiniteNumber(bounds[0].value) && isFiniteNumber(bounds[1].value)) {
      final double a = bounds[0].value.asPrimitive.asDouble;
      final double b = bounds[1].value.asPrimitive.asDouble;
      final double smaller = math.min(a, b);
      final double larger = math.max(a, b);
      low = smaller > minimum ? smaller : minimum;
      high = larger < maximum ? larger : maximum;
      for (final MapEntry<String, JElement> bound in bounds) {
        converted.add('$base/$key/${bound.key}');
      }
    }
    return JArray()
      ..addDouble(low)
      ..addDouble(high);
  }

  bool _flag(JObject object, String field, bool fallback, String base) {
    final JElement? value = object.get(field);
    if (value is JBool) {
      converted.add('$base/$field');
      return value.value;
    }
    return fallback;
  }

  void text() {
    final JObject? text = objectOf(traits.get('text'));
    if (text == null) return;
    const String base = '/traits/text';
    final List<List<String>> lines = <List<String>>[];
    for (final MapEntry<String, JElement> entry in listEntries(text.get('text'))) {
      final JElement value = entry.value;
      if (value is! JString) continue;
      if (lines.length == _maxChoices) {
        warnings.add('$base/text: only the first $_maxChoices lines were converted');
        break;
      }
      final List<String> parts = <String>[];
      for (final String part in value.value.split(_newline)) {
        if (part.isEmpty) continue;
        String spoken = _placeholders(part, '$base/text/${entry.key}');
        if (spoken.length > _maxText) {
          warnings.add('$base/text/${entry.key}: cut to 1024 characters');
          spoken = spoken.substring(0, _maxText);
        }
        parts.add(spoken);
      }
      if (parts.isEmpty) continue;
      converted.add('$base/text/${entry.key}');
      lines.add(parts);
    }
    if (lines.isEmpty) return;
    final bool close = _bool(text.get('talk-close'), false);
    final bool random = _bool(text.get('random-talker'), false);
    for (final String field in const <String>['talk-close', 'random-talker', 'range', 'delay']) {
      if (text.has(field)) converted.add('$base/$field');
    }
    double range = isPositiveNumber(text.get('range')) ? text.get('range')!.asPrimitive.asDouble : 5;
    if (range > _maxProximity) {
      warnings.add('$base/range: talk ranges above 32 blocks became 32');
      range = _maxProximity.toDouble();
    }
    final int cooldown = isFiniteNumber(text.get('delay')) && text.get('delay')!.asPrimitive.asDouble > 0
        ? _floorClamp(text.get('delay')!.asPrimitive.asDouble, 0, _maxCooldown)
        : 100;
    final String item = _string(text.get('talkitem'), 'default');
    final String? held = close || item == 'default' || item.contains('*') || item.isEmpty ? null : _heldItem(item);
    if (text.has('talkitem')) converted.add('$base/talkitem');
    // Speech bubbles show each line over the NPC for Citizens' bubble duration, 50 ticks by default.
    final bool bubbles = _bool(text.get('speech-bubbles'), false);
    final bool chat = !bubbles || _bool(text.get('send-text-to-chat'), true);
    final int bubbleTicks = isFiniteNumber(text.get('speech-bubble-duration')) && text.get('speech-bubble-duration')!.asPrimitive.asDouble > 0
        ? _floorClamp(text.get('speech-bubble-duration')!.asPrimitive.asDouble, 1, 1200)
        : 50;
    for (final String field in const <String>['speech-bubbles', 'send-text-to-chat', 'speech-bubble-duration']) {
      if (text.has(field)) converted.add('$base/$field');
    }
    final List<JObject> choices = <JObject>[
      for (final List<String> parts in lines)
        _sequence(<JObject>[
          for (final String part in parts) actionNode('animus:say', _spoken(part, bubbles ? bubbleTicks : 0, chat)),
        ]),
    ];
    JObject main = _select(choices, 'text-$key', 'npc', random);
    if (held != null) {
      main = JObject()
        ..addString('type', 'condition')
        ..addString('expression', held)
        ..add('then', main);
    }
    final JObject trigger = JObject();
    if (close) {
      trigger
        ..addString('id', 'near')
        ..addString('event', 'proximity')
        ..addString('phase', 'enter')
        ..addDouble('radius', range);
    } else {
      trigger
        ..addString('id', 'click')
        ..addString('event', 'interaction')
        ..addString('action', 'interact');
    }
    // Citizens spaces each player's lines on their own, so one player never holds back another.
    trigger.addInt('playerCooldownTicks', cooldown);
    _behavior(citizensBehaviorPath('text', key, name, 'talk'), 'main', JObject()..add('main', main), JArray(<JElement>[trigger]));
  }

  /// The arguments of one spoken line, with its speech bubble and without chat when Citizens sent none.
  static JObject _spoken(String part, int bubbleTicks, bool chat) {
    final JObject spoken = _arguments('text', part);
    if (bubbleTicks > 0) spoken.addInt('bubbleTicks', bubbleTicks);
    if (!chat) spoken.addBool('chat', false);
    return spoken;
  }

  /// Citizens' talk item, a comma list of material names, as a check of the clicking player's held item.
  static String? _heldItem(String pattern) {
    final List<String> checks = <String>[];
    for (final String part in pattern.split(',')) {
      String material = part.trim().toLowerCase();
      if (material.startsWith('minecraft:')) material = material.substring('minecraft:'.length);
      if (!_material.hasMatch(material)) continue;
      checks.add("same(player.item_in_hand, 'minecraft:$material')");
    }
    return checks.isEmpty ? null : checks.join(' || ');
  }
}
