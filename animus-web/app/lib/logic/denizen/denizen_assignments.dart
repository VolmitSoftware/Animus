/// Assignment and interact scripts.
part of 'denizen_converter.dart';

extension _Assignments on _Converter {
  // ---- Assignments ----

  void assignment(DenizenContainer container, SplayTreeMap<String, String> documents) {
    final _Doc doc = _Doc(false);
    final JArray triggers = JArray();
    final DenizenNode? actions = container.body.get('actions');
    DenizenSequence? onAssignment;
    if (actions is DenizenMapping) {
      final DenizenNode? assigned = actions.get('on assignment');
      if (assigned is DenizenSequence) onAssignment = assigned;
    }
    final int range = radius(container, onAssignment);
    if (actions is DenizenMapping) {
      for (final DenizenEntry entry in actions.entries) {
        final String event = _collapse(entry.key);
        final DenizenNode sequence = entry.value;
        if (sequence is! DenizenSequence) {
          record(container, entry.line, 'event', event, entry.key, false, 'action without a script list');
          continue;
        }
        final _Scope scope = _Scope.of(doc, true, container, null, -1, const <String, String>{});
        if (event == 'on assignment') {
          assignmentAction(container, entry, sequence, scope, triggers);
          continue;
        }
        final List<String>? mapped = switch (event) {
          'on click' => <String>['interaction', 'interact', 'click'],
          'on damage' => <String>['damage', '', 'damage'],
          'on enter proximity' => <String>['proximity', 'enter', 'proximity'],
          'on exit proximity' => <String>['proximity', 'leave', 'proximity'],
          'on spawn' => <String>['spawn', '', ''],
          'on despawn' => <String>['despawn', '', ''],
          'on death' => <String>['death', '', ''],
          _ => null,
        };
        if (event == 'on damaged') {
          record(container, entry.line, 'event', event, entry.key, false, _onDamaged);
          commands.preserveItems(scope, sequence.items, 0, 'inside an action that is kept');
          continue;
        }
        if (mapped == null) {
          record(container, entry.line, 'event', event, entry.key, false, 'no Animus trigger for this action');
          commands.preserveItems(scope, sequence.items, 0, 'inside an action that is kept: no Animus trigger for this action');
          continue;
        }
        if (mapped[2].isNotEmpty && !enabled(container, mapped[2], onAssignment)) {
          record(container, entry.line, 'event', event, entry.key, false, 'the ${mapped[2]} trigger is off on every NPC with this assignment');
          commands.preserveItems(scope, sequence.items, 0, 'inside an action whose trigger is off');
          continue;
        }
        final String routine = event.replaceAll(' ', '-');
        if (doc.routines.length >= behaviorMaximumRoutines) {
          record(container, entry.line, 'event', event, entry.key, false, 'more than 32 routines in one behavior');
          commands.preserveItems(scope, sequence.items, 0, 'inside an action past the routine limit');
          continue;
        }
        doc.routines[routine] = JObject();
        doc.routines[routine] = _sequence(commands.block(sequence.items, 0, scope));
        record(container, entry.line, 'event', event, entry.key, true, '');
        final JObject trigger = JObject()
          ..addString('id', routine)
          ..addString('event', mapped[0]);
        if (mapped[0] == 'interaction') trigger.addString('action', mapped[1]);
        if (mapped[0] == 'proximity') {
          trigger
            ..addString('phase', mapped[1])
            ..addInt('radius', range);
        }
        // Denizen runs it only when a player, or a player's projectile, hurts the NPC.
        if (mapped[0] == 'damage') trigger.addBool('players', true);
        trigger.addString('routine', routine);
        if (mapped[2].isNotEmpty) cooldown(trigger, container, mapped[2]);
        triggers.add(trigger);
      }
    } else if (actions != null) {
      record(container, actions.line, 'event', 'actions', 'actions', false, 'actions is not a list of actions');
    }
    final DenizenNode? list = container.body.get('interact scripts');
    if (list is DenizenSequence) {
      for (final DenizenItem item in list.items) {
        final bool found = interactFor(item.text) != null;
        record(container, item.line, 'event', 'interact script', item.text, found, found ? '' : 'no interact script with this name');
      }
    }
    otherKeys(container, <String>['type', 'actions', 'interact scripts', 'debug'], 'assignment');
    if (doc.routines.isEmpty) {
      if (outcomesOf(container).isEmpty) record(container, container.line, 'container', 'assignment', container.name, true, '');
      return;
    }
    if (document(behaviorId('assignment', container), doc, container, triggers, documents) && doc.routines.containsKey('on-assignment')) {
      for (final _Npc npc in npcs) {
        if (npc.assignments.contains(container.name.toLowerCase())) guards.putIfAbsent(npc.uuid, () => <String>[]).add(guardFlag(container));
      }
    }
  }

