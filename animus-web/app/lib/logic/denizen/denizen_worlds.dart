/// World and command scripts, and the flags of all scripts.
part of 'denizen_converter.dart';

extension _Worlds on _Converter {
  // ---- Server behaviors ----

  /// A world script: one server behavior whose routines are its events, each run by the matching server trigger, and
  /// one NPC behavior, bound to every NPC, for its NPC click and hit events. A cancellable event whose top level cancels it
  /// after plain guards and rate limits gets a condition made of those guards: `consume` on an NPC click, `cancel` on a
  /// server event.
  void world(DenizenContainer container, SplayTreeMap<String, String> documents) {
    final DenizenNode? events = container.body.get('events');
    final _Doc server = _Doc(true);
    final _Doc clicks = _Doc(false);
    final JArray serverTriggers = JArray();
    final JArray clickTriggers = JArray();
    if (events is DenizenMapping) {
      for (final DenizenEntry entry in events.entries) {
        final String key = _collapse(entry.key);
        final String label = 'world $key';
        final _Scope kept = _Scope.of(server, true, container, null, -1, const <String, String>{});
        final DenizenNode sequence = entry.value;
        if (sequence is! DenizenSequence) {
          record(container, entry.line, 'event', label, entry.key, false, 'event without a script list');
          preserveNode(kept, entry.value, 'inside a world event that is kept');
          continue;
        }
        final _Mapped mapped = _denizenEvent(key, notes, _mentions(sequence, '<context.entity.is_npc'), _mentions(sequence, '<player.target.is_npc'));
        String? reason = mapped.reason;
        final _Doc doc = mapped.npc ? clicks : server;
        final JArray triggers = mapped.npc ? clickTriggers : serverTriggers;
        String base = 'on-${_eventPhrase(key).replaceAll(RegExp('[^a-z0-9_-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}';
        if (base.length > 60) base = base.substring(0, 60);
        String routine = base;
        for (int suffix = 2; doc.routines.containsKey(routine); suffix++) {
          routine = '$base-$suffix';
        }
        if (reason == null && triggers.length >= behaviorMaximumTriggers) reason = 'more than 32 triggers in one behavior';
        if (reason == null && !_reserve(doc.routines, routine)) reason = 'more than 32 routines in one behavior';
        if (reason != null) {
          record(container, entry.line, 'event', label, entry.key, false, reason);
          commands.preserveItems(kept, sequence.items, 0, 'inside a world event that is kept');
          continue;
        }
        record(container, entry.line, 'event', label, entry.key, true, '');
        final _Scope scope = _Scope.of(doc, true, container, null, -1, mapped.context);
        scope.cancellable = mapped.cancellable;
        final _Consume? consume = mapped.cancellable ? commands.consume(sequence.items, mapped.guards, scope) : null;
        scope.cancel = consume?.item;
        JObject body = _sequence(commands.block(sequence.items, 0, scope));
        for (int index = mapped.guards.length - 1; index >= 0; index--) {
          body = _build(mapped.guards[index], body, null);
        }
        doc.routines[routine] = body;
        final JObject trigger = JObject()..addString('id', routine);
        for (final MapEntry<String, JElement> field in mapped.trigger!.entries) {
          trigger.add(field.key, field.value);
        }
        // A click event that leaves non-sneaking clicks at a plain guard takes sneaking clicks only, so it needs the sneak action.
        final JElement? action = trigger.get('action');
        if (mapped.npc && action != null && (action.asPrimitive.asString == 'interact' || action.asPrimitive.asString == 'attack') && _sneakingOnly(sequence)) {
          trigger.addString('action', 'sneak_${action.asPrimitive.asString}');
        }
        if (consume != null) trigger.addString(mapped.npc ? 'consume' : 'cancel', consume.condition);
        // A drop or swap an NPC trigger matches is consumed unless the trigger says otherwise; Denizen let it happen.
        if (consume == null && mapped.context.containsKey(_denizenTarget)) trigger.addString('consume', 'false');
        trigger.addString('routine', routine);
        triggers.add(trigger);
      }
    } else {
      record(container, container.line, 'container', 'world', container.name, false, 'world script without events');
    }
    otherKeys(container, <String>['type', 'events', 'debug', 'enabled'], 'world');
    if (server.routines.isNotEmpty) document(behaviorId('world', container), server, container, serverTriggers, documents);
    if (clicks.routines.isNotEmpty && document(behaviorId('world-npc', container), clicks, container, clickTriggers, documents)) {
      clickBehaviors.add(behaviorId('world-npc', container));
    }
  }

