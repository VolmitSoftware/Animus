/// Where a tag starts: definitions, flags, items, the player, the NPC and the server.
part of 'denizen_converter.dart';

extension _Tags on _Expressions {
  _Result<_Step> base(DenizenTag tag, _Scope scope, _Pending pending, int depth) {
    final List<DenizenPart> parts = tag.parts;
    final DenizenPart first = parts.first;
    final String base = first.name.toLowerCase();
    final String label = 'tag ${tag.label}';
    if (base.isEmpty && first.parameter != null) return definition(first.parameter!, scope);
    switch (base) {
      case 'player':
        return first.parameter != null ? const _Result<_Step>.fail('tags of another player have no Animus expression') : player(parts, scope, pending);
      case 'npc':
        if (first.parameter != null) return const _Result<_Step>.fail('tags of another NPC have no Animus expression');
        if (scope.server) return _Result<_Step>.fail('$label needs an NPC; server behaviors have none');
        return npc(parts, scope, pending);
      case 'server':
        return server(parts, scope, pending);
      case 'util':
        return util(parts, scope, pending);
      case 'context':
        return context(parts, scope, pending);
      case 'element':
        if (first.parameter == null) return const _Result<_Step>.fail('element without a value');
        final _Result<_Expr> value = this.value(first.parameter!, scope, pending);
        return value.failed ? _Result<_Step>.fail(value.reason!) : _Result<_Step>.ok(_Step(value.value!, 1));
      case 'list':
        if (first.parameter == null) return const _Result<_Step>.ok(_Step(_Expr('[]', 'l'), 1));
        final List<String> items = <String>[];
        for (final String raw in _pipes(first.parameter!)) {
          if (raw.isEmpty) continue;
          final _Result<_Expr> item = value(raw, scope, pending);
          if (item.failed) return _Result<_Step>.fail(item.reason!);
          items.add(item.value!.text);
        }
        return _Result<_Step>.ok(_Step(_Expr('[${items.join(', ')}]', 'l'), 1));
      case 'map':
        if (first.parameter == null) return const _Result<_Step>.fail('an empty map has no expression form');
        final JObject map = JObject();
        for (final String entry in first.parameter!.split(';')) {
          final int equals = entry.indexOf('=');
          if (equals <= 0 || entry.contains('<')) return const _Result<_Step>.fail('map values with tags have no expression form');
          map.add(entry.substring(0, equals), denizenScalar(entry.substring(equals + 1)));
        }
        return hoist(map, scope, pending);
      case 'script':
        return script(parts, scope, pending, depth);
      case 'duration':
        if (first.parameter == null) return const _Result<_Step>.fail('duration without a value');
        final int? ticks = denizenTicks(first.parameter!);
        if (ticks != null) return _Result<_Step>.ok(_Step(_Expr(_literal(_trimmed(ticks / 20.0)).text, 'd'), 1));
        final _Result<_Expr> value = this.value(first.parameter!, scope, pending);
        return value.failed ? _Result<_Step>.fail(value.reason!) : _Result<_Step>.ok(_Step(_Expr('duration_seconds(${value.value!.text})', 'd'), 1));
      case 'item':
        return item(first, scope, pending);
      case 'cuboid':
      case 'ellipsoid':
        final String? area = this.area(base, first, scope, pending);
        return area == null ? _Result<_Step>.fail('no noted $base named ${first.parameter ?? ''}') : _Result<_Step>.ok(_Step(_Expr(area, 'a'), 1));
      case 'proc':
        return procedure(parts, scope, pending);
      case 'entry':
        return entry(parts, scope);
      default:
        return _Result<_Step>.fail('$label has no Animus expression');
    }
  }