  String guardFlag(DenizenContainer container) {
    final String flag = 'assigned-${slug(container.name)}';
    return flag.length > 64 ? flag.substring(0, 64) : flag;
  }

  /// `on assignment`: trigger lines are read as settings; any other commands become the `on-assignment` routine, run
  /// by a spawn trigger and guarded by the NPC flag `assigned-<slug>`, so it runs once per NPC. The import sets that
  /// flag on the NPCs that already had the assignment.
  void assignmentAction(DenizenContainer container, DenizenEntry entry, DenizenSequence sequence, _Scope scope, JArray triggers) {
    record(container, entry.line, 'event', 'on assignment', entry.key, true, '');
    final List<DenizenItem> rest = <DenizenItem>[];
    for (final DenizenItem item in sequence.items) {
      if (denizenCommand(item.text).name == 'trigger' && item.children == null) {
        outcome(scope, item, 'command', 'trigger', true, '');
      } else {
        rest.add(item);
      }
    }
    if (rest.isEmpty) return;
    if (!_reserve(scope.doc.routines, 'on-assignment')) {
      commands.preserveItems(scope, rest, 0, 'inside on assignment past the routine limit');
      return;
    }
    final String flag = guardFlag(container);
    final List<JObject> steps = <JObject>[
      actionNode(
          'animus:set-flag',
          JObject()
            ..addString('name', flag)
            ..addString('scope', 'npc')),
      ...commands.block(rest, 0, scope),
    ];
    final JObject guard = JObject()
      ..addString('type', 'condition')
      ..addString('expression', "!has_flag('npc', ${_quote(flag)})")
      ..add('then', _sequence(steps));
    scope.doc.routines['on-assignment'] = guard;
    triggers.add(JObject()
      ..addString('id', 'on-assignment')
      ..addString('event', 'spawn')
      ..addString('routine', 'on-assignment'));
  }

  /// The interact scripts an assignment lists, in order, as `- name` or `- 10 name`.
  List<DenizenContainer> interactList(DenizenContainer assignment) {
    final List<DenizenContainer> found = <DenizenContainer>[];
    final DenizenNode? list = assignment.body.get('interact scripts');
    if (list is! DenizenSequence) return found;
    for (final DenizenItem item in list.items) {
      final DenizenContainer? container = interactFor(item.text);
      if (container != null) found.add(container);
    }
    return found;
  }

  DenizenContainer? interactFor(String text) {
    String name = javaTrim(text);
    if (_full('[0-9]+ .+', name)) name = javaTrim(name.substring(name.indexOf(' ') + 1));
    final DenizenContainer? container = containers[name.toLowerCase()];
    return container != null && container.type == 'interact' ? container : null;
  }

  // ---- Interact scripts ----

  /// The step triggers a dispatcher routine calls by the player's current step, each with its own behavior trigger.
  static const List<String> _phases = <String>['click', 'enter', 'exit', 'damage'];