  /// Whether a command line, or one inside it, contains [text], ignoring case.
  /// The event's leading plain guards (`if ...: - stop`) include one that stops when the player is not sneaking.
  static bool _sneakingOnly(DenizenSequence sequence) {
    for (final DenizenItem item in sequence.items) {
      final DenizenSequence? children = item.children;
      if (denizenCommand(item.text).name != 'if' || children == null || children.items.length != 1 || denizenCommand(children.items.first.text).name != 'stop') return false;
      final String condition = item.text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
      if (condition == 'if!<player.is_sneaking>:' || condition == 'if!<player.is_sneaking>') return true;
    }
    return false;
  }

  static bool _mentions(DenizenSequence sequence, String text) {
    for (final DenizenItem item in sequence.items) {
      if (item.text.toLowerCase().contains(text)) return true;
      final DenizenSequence? children = item.children;
      if (children != null && _mentions(children, text)) return true;
    }
    return false;
  }

  /// Literal `note <cuboid> as:name` lines name areas as notables.yml does; notables.yml wins on a clash.
  void collectNotes(DenizenNode node) {
    if (node is DenizenMapping) {
      for (final DenizenEntry entry in node.entries) {
        collectNotes(entry.value);
      }
    } else if (node is DenizenSequence) {
      for (final DenizenItem item in node.items) {
        final DenizenSequence? children = item.children;
        if (children != null) collectNotes(children);
        final _Note? note = _noteOf(denizenCommand(item.text));
        if (note != null) notes.putIfAbsent(note.name, () => note);
      }
    }
  }

  /// The flag name a `ratelimit` line keeps its per-player window in.
  String ratelimitFlag(DenizenContainer container, int line) {
    final String suffix = '-$line';
    final String base = 'ratelimit-${slug(container.name)}';
    return (base.length + suffix.length > 64 ? base.substring(0, 64 - suffix.length) : base) + suffix;
  }

  /// The literal values scripts give the flag [name] of [scope] (`npc`, `player` or `global`) with
  /// `flag <target> name:value`, and the values Citizens NPCs already hold, lowercased.
  SplayTreeSet<String> flagValues(String scope, String name) {
    SplayTreeMap<String, SplayTreeSet<String>>? values = _flagValues;
    if (values == null) {
      values = SplayTreeMap<String, SplayTreeSet<String>>();
      _flagValues = values;
      for (final DenizenContainer container in containers.values) {
        collectFlags(container.body, values);
      }
      for (final _Npc npc in npcs) {
        for (final MapEntry<String, String> flag in npc.flags.entries) {
          final String? flagged = _flagName(flag.key);
          if (flagged != null && !flag.value.contains('<')) {
            values.putIfAbsent('npc:$flagged', SplayTreeSet<String>.new).add(javaTrim(flag.value).toLowerCase());
          }
        }
      }
    }
    return values['$scope:$name'] ?? SplayTreeSet<String>();
  }