  /// `<[name]>`: a loop's own value, or the execution variable `d_<name>`; dots inside walk map keys. A loop value
  /// written `@variable` is that variable, such as the player of a fan-out.
  _Result<_Step> definition(String raw, _Scope scope) {
    if (raw.contains('<')) return const _Result<_Step>.fail('a computed definition name has no Animus expression');
    final List<String> path = raw.split('.');
    final String name = path[0].toLowerCase();
    final String? override = scope.definitions[name];
    final StringBuffer text = StringBuffer();
    if (override != null && override.startsWith('@npc:') && path.length == 1) return _Result<_Step>.ok(_Step(_Expr(override.substring(5), 'e'), 1));
    if (override != null && override.startsWith('@item:') && path.length == 1) return _Result<_Step>.ok(_Step(_Expr(override.substring(6), 'i'), 1));
    if (override != null && override.startsWith('@') && path.length == 1) return _Result<_Step>.ok(_Step(_Expr(override.substring(1), 'a'), 1));
    if (override != null) {
      if (path.length > 1) return _Result<_Step>.fail('definition $name is a loop counter, not a map');
      return _Result<_Step>.ok(_Step(_Expr(override, 'n'), 1));
    }
    final String variable = _definitionVariable(name);
    converter.declare(scope, variable, 'any');
    text.write(variable);
    for (int index = 1; index < path.length; index++) {
      if (!_full('[A-Za-z0-9_]{1,64}', path[index])) return _Result<_Step>.fail('definition key ${path[index]} cannot be read with a dotted name');
      text
        ..write('.')
        ..write(path[index]);
    }
    // An unset definition reads as empty text, which is what its fallback stands in for; one map key falls back as get does.
    final String kind = scope.doc.kinds[name] ?? 'a';
    if (path.length == 1) return _Result<_Step>.ok(_Step(_Expr.orElse(variable, kind == _unconverted ? 'a' : kind, "(same(text($variable), '') ? ", ' : $variable)'), 1));
    if (path.length == 2) return _Result<_Step>.ok(_Step(_Expr.orElse(text.toString(), 'a', 'get($variable, ${_quote(path[1])}, ', ')'), 1));
    return _Result<_Step>.ok(_Step(_Expr(text.toString(), 'a'), 1));
  }

  _Result<_Step> flagRead(String scope, DenizenPart part, int next, _Scope from, _Pending pending) {
    final String? parameter = part.parameter;
    if (parameter == null) return const _Result<_Step>.fail('flag tag without a name');
    final _Result<String> name = flagNameExpression(parameter, from, pending);
    if (name.failed) return _Result<_Step>.fail(name.reason!);
    final String prefix = 'flag(${_quote(scope)}, ${name.value}, ';
    if (part.name.toLowerCase() == 'has_flag') return _Result<_Step>.ok(_Step(_Expr('has_flag(${_quote(scope)}, ${name.value})', 'b'), next));
    return _Result<_Step>.ok(_Step(_Expr.flagRead(prefix), next));
  }

  /// The global flag that holds the flag [raw] of every block: `locations-<name>`.
  _Result<String> locationFlagName(String raw, _Scope scope, _Pending pending) {
    final _Result<String> name = flagNameExpression(raw, scope, pending);
    if (name.failed) return name;
    if (name.value!.startsWith("'")) return _Result<String>.ok(_quote('locations-${name.value!.substring(1, name.value!.length - 1)}'));
    return _Result<String>.ok("('locations-' + ${name.value})");
  }

  /// The blocks a location flag is set on, as a map: the global flag [name], or an empty map hoisted before the command
  /// when it is unset.
  String locationBlocks(String name, _Scope scope, _Pending pending) {
    final String empty = constant(JObject(), scope, pending);
    return "(has_flag('global', $name) ? flag('global', $name, 0) : $empty)";
  }

  /// `<item[material]>` or `<item[material[quantity=3]]>`: an item map hoisted as a constant, or built as the command runs
  /// when the material is computed. Item scripts and other properties have no value form.
  _Result<_Step> item(DenizenPart first, _Scope scope, _Pending pending) {
    final String? raw = first.parameter;
    if (raw == null) return const _Result<_Step>.fail('item without a material');
    if (raw.contains('<')) {
      final _Result<_Expr> named = value(raw, scope, pending);
      if (named.failed) return _Result<_Step>.fail(named.reason!);
      final String constant = this.constant(JObject()..addInt('amount', 1), scope, pending);
      return _Result<_Step>.ok(_Step(_Expr("put($constant, 'item', ${_material(_textual(named.value!))})", 'i'), 1));
    }
    final RegExpMatch? written = RegExp(r'^(?:minecraft:)?([a-z0-9_]{1,64})(?:\[(.*)])?$').firstMatch(raw.toLowerCase());
    if (written == null) return _Result<_Step>.fail('item $raw is not a material');
    if (converter.containers.containsKey(written.group(1))) return const _Result<_Step>.fail('item scripts have no value form in Animus');
    final JObject item = JObject()
      ..addString('item', 'minecraft:${written.group(1)}')
      ..addInt('amount', 1);
    if (written.group(2) != null) {
      for (final String property in written.group(2)!.split(';')) {
        final int equals = property.indexOf('=');
        final String key = equals < 0 ? property : property.substring(0, equals);
        if (key != 'quantity' || !_full('[0-9]{1,4}', property.substring(equals + 1))) return _Result<_Step>.fail('item property $key has no Animus equivalent');
        final int amount = int.parse(property.substring(equals + 1));
        if (amount < 1 || amount > 6400) return const _Result<_Step>.fail('quantity must be from 1 to 6400');
        item.addInt('amount', amount);
      }
    }
    return _Result<_Step>.ok(_Step(_Expr(constant(item, scope, pending), 'i'), 1));
  }