  _Interact interact(DenizenContainer container) {
    final List<String> order = <String>[];
    final DenizenNode? steps = container.body.get('steps');
    if (steps is DenizenMapping) {
      for (final DenizenEntry entry in steps.entries) {
        order.add(entry.key);
      }
    }
    int defaultIndex = 0;
    for (int index = 0; index < order.length; index++) {
      if (order[index].contains('*')) {
        defaultIndex = index;
        break;
      }
    }
    final List<String> staged = <String>[];
    if (order.isNotEmpty) staged.add(order[defaultIndex]);
    for (int index = 0; index < order.length; index++) {
      if (index != defaultIndex) staged.add(order[index]);
    }
    final String slugged = slug(container.name);
    final String quest = 'interact-$slugged'.length > 64 ? 'interact-$slugged'.substring(0, 64) : 'interact-$slugged';
    return _Interact(container, slugged, quest, staged, order, defaultIndex);
  }

  void interactDocument(_Interact interact, SplayTreeMap<String, String> documents) {
    final DenizenContainer container = interact.container;
    final DenizenNode? steps = container.body.get('steps');
    if (steps is! DenizenMapping || steps.entries.isEmpty) {
      preserveContainer(container, 'interact script without steps');
      return;
    }
    final _Doc doc = _Doc(false);
    final LinkedHashMap<String, JObject> routines = doc.routines;
    final JArray triggers = JArray();
    final DenizenSequence? assigned = onAssignmentFor(container);
    final int range = radius(container, assigned);
    final SplayTreeMap<String, List<int>> dispatch = SplayTreeMap<String, List<int>>();
    for (final String phase in _phases) {
      dispatch[phase] = <int>[];
    }
    final List<JObject> choiceTriggers = <JObject>[];
    final String prefix = interact.slug.length > 50 ? interact.slug.substring(0, 50) : interact.slug;
    for (final DenizenEntry step in steps.entries) {
      final int stage = interact.stage(step.key)!;
      final int position = interact.order.indexOf(step.key);
      final DenizenNode body = step.value;
      if (body is! DenizenMapping) {
        record(container, step.line, 'event', 'step', step.key, false, 'step is not a list of triggers');
        continue;
      }
      final _Scope scope = _Scope.of(doc, true, container, interact, position, const <String, String>{});
      final List<JObject> clickSteps = <JObject>[];
      bool click = false;
      final JArray options = JArray();
      for (final DenizenEntry trigger in body.entries) {
        final String triggerName = _collapse(trigger.key);
        switch (triggerName) {
          case 'click trigger':
            final DenizenSequence? script = _scriptOf(trigger.value);
            if (script == null) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'trigger without a script list');
              continue;
            }
            if (!enabled(container, 'click', assigned)) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'the click trigger is off on every NPC with this script');
              commands.preserveItems(scope, script.items, 0, 'inside a trigger that is off');
              continue;
            }
            clickSteps.addAll(commands.block(script.items, 0, scope));
            click = true;
            record(container, trigger.line, 'event', triggerName, trigger.key, true, '');
          case 'proximity trigger':
            final DenizenNode phases = trigger.value;
            if (phases is! DenizenMapping) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'trigger without entry or exit');
              continue;
            }
            final bool on = enabled(container, 'proximity', assigned);
            for (final DenizenEntry phase in phases.entries) {
              final String which = phase.key.toLowerCase();
              final DenizenSequence? script = _scriptOf(phase.value);
              final String label = '$triggerName $which';
              if (which != 'entry' && which != 'exit' || script == null) {
                record(container, phase.line, 'event', label, phase.key, false,
                    which == 'move' ? 'no Animus trigger for movement inside the radius' : 'no Animus trigger for this proximity phase');
                if (script != null) commands.preserveItems(scope, script.items, 0, 'inside a proximity phase that is kept');
                continue;
              }
              if (!on) {
                record(container, phase.line, 'event', label, phase.key, false, 'the proximity trigger is off on every NPC with this script');
                commands.preserveItems(scope, script.items, 0, 'inside a trigger that is off');
                continue;
              }
              final String routine = 's$stage-${which == 'entry' ? 'enter' : 'exit'}';
              if (!_reserve(routines, routine)) {
                record(container, phase.line, 'event', label, phase.key, false, 'more than 32 routines in one behavior');
                commands.preserveItems(scope, script.items, 0, 'inside a trigger past the routine limit');
                continue;
              }
              routines[routine] = _sequence(commands.block(script.items, 0, scope));
              dispatch[which == 'entry' ? 'enter' : 'exit']!.add(stage);
              record(container, phase.line, 'event', label, phase.key, true, '');
            }
          case 'chat trigger':
            final DenizenNode chats = trigger.value;
            if (chats is! DenizenMapping) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'trigger without chat entries');
              continue;
            }
            final bool on = enabled(container, 'chat', assigned);
            int index = 0;
            for (final DenizenEntry chat in chats.entries) {
              index++;
              final DenizenSequence? script = _scriptOf(chat.value);
              final DenizenNode chatBody = chat.value;
              final String? phrase = chatBody is DenizenMapping ? chatBody.text('trigger') : null;
              String? reason;
              if (script == null || phrase == null) {
                reason = 'chat entry without trigger and script';
              } else if (!on) {
                reason = 'the chat trigger is off on every NPC with this script';
              } else if (phrase.contains('<') || phrase.toLowerCase().contains('regex:') || phrase.contains('*')) {
                reason = 'a chat pattern or tag cannot become an answer button';
              } else if (options.length >= 8) {
                reason = 'more than 8 chat answers in one step';
              }
              final String text = javaTrim((phrase ?? '').replaceAll('/', '')).replaceAll(_javaSpaces, ' ');
              if (reason == null && (text.isEmpty || text.length > 128)) reason = 'chat answer text is empty or longer than 128 characters';
              final String routine = 's$stage-chat-$index';
              if (reason == null && !_reserve(routines, routine)) reason = 'more than 32 routines in one behavior';
              if (reason == null && triggers.length + choiceTriggers.length + _phases.length >= behaviorMaximumTriggers) reason = 'more than 32 triggers in one behavior';
              if (reason != null) {
                routines.remove(routine);
                record(container, chat.line, 'event', 'chat trigger', chat.key, false, reason);
                if (script != null) commands.preserveItems(scope, script.items, 0, 'inside a chat answer that is kept');
                continue;
              }
              routines[routine] = _sequence(commands.block(script!.items, 0, scope));
              final String choice = 'c$index';
              options.add(JObject()
                ..addString('id', choice)
                ..addString('text', text));
              choiceTriggers.add(JObject()
                ..addString('id', 's$stage-$choice')
                ..addString('event', 'dialogue_choice')
                ..addString('dialogue', '$prefix-s$stage')
                ..addString('choice', choice)
                ..addString('routine', routine));
              record(container, chat.line, 'event', 'chat trigger', chat.key, true, '');
            }
          case 'damage trigger':
            final DenizenSequence? script = _scriptOf(trigger.value);
            if (script == null) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'trigger without a script list');
              continue;
            }
            if (!enabled(container, 'damage', assigned)) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'the damage trigger is off on every NPC with this script');
              commands.preserveItems(scope, script.items, 0, 'inside a trigger that is off');
              continue;
            }
            final String routine = 's$stage-damage';
            if (!_reserve(routines, routine)) {
              record(container, trigger.line, 'event', triggerName, trigger.key, false, 'more than 32 routines in one behavior');
              commands.preserveItems(scope, script.items, 0, 'inside a trigger past the routine limit');
              continue;
            }
            final _Scope hurt = _Scope.of(doc, true, container, interact, position, const <String, String>{'damage': 'damage'});
            routines[routine] = _sequence(commands.block(script.items, 0, hurt));
            dispatch['damage']!.add(stage);
            record(container, trigger.line, 'event', triggerName, trigger.key, true, '');
          default:
            record(container, trigger.line, 'event', triggerName, trigger.key, false, 'no Animus trigger for $triggerName');
            final DenizenSequence? script = _scriptOf(trigger.value);
            if (script != null) commands.preserveItems(scope, script.items, 0, 'inside a trigger that is kept');
        }
      }
      if (options.isNotEmpty) {
        clickSteps.add(actionNode(
            'animus:choices',
            JObject()
              ..addString('id', '$prefix-s$stage')
              ..addString('prompt', 'Choose a reply')
              ..add('options', options)));
        click = true;
      }
      if (click) {
        final String routine = 's$stage-click';
        if (_reserve(routines, routine)) {
          routines[routine] = _sequence(clickSteps);
          dispatch['click']!.add(stage);
        } else {
          record(container, step.line, 'event', 'click trigger', step.key, false, 'more than 32 routines in one behavior');
        }
      }
    }
    final bool single = interact.steps.length == 1;
    for (final String phase in _phases) {
      final List<int> stages = List<int>.of(dispatch[phase]!);
      if (stages.isEmpty) continue;
      final String routine = single ? 's0-$phase' : phase;
      if (!single) {
        if (!_reserve(routines, routine)) {
          issues.add('${container.name}: no room for the $routine step dispatcher; that trigger is not generated');
          continue;
        }
        stages.sort();
        JObject? chain;
        for (int index = stages.length - 1; index >= 0; index--) {
          final JObject arguments = JObject()
            ..addString('name', interact.quest)
            ..addString('scope', 'relationship')
            ..addInt('equals', stages[index]);
          final JObject call = JObject()
            ..addString('type', 'call')
            ..addString('routine', 's${stages[index]}-$phase');
          chain = _build(_Capability('animus:quest-state', arguments), call, chain);
        }
        routines[routine] = chain!;
      }
      final JObject trigger = JObject()..addString('id', phase);
      if (phase == 'click') {
        trigger
          ..addString('event', 'interaction')
          ..addString('routine', routine);
        cooldown(trigger, container, 'click');
        final JElement? existing = trigger.get('cooldownTicks');
        if (doc.globalCooldown >= 0 && (existing == null || existing.asPrimitive.asDouble < doc.globalCooldown)) trigger.addInt('cooldownTicks', doc.globalCooldown);
        if (doc.playerCooldown >= 0) trigger.addInt('playerCooldownTicks', doc.playerCooldown);
      } else if (phase == 'damage') {
        trigger
          ..addString('event', 'damage')
          ..addBool('players', true)
          ..addString('routine', routine);
        cooldown(trigger, container, 'damage');
      } else {
        trigger
          ..addString('event', 'proximity')
          ..addString('phase', phase == 'enter' ? 'enter' : 'leave')
          ..addInt('radius', range)
          ..addString('routine', routine);
        cooldown(trigger, container, 'proximity');
      }
      triggers.add(trigger);
    }
    for (final JObject choice in choiceTriggers) {
      triggers.add(choice);
    }
    otherKeys(container, <String>['type', 'steps', 'debug'], 'interact');
    if (routines.isEmpty) {
      record(container, container.line, 'container', 'interact', container.name, false, 'no step trigger converts');
      return;
    }
    // Dispatchers go first so the behavior's entry is the click dispatcher when there is one.
    final LinkedHashMap<String, JObject> sorted = LinkedHashMap<String, JObject>();
    for (final String first in _phases) {
      if (routines.containsKey(first)) sorted[first] = routines[first]!;
    }
    for (final MapEntry<String, JObject> routine in routines.entries) {
      if (!sorted.containsKey(routine.key)) sorted[routine.key] = routine.value;
    }
    routines
      ..clear()
      ..addAll(sorted);
    document(behaviorId('interact', container), doc, container, triggers, documents);
  }

  /// The on assignment action of the first assignment, by name, that is this script or lists it.
  DenizenSequence? onAssignmentFor(DenizenContainer container) {
    final String name = container.name.toLowerCase();
    for (final DenizenContainer assignment in containers.values) {
      if (assignment.type != 'assignment') continue;
      bool reaches = assignment.name.toLowerCase() == name;
      for (final DenizenContainer listed in interactList(assignment)) {
        if (listed.name.toLowerCase() == name) reaches = true;
      }
      if (!reaches) continue;
      final DenizenNode? actions = assignment.body.get('actions');
      if (actions is! DenizenMapping) continue;
      final DenizenNode? assigned = actions.get('on assignment');
      if (assigned is DenizenSequence) return assigned;
    }
    return null;
  }
}
