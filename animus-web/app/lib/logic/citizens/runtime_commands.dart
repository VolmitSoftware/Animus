/// The commands of a click, a port of CitizensCommands in core without the
/// add-on files that the browser does not read.
part of 'runtime_behaviors.dart';

extension _Commands on _Runtime {
  void commands() {
    final Map<String, List<JObject>> clicks = <String, List<JObject>>{
      for (final String action in const <String>['interact', 'attack', 'sneak_interact', 'sneak_attack']) action: <JObject>[]
    };
    final JObject? trait = objectOf(traits.get('commandtrait'));
    if (trait != null) _citizensCommands(trait, clicks);
    final JObject routines = JObject();
    final JArray triggers = JArray();
    final List<JObject> right = clicks['interact']!;
    final List<JObject> left = clicks['attack']!;
    if (right.isNotEmpty && _sameNodes(right, left)) {
      _commandRoutine('click', 'any', right, routines, triggers);
    } else {
      _commandRoutine('right', 'interact', right, routines, triggers);
      _commandRoutine('left', 'attack', left, routines, triggers);
    }
    _commandRoutine('sneak-right', 'sneak_interact', clicks['sneak_interact']!, routines, triggers);
    _commandRoutine('sneak-left', 'sneak_attack', clicks['sneak_attack']!, routines, triggers);
    if (routines.isEmpty) return;
    if (routines.entries.any((MapEntry<String, JElement> routine) => _runs(routine.value, _privileged))) {
      warnings.add('$_commandBase: commands stay denied until $_namespace:${citizensBehaviorPath('commands', key, name, 'commands')} is on the [behaviors.actions] commandBehaviors list in config.toml');
    }
    _behavior(citizensBehaviorPath('commands', key, name, 'commands'), routines.keys.first, routines, triggers);
  }

  void _commandRoutine(String routine, String action, List<JObject> steps, JObject routines, JArray triggers) {
    if (steps.isEmpty) return;
    routines.add(routine, _sequence(steps));
    triggers.add(JObject()
      ..addString('id', routine)
      ..addString('event', 'interaction')
      ..addString('action', action)
      ..addString('routine', routine));
  }

  void _citizensCommands(JObject trait, Map<String, List<JObject>> clicks) {
    _hide = _bool(trait.get('hideErrorMessages'), false);
    if (trait.has('hideErrorMessages')) converted.add('$_commandBase/hideErrorMessages');
    final JObject? messages = objectOf(trait.get('customErrorMessages'));
    if (messages != null) {
      for (final MapEntry<String, JElement> message in messages.entries) {
        if (_commandMessages.containsKey(message.key) && message.value is JPrimitive) {
          _custom[message.key] = message.value.asPrimitive.asString;
          converted.add('$_commandBase/customErrorMessages/${pointerKey(message.key)}');
        }
      }
    }
    final (bool, _Charge?) clickCost = _cost(trait.get('cost'), trait.get('experienceCost'), trait.get('itemRequirements'), _commandBase, 'itemRequirements');
    if (!clickCost.$1) {
      warnings.add('$_commandBase: the click cost has items that cannot be matched exactly, so no commands were converted');
      return;
    }
    final List<String> lentPaths = _lend(trait);
    final List<_Command> commands = <_Command>[];
    for (final MapEntry<String, JElement> entry in listEntries(trait.get('commands'))) {
      final _Command? command = _command(entry.key, objectOf(entry.value));
      if (command != null) commands.add(command);
    }
    if (_lent.isNotEmpty && _lentUsed) {
      converted.addAll(lentPaths);
      if (trait.has('temporaryPermissionsDuration')) converted.add('$_commandBase/temporaryPermissionsDuration');
    } else if (_lent.isNotEmpty) {
      const String reason = 'Animus lends permissions only to commands the clicking player runs, and this NPC has none';
      warnings.add('$_commandBase/temporaryPermissions: $reason, so they are not granted');
      for (final String field in const <String>['temporaryPermissions', 'temporaryPermissionsDuration']) {
        notes['$_commandBase/$field'] = const FieldNote(requiresReview, reason);
      }
    }
    if (commands.isEmpty) return;
    commands.sort((_Command a, _Command b) => a.id.compareTo(b.id));
    String mode = _string(trait.get('executionMode'), 'LINEAR').toUpperCase();
    if (trait.has('executionMode')) converted.add('$_commandBase/executionMode');
    if (!const <String>{'LINEAR', 'RANDOM', 'CYCLE', 'SEQUENTIAL'}.contains(mode)) {
      warnings.add('$_commandBase/executionMode: $mode is not known; commands run in order');
      mode = 'LINEAR';
    }
    final Map<String, List<_Command>> hands = <String, List<_Command>>{
      'interact': _clicks(commands, 'RIGHT', 'BOTH'),
      'attack': _clicks(commands, 'LEFT', 'BOTH'),
      'sneak_interact': _clicks(commands, 'SHIFT_RIGHT', 'SHIFT_BOTH'),
      'sneak_attack': _clicks(commands, 'SHIFT_LEFT', 'SHIFT_BOTH'),
    };
    const Map<String, String> names = <String, String>{'interact': 'right', 'attack': 'left', 'sneak_interact': 'sneak-right', 'sneak_attack': 'sneak-left'};
    final List<_Command> right = hands['interact']!;
    for (final MapEntry<String, List<_Command>> hand in hands.entries) {
      if (hand.value.isEmpty) continue;
      final String routine = hand.key == 'attack' && _sameCommands(right, hand.value) ? 'right' : names[hand.key]!;
      JObject body = _mode(hand.value, mode, 'commands-$key-$routine');
      if (clickCost.$2 != null) body = _runsCommand(body) ? _allowed(clickCost.$2!.gate(body)) : clickCost.$2!.gate(body);
      clicks[hand.key]!.add(body);
    }
    if ((hands['sneak_interact']!.isNotEmpty || hands['sneak_attack']!.isNotEmpty) && commands.any((_Command command) => !command.hand.startsWith('SHIFT_'))) {
      warnings.add('$_commandBase: LEFT, RIGHT and BOTH commands also run on a sneaking click, beside the SHIFT ones');
    }
  }