  /// `<cuboid[name]>` or `<ellipsoid[name]>`: the noted area as a constant map of its world, shape and six bounds, which
  /// `within` tests. Null when no area of that shape has the name.
  String? area(String shape, DenizenPart first, _Scope scope, _Pending pending) {
    if (first.parameter == null) return null;
    final _Note? note = converter.notes[first.parameter!.toLowerCase()];
    if (note == null || note.cuboid != (shape == 'cuboid')) return null;
    final JArray bounds = JArray();
    for (final double value in note.bounds) {
      bounds.add(value == value.roundToDouble() && value.abs() < 1e15 ? JInt.of(value.toInt()) : JDouble(value));
    }
    return constant(
        JObject()
          ..addString('world', note.world)
          ..addString('shape', shape)
          ..add('bounds', bounds),
        scope,
        pending);
  }

  /// `<player.cursor_on[range]>`: the block the player looks at, found before the command with `animus:ray-trace`, as a
  /// location that is unset when the player looks at no block.
  _Result<_Step> cursor(DenizenPart part, _Scope scope, _Pending pending) {
    final JObject arguments = JObject();
    final String? range = part.parameter;
    if (range != null) {
      if (!_full(r'[0-9]{1,3}(?:\.[0-9]{1,4})?', range) || double.parse(range) < 1 || double.parse(range) > 128) {
        return const _Result<_Step>.fail('cursor_on takes a written range of 1 to 128 blocks');
      }
      arguments.addDouble('range', double.parse(range));
    }
    final String result = converter.temporary(scope);
    pending.steps.add(JObject()
      ..addString('type', 'action')
      ..addString('capability', 'animus:ray-trace')
      ..add('arguments', arguments)
      ..addString('result', result));
    final String location = "get($result, 'location', '')";
    return _Result<_Step>.ok(_Step(_Expr.guarded(location, 'L', '(len($location) > 0)'), 2));
  }

  /// A constant map set into a temporary before the command; the temporary's name.
  String constant(JObject map, _Scope scope, _Pending pending) => hoist(map, scope, pending).value!.expr.text;

  /// `inventory.list_contents`: the items of the player's, or the held player's, inventory, read before the command.
  _Result<_Step> inventory(String? player, int next, _Scope scope, _Pending pending) {
    final String result = converter.temporary(scope);
    final JObject read = JObject()
      ..addString('type', 'action')
      ..addString('capability', 'animus:read-inventory');
    final JObject arguments = JObject();
    if (player != null) {
      arguments.add('player', JNull.instance);
      read.add('arguments', arguments);
      read.add('expressions', JObject()..addString('/player', "get(players($player), 0, '')"));
    } else {
      read.add('arguments', arguments);
    }
    read.addString('result', result);
    pending.steps.add(read);
    return _Result<_Step>.ok(_Step(_Expr("get($result, 'items', [])", 'I'), next));
  }

  /// A value as one item map for `stack`: an item as it is, any other value read as the command runs, a map kept and
  /// anything else taken as a material name.
  String stack(_Expr value, _Scope scope, _Pending pending) {
    if (value.kind == 'i') return value.text;
    final String empty = constant(JObject(), scope, pending);
    return "(same(type_of(${value.text}), 'map') ? ${value.text} : put($empty, 'item', ${_material('text(${value.text})')}))";
  }

  /// When a flag expires, as a time in epoch milliseconds that is set only while the flag has an expiry.
  _Result<_Step> expiryRead(String prefix, DenizenPart part, int next, _Scope from, _Pending pending) {
    final String? parameter = part.parameter;
    if (parameter == null) return const _Result<_Step>.fail('flag_expiration without a name');
    final _Result<String> name = flagNameExpression(parameter, from, pending);
    if (name.failed) return _Result<_Step>.fail(name.reason!);
    final String read = '$prefix${name.value})';
    return _Result<_Step>.ok(_Step(_Expr.guarded(read, 't', '$read > 0'), next));
  }