  void collectFlags(DenizenNode node, SplayTreeMap<String, SplayTreeSet<String>> values) {
    if (node is DenizenMapping) {
      for (final DenizenEntry entry in node.entries) {
        collectFlags(entry.value, values);
      }
    } else if (node is DenizenSequence) {
      for (final DenizenItem item in node.items) {
        if (item.children != null) collectFlags(item.children!, values);
        final DenizenCommand command = denizenCommand(item.text);
        if (command.name != 'flag' || command.args.length < 2 || command.args.first.prefix.isNotEmpty) continue;
        final String target = command.args.first.value.toLowerCase().replaceAll('<', '').replaceAll('>', '');
        if (!<String>['player', 'npc', 'server'].contains(target)) continue;
        final String raw = _raw(command.args[1]);
        final int colon = raw.indexOf(':');
        if (colon < 0) continue;
        final String? flagged = _flagName(raw.substring(0, colon));
        final String value = javaTrim(raw.substring(colon + 1)).toLowerCase();
        if (flagged == null || !_full('[a-z0-9_]{1,64}', value)) continue;
        values.putIfAbsent('${_scopeOf(target)}:$flagged', SplayTreeSet<String>.new).add(value);
      }
    }
  }

  /// A command script: a server behavior with a `command` trigger whose run reads `context.args`.
  void commandContainer(DenizenContainer container, SplayTreeMap<String, String> documents) {
    final DenizenNode? script = container.body.get('script');
    final String? written = container.body.text('name');
    final String? name = written == null ? null : javaTrim(written).toLowerCase();
    if (script is! DenizenSequence) {
      preserveContainer(container, 'command script without a script list');
      return;
    }
    if (name == null || !_full('[a-z0-9_-]{1,32}', name)) {
      preserveContainer(container, 'command name ${name ?? '(none)'} is not 1-32 lowercase letters, digits, _ or -');
      return;
    }
    final JObject trigger = JObject()
      ..addString('id', 'command')
      ..addString('event', 'command')
      ..addString('name', name);
    final DenizenNode? aliases = container.body.get('aliases');
    if (aliases != null) {
      final JArray list = JArray();
      final List<String> names = <String>[];
      if (aliases is DenizenSequence) {
        for (final DenizenItem item in aliases.items) {
          names.add(item.text);
        }
      } else if (aliases is DenizenScalar) {
        names.addAll(aliases.text.split('|'));
      }
      for (final String alias in names) {
        final String lowered = javaTrim(alias).toLowerCase();
        if (!_full('[a-z0-9_-]{1,32}', lowered) || list.length >= 8) {
          issues.add('${container.file}:${aliases.line}: command alias $alias is not used; Animus takes up to 8 lowercase aliases');
        } else {
          list.addString(lowered);
        }
      }
      if (list.isNotEmpty) trigger.add('aliases', list);
    }
    final _Doc doc = _Doc(true);
    for (final String field in <String>['permission', 'description', 'usage']) {
      final String? value = container.body.text(field);
      final DenizenNode? node = container.body.get(field);
      // A permission the trigger cannot carry would open the command to everyone, so the command is held instead.
      if (field == 'permission' && node != null && (value == null || javaIsBlank(value) || value.length > 256)) {
        issues.add('${container.file}:${node.line}: command permission is not 1-256 characters of text; the command is held until it is fixed');
        record(container, node.line, 'event', field, field, false, 'command permission is not 1-256 characters of text');
        doc.held.add('${container.file}:${node.line}');
        continue;
      }
      if (value == null || javaIsBlank(value)) continue;
      if (value.length > 256) {
        issues.add('${container.file}:${container.line}: command $field is longer than 256 characters and is not used');
        continue;
      }
      trigger.addString(field, javaTrim(value));
    }
    trigger.addString('routine', 'main');
    doc.routines['main'] = JObject();
    final _Scope scope = _Scope.of(doc, true, container, null, -1, _commandContext());
    doc.routines['main'] = _sequence(commands.block(script.items, 0, scope));
    otherKeys(container, <String>['type', 'name', 'script', 'aliases', 'permission', 'description', 'usage', 'debug'], 'command');
    document(behaviorId('command', container), doc, container, JArray()..add(trigger), documents);
  }
}