  /// Reads the temporary permissions and their duration; returns the paths of the nodes it keeps.
  List<String> _lend(JObject trait) {
    final List<String> nodes = <String>[];
    final List<String> paths = <String>[];
    for (final MapEntry<String, JElement> entry in listEntries(trait.get('temporaryPermissions'))) {
      if (entry.value is! JPrimitive) continue;
      final String node = javaTrim(entry.value.asPrimitive.asString);
      final String at = '$_commandBase/temporaryPermissions/${entry.key}';
      if (!_permissionNode.hasMatch(node)) {
        warnings.add('$at: $node is not a permission node; not granted');
        notes[at] = const FieldNote(requiresReview, 'not a permission node');
        continue;
      }
      if (nodes.length == _maxLent) {
        warnings.add('$_commandBase/temporaryPermissions: only the first $_maxLent permissions are granted');
        break;
      }
      nodes.add(node);
      paths.add(at);
    }
    _lent = List<String>.unmodifiable(nodes);
    final JElement? duration = trait.get('temporaryPermissionsDuration');
    final int ticks = isFiniteNumber(duration) ? _floorClamp(duration!.asPrimitive.asDouble, -1, _maxLentTicks + 1) : 0;
    if (ticks > _maxLentTicks) warnings.add('$_commandBase/temporaryPermissionsDuration: temporary permissions last at most $_maxLentTicks ticks');
    _lentTicks = ticks < 0 ? 0 : ticks > _maxLentTicks ? _maxLentTicks : ticks;
    return paths;
  }

  JObject _mode(List<_Command> commands, String mode, String quest) {
    final List<JObject> nodes = <JObject>[
      for (final _Command command in commands.sublist(0, commands.length < _maxChoices ? commands.length : _maxChoices)) command.node
    ];
    if (commands.length > _maxChoices) warnings.add('$_commandBase/commands: only the first $_maxChoices commands for one click were converted');
    return switch (mode) {
      'RANDOM' => _select(nodes, quest, 'npc', true),
      'CYCLE' => _select(nodes, quest, 'npc', false),
      'SEQUENTIAL' => _select(nodes, quest, 'relationship', false),
      _ => _sequence(nodes),
    };
  }