  /// A flag name as an expression: a literal Animus flag name, or written text joined with tags such as
  /// `npc_done_<npc.id>`, whose written parts are mapped as literal names are.
  _Result<String> flagNameExpression(String raw, _Scope scope, _Pending pending) {
    if (!raw.contains('<')) {
      final String? name = _flagName(raw);
      return name == null ? _Result<String>.fail('flag name $raw cannot be an Animus flag name') : _Result<String>.ok(_quote(name));
    }
    final StringBuffer mapped = StringBuffer();
    for (final DenizenSegment segment in denizenSegments(raw)) {
      if (segment.tag) {
        mapped.write('<${segment.text}>');
        continue;
      }
      final String lowered = segment.text.toLowerCase();
      if (!_full('[a-z0-9_.]*', lowered)) return _Result<String>.fail('flag name $raw cannot be an Animus flag name');
      mapped.write(lowered.replaceAll('.', '-'));
    }
    final _Result<_Expr> name = value(mapped.toString(), scope, pending);
    // Flag names ignore case and their dots name sub-flags, which Animus writes with dashes, as the import does.
    return name.failed ? _Result<String>.fail(name.reason!) : _Result<String>.ok("replace(lower(${_textual(name.value!)}), '.', '-')");
  }

  _Result<_Step> player(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    if (parts.length == 1) return const _Result<_Step>.ok(_Step(_Expr('player.uuid', 's'), 1));
    final DenizenPart part = parts[1];
    final String attribute = part.name.toLowerCase();
    if (attribute == 'flag' || attribute == 'has_flag') return flagRead('player', part, 2, scope, pending);
    if (attribute == 'has_permission') return const _Result<_Step>.fail('has_permission works only as an if condition');
    if (attribute == 'flag_expiration') return expiryRead("flag_expiry('player', ", part, 2, scope, pending);
    // A run has a player when a player started it; a command run from the console has none.
    if (attribute == 'exists' && part.parameter == null) return _fact('has_player()', 'b', 2);
    if (attribute == 'cursor_on') return cursor(part, scope, pending);
    if (part.parameter != null) return _Result<_Step>.fail('tag player.$attribute has no Animus expression');
    final String? next = _attributeName(parts, 2);
    switch (attribute) {
      case 'name':
        return _fact('player.name', 's', 2);
      case 'uuid':
        return _fact('player.uuid', 's', 2);
      case 'health':
        return _fact('player.health', 'n', 2);
      case 'health_max':
      case 'max_health':
        return _fact('player.max_health', 'n', 2);
      case 'food_level':
        return _fact('player.food', 'n', 2);
      case 'xp_level':
      case 'level':
        return _fact('player.level', 'n', 2);
      case 'gamemode':
        return _fact('player.gamemode', 's', 2);
      case 'is_op':
        return _fact('player.op', 'b', 2);
      case 'is_sneaking':
        return _fact(scope.context.containsKey('sneaking') ? 'context.sneaking' : 'player.sneaking', 'b', 2);
      case 'target':
        // On a drop or swap-hands trigger, the player's target is the NPC the key was pressed at.
        if (!scope.context.containsKey(_denizenTarget)) return const _Result<_Step>.fail('tag player.target has no Animus expression');
        if (next == 'is_npc') return _fact('true', 'b', 3);
        final _Result<_Step> npc = this.npc(parts.sublist(1), scope, pending);
        return npc.failed ? npc : _Result<_Step>.ok(_Step(npc.value!.expr, npc.value!.next + 1));
      case 'is_flying':
        return _fact('player.flying', 'b', 2);
      case 'is_online':
        return _fact('player.online', 'b', 2);
      case 'world':
        return _fact('player.world', 's', next == 'name' ? 3 : 2);
      case 'location':
        return _locationFact('player', parts, next);
      case 'inventory':
        return next == 'list_contents' ? inventory(null, 3, scope, pending) : const _Result<_Step>.fail('tag player.inventory has no Animus expression');
      case 'item_in_hand':
        if (next == 'quantity') return _fact('player.item_in_hand_amount', 'n', 3);
        if (next == 'material') return _fact('player.item_in_hand', 's', _attributeName(parts, 3) == 'name' ? 4 : 3);
        return _fact('player.item_in_hand', 's', 2);
      default:
        return _Result<_Step>.fail('tag player.$attribute has no Animus expression');
    }
  }