  _Command? _command(String id, JObject? data) {
    final String at = '$_commandBase/commands/$id';
    if (data == null || !data.has('command') || data.get('command') is! JPrimitive) return null;
    final String hand = _string(data.get('hand'), 'BOTH').toUpperCase();
    if (!_hands.contains(hand)) {
      warnings.add('$at/hand: $hand is not a Citizens click; not converted');
      return null;
    }
    final (bool, _Charge?) cost = _cost(data.get('cost'), data.get('experienceCost'), data.get('itemCost'), at, 'itemCost');
    if (!cost.$1) {
      warnings.add('$at/itemCost: an item cost cannot be matched exactly; not converted');
      return null;
    }
    final bool npc = _bool(data.get('npc'), false);
    final bool player = _bool(data.get('player'), false);
    final bool op = _bool(data.get('op'), false);
    String text = data.get('command')!.asPrimitive.asString;
    if (text.startsWith('/')) text = text.substring(1);
    text = _commandPlaceholders(text, '$at/command', npc: npc);
    if (text.isEmpty || text.length > _maxText) {
      warnings.add('$at/command: empty or longer than 1024 characters; not converted');
      return null;
    }
    final RegExpMatch? mythic = (player || op) && !npc ? _mythicCast.firstMatch(text) : null;
    final JObject run;
    if (mythic != null) {
      run = actionNode('mythic:cast-skill', _arguments('skill', mythic.group(1)!)..addString('caster', 'player'));
      warnings.add('$at/command: the MythicMobs skill cast became mythic:cast-skill, which needs MythicMobs on the server');
    } else {
      switch (readCitizensLine(text, (player || op) && !npc, key)) {
        case ReviewLine(:final String reason):
          warnings.add('$at/command: $reason; not converted');
          notes[at] = FieldNote(requiresReview, '$reason; kept in citizens:review');
          return null;
        case MappedLine(:final JObject node, :final String? note):
          run = node;
          if (note != null) warnings.add('$at/command: $note');
        case PlainLine():
          if (npc && player) warnings.add("$at/npc: the NPC's own player body ran the command; it now runs from the console, with the NPC's name for the player");
          final bool asPlayer = (player || op) && !npc;
          final JObject arguments = _arguments('command', text)..addString('as', asPlayer ? 'player' : 'console');
          if (asPlayer && op) arguments.addBool('asOperator', true);
          if (asPlayer && !op && _lent.isNotEmpty) {
            arguments.add('permissions', JArray(<JElement>[for (final String node in _lent) JString(node)]));
            if (_lentTicks > 0) arguments.addInt('permissionTicks', _lentTicks);
            _lentUsed = true;
          }
          if (_placeholderApi.hasMatch(text)) warnings.add('$at/command: $_filled');
          run = actionNode('animus:command', arguments);
      }
    }
    final String flag = 'commands-$key-$id';
    final int cooldown = _seconds(data.get('cooldown'), '$at/cooldown');
    final int globalCooldown = _seconds(data.get('globalcooldown'), '$at/globalcooldown');
    final int uses = _whole(data.get('n'), '$at/n');
    final int globalUses = _whole(data.get('gn'), '$at/gn');
    final List<JObject> effects = <JObject>[
      if (cost.$2 != null) cost.$2!.take(),
      if (cooldown > 0) _setFlag('$flag-cooldown', 'relationship', cooldown),
      if (globalCooldown > 0) _setFlag('$flag-global-cooldown', 'npc', globalCooldown),
      if (uses > 0) actionNode('animus:advance-quest-state', _quest('$flag-uses', 'relationship')),
      if (globalUses > 0) actionNode('animus:advance-quest-state', _quest('$flag-global-uses', 'npc')),
    ];
    final bool taxed = effects.isNotEmpty;
    effects.add(run);
    JObject node = _sequence(effects);
    if (cost.$2 != null) node = cost.$2!.afford(node);
    if (globalUses > 0) node = _refuse(_stage('$flag-global-uses', 'npc', globalUses), 'GLOBAL_MAXIMUM_TIMES_USED', '$globalUses', '', node);
    if (uses > 0) node = _refuse(_stage('$flag-uses', 'relationship', uses), 'MAXIMUM_TIMES_USED', '$uses', '', node);
    if (globalCooldown > 0) node = _refuse(_check('animus:flag-state', _quest('$flag-global-cooldown', 'npc')), 'ON_GLOBAL_COOLDOWN', '', '', node);
    if (cooldown > 0) node = _refuse(_check('animus:flag-state', _quest('$flag-cooldown', 'relationship')), 'ON_COOLDOWN', '', '', node);
    if (taxed && run.get('capability')!.asPrimitive.asString == 'animus:command') node = _allowed(node);
    final List<MapEntry<String, JElement>> permissions = listEntries(data.get('permissions'));
    for (int index = permissions.length - 1; index >= 0; index--) {
      final JElement permission = permissions[index].value;
      if (permission is! JPrimitive) continue;
      node = _otherwise(_condition('animus:has-permission', _arguments('permission', permission.asString), node), _message('NO_PERMISSION', '', ''));
      converted.add('$at/permissions/${permissions[index].key}');
    }
    if (isFiniteNumber(data.get('delay')) && data.get('delay')!.asPrimitive.asDouble >= 1) {
      final JObject wait = JObject()
        ..addString('type', 'wait')
        ..addInt('ticks', _floorClamp(data.get('delay')!.asPrimitive.asDouble, 1, _maxCooldown));
      node = _sequence(<JObject>[wait, node]);
      converted.add('$at/delay');
    }
    for (final String field in const <String>['command', 'hand', 'player', 'op', 'npc']) {
      if (data.has(field)) converted.add('$at/$field');
    }
    return _Command(int.parse(id), hand, node);
  }