  _Result<_Step> npc(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    if (parts.length == 1) return const _Result<_Step>.ok(_Step(_Expr('npc.uuid', 's'), 1));
    final DenizenPart part = parts[1];
    final String attribute = part.name.toLowerCase();
    if (attribute == 'flag' || attribute == 'has_flag') return flagRead('npc', part, 2, scope, pending);
    if (attribute == 'flag_expiration') return expiryRead("flag_expiry('npc', ", part, 2, scope, pending);
    if (part.parameter != null) return _Result<_Step>.fail('tag npc.$attribute has no Animus expression');
    final String? next = _attributeName(parts, 2);
    return switch (attribute) {
      'name' => _fact('npc.name', 's', 2),
      'id' => _fact('npc.citizens_id', 'a', 2),
      'uuid' => _fact('npc.uuid', 's', 2),
      'is_spawned' => _fact('npc.spawned', 'b', 2),
      'health' => _fact('npc.health', 'n', 2),
      'world' => _fact('npc.world', 's', next == 'name' ? 3 : 2),
      'location' => _locationFact('npc', parts, next),
      _ => _Result<_Step>.fail('tag npc.$attribute has no Animus expression'),
    };
  }

  _Result<_Step> server(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    if (parts.length == 1) return const _Result<_Step>.fail('tag server has no Animus expression');
    final DenizenPart part = parts[1];
    final String attribute = part.name.toLowerCase();
    if (attribute == 'flag' || attribute == 'has_flag') return flagRead('global', part, 2, scope, pending);
    if (attribute == 'flag_expiration') return expiryRead("flag_expiry('global', ", part, 2, scope, pending);
    if (attribute == 'match_player' && part.parameter != null) {
      final _Result<_Expr> name = value(part.parameter!, scope, pending);
      if (name.failed) return _Result<_Step>.fail(name.reason!);
      final String found = 'player_named(${_textual(name.value!)})';
      // No player of that name is no value, which a fallback stands in for.
      return _Result<_Step>.ok(_Step(_Expr.guarded(found, 'a', '(len($found) > 0)'), 2));
    }
    final String? next = _attributeName(parts, 2);
    return switch (attribute) {
      'online_players' => next == 'size' || next == 'count'
          ? _fact('server.online_players', 'n', 3)
          : _fact('server.players', 'l', 2),
      'npcs' => _fact('npcs()', 'N', 2),
      'spawned_npcs' => filtered(const _Expr('npcs()', 'N'), (String npc) => "get(npc_info($npc), 'spawned', false)", 2, scope, pending),
      'npcs_flagged' || 'online_players_flagged' => flaggedList(part, attribute, scope, pending),
      'npcs_assigned' => assignedList(part, scope, pending),
      'max_players' => _fact('server.max_players', 'n', 2),
      'current_time_millis' => _fact('server.time_millis', 'n', 2),
      'current_tick' => _fact('server.tick', 'n', 2),
      _ => _Result<_Step>.fail('tag server.$attribute has no Animus expression'),
    };
  }

  _Result<_Step> flaggedList(DenizenPart part, String attribute, _Scope scope, _Pending pending) {
    if (part.parameter == null) return _Result<_Step>.fail('tag server.$attribute needs a flag name');
    final _Result<String> flag = flagNameExpression(part.parameter!, scope, pending);
    if (flag.failed) return _Result<_Step>.fail(flag.reason!);
    final bool npcs = attribute == 'npcs_flagged';
    return filtered(npcs ? const _Expr('npcs()', 'N') : const _Expr('server.players', 'l'), (String item) => '${npcs ? 'npc_has_flag(' : 'player_has_flag('}$item, ${flag.value})', 2, scope, pending);
  }

  _Result<_Step> assignedList(DenizenPart part, _Scope scope, _Pending pending) {
    if (part.parameter == null || part.parameter!.contains('<')) return const _Result<_Step>.fail('tag server.npcs_assigned needs a literal assignment name');
    final List<String>? behaviors = converter.assignmentBehaviors(part.parameter!);
    if (behaviors == null) return _Result<_Step>.fail('no assignment script named ${part.parameter}');
    return filtered(const _Expr('npcs()', 'N'), (String npc) {
      final List<String> tests = <String>[for (final String behavior in behaviors) "contains(get(npc_info($npc), 'behaviors', []), ${_quote(behavior)})"];
      return tests.length == 1 ? tests.first : '(${tests.join(' || ')})';
    }, 2, scope, pending);
  }
}