  int _seconds(JElement? value, String at) {
    if (!isFiniteNumber(value)) return 0;
    converted.add(at);
    return _floorClamp(value!.asPrimitive.asDouble, 0, _maxExpiry);
  }

  int _whole(JElement? value, String at) {
    if (!isFiniteNumber(value)) return 0;
    converted.add(at);
    return _floorClamp(value!.asPrimitive.asDouble, 0, 1000000);
  }

  /// A cost, or null inside a true result when there is none; false when an item cannot be matched exactly.
  (bool, _Charge?) _cost(JElement? money, JElement? levels, JElement? items, String at, String itemField) {
    final JObject arguments = JObject();
    bool exact = true;
    if (isPositiveNumber(money)) {
      arguments.add('money', citizensMoney(money!.asPrimitive.asDouble));
      converted.add('$at/cost');
    }
    if (isPositiveNumber(levels)) {
      arguments.addInt('levels', _floorClamp(levels!.asPrimitive.asDouble, 1, 100000));
      converted.add('$at/experienceCost');
    }
    final JArray wanted = JArray();
    for (final MapEntry<String, JElement> entry in listEntries(items)) {
      final CitizensStack? stack = readCitizensStack(entry.value);
      if (stack == null) continue;
      if (stack.inexact != null) {
        exact = false;
        continue;
      }
      wanted.add(JObject()
        ..add('item', stack.item.deepCopy())
        ..addInt('amount', stack.amount < 6400 ? stack.amount : 6400));
      converted.add('$at/$itemField/${entry.key}');
    }
    if (!exact) return (false, null);
    if (wanted.isNotEmpty) arguments.add('items', wanted);
    return (true, arguments.isEmpty ? null : _Charge(this, arguments));
  }

  JObject? _message(String error, String first, String second) {
    if (_hide) return null;
    final String text = (_custom[error] ?? _commandMessages[error]!).replaceAll('{0}', first).replaceAll('{1}', second);
    if (javaIsBlank(text)) return null;
    return _plain(_commandPlaceholders(text, '$_commandBase/customErrorMessages/$error', npc: false));
  }

  /// Runs the message when the check holds and `node` otherwise.
  JObject _refuse(JObject check, String error, String first, String second, JObject node) {
    final JObject? message = _message(error, first, second);
    check.add('then', message ?? _sequence(const <JObject>[]));
    check.add('else', node);
    return check;
  }

  void _behavior(String path, String entry, JObject routines, JArray triggers) {
    final JObject document = JObject()
      ..addInt('schemaVersion', 1)
      ..addInt('revision', 1)
      ..addString('id', '$_namespace:$path')
      ..addString('entry', entry)
      ..add('routines', routines)
      ..add('triggers', triggers);
    behaviors.add('$_namespace:$path');
    documents.add(BehaviorDocument('behaviors/$_namespace/$path.json', writeJson(document)));
  }

  /// Core's `CitizensCommands.placeholders`: Citizens' own placeholders written in, PlaceholderAPI's kept for Animus to fill.
  String _commandPlaceholders(String text, String path, {required bool npc}) {
    final String player = npc ? name : '{player_name}';
    final String result =
        text.replaceAll('<player>', player).replaceAll('<p>', player).replaceAll('%player%', player).replaceAll('<npc>', name).replaceAll('<id>', key);
    if (_citizensPlaceholder.hasMatch(result)) warnings.add('$path: placeholders other than <p>, <player>, <npc> and <id> are not filled in');
    return result;
  }

  /// Core's `CitizensBehaviors.placeholders`: the clicking player becomes {player_name}; the NPC's own name and id are written in.
  String _placeholders(String text, String path) {
    final String result = text.replaceAll('<player>', '{player_name}').replaceAll('<p>', '{player_name}').replaceAll('<npc>', name).replaceAll('<id>', key);
    if (_untranslated.hasMatch(result)) warnings.add('$path: placeholders other than <p>, <player>, <npc> and <id> are not filled in');
    return result;
  }
}
