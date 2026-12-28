/// What a tag reads from the context, a data script or a procedure.
part of 'denizen_converter.dart';

extension _Data on _Expressions {
  _Result<_Step> util(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    final String? first = _attributeName(parts, 1);
    if (parts.length < 2) return const _Result<_Step>.fail('tag util has no Animus expression');
    final String attribute = parts[1].name.toLowerCase();
    if (attribute == 'random' && parts.length >= 3) {
      final DenizenPart kind = parts[2];
      final String which = kind.name.toLowerCase();
      if ((which == 'int' || which == 'decimal') && kind.parameter != null) {
        if (parts.length < 4 || parts[3].name.toLowerCase() != 'to' || parts[3].parameter == null) {
          return _Result<_Step>.fail('util.random.$which needs [min].to[max]');
        }
        final _Result<_Expr> low = value(kind.parameter!, scope, pending);
        if (low.failed) return _Result<_Step>.fail(low.reason!);
        final _Result<_Expr> high = value(parts[3].parameter!, scope, pending);
        if (high.failed) return _Result<_Step>.fail(high.reason!);
        if (which == 'int') return _Result<_Step>.ok(_Step(_Expr('random(${_numeric(low.value!)}, ${_numeric(high.value!)})', 'n'), 4));
        return _Result<_Step>.ok(_Step(
            _Expr('(${_numeric(low.value!)} + random_decimal() * (${_numeric(high.value!)} - ${_numeric(low.value!)}))', 'n'), 4));
      }
      if (which == 'decimal' && kind.parameter == null) return _fact('random_decimal()', 'n', 3);
      if (which == 'boolean') return _fact('chance(50)', 'b', 3);
      return _Result<_Step>.fail('tag util.random.$which has no Animus expression');
    }
    if (attribute == 'random_chance' && parts[1].parameter != null) {
      final _Result<_Expr> percent = value(parts[1].parameter!, scope, pending);
      if (percent.failed) return _Result<_Step>.fail(percent.reason!);
      return _Result<_Step>.ok(_Step(_Expr('chance(${_numeric(percent.value!)})', 'b'), 2));
    }
    if (first != null) {
      switch (first) {
        case 'random_decimal':
          return _fact('random_decimal()', 'n', 2);
        case 'time_now':
          return _fact('now()', 't', 2);
        case 'random_boolean':
          return _fact('chance(50)', 'b', 2);
        case 'current_time_millis':
          return _fact('server.time_millis', 'n', 2);
        case 'pi':
          return _fact('3.141592653589793', 'n', 2);
        default:
          break;
      }
    }
    return _Result<_Step>.fail('tag util.$attribute has no Animus expression');
  }

  _Result<_Step> context(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    if (parts.length < 2 || parts[1].parameter != null) return const _Result<_Step>.fail('tag context has no Animus expression');
    final String key = parts[1].name.toLowerCase();
    final String? mapped = scope.context[key];
    if (mapped == null) return _Result<_Step>.fail('context.$key is not passed by the Animus trigger for this event');
    // The clicked or hit entity of an NPC event is always the NPC, and Denizen writes the hand as mainhand or offhand.
    if (mapped == 'npc') {
      if (_attributeName(parts, 2) == 'is_npc') return _fact('true', 'b', 3);
      final _Result<_Step> npc = this.npc(parts.sublist(1), scope, pending);
      return npc.failed ? npc : _Result<_Step>.ok(_Step(npc.value!.expr, npc.value!.next + 1));
    }
    if (key == 'hand' && mapped == 'hand') return _fact("replace(context.hand, '_', '')", 's', 2);
    final String? attribute = _attributeName(parts, 2);
    // The shooter of a projectile that hit an NPC: its UUID, type key and name, empty for a dispenser's shot.
    if (mapped == _denizenShooter) {
      if (attribute == null) return _fact('context.entity', 's', 2);
      return switch (attribute) {
        'uuid' => _fact('context.entity', 's', 3),
        'is_npc' => _fact('false', 'b', 3),
        'is_player' => _fact("same(context.entity_type, 'minecraft:player')", 'b', 3),
        'entity_type' => _fact("replace(context.entity_type, 'minecraft:', '')", 's', 3),
        'name' => _fact("(same(context.entity_name, '') ? replace(context.entity_type, 'minecraft:', '') : context.entity_name)", 's', 3),
        _ => _Result<_Step>.fail('tag attribute $attribute of context.$key has no Animus expression'),
      };
    }
    // A world event passes keys and coordinates rather than Denizen objects; the common attributes read those.
    switch (mapped) {
      case 'inventory_type':
        if (attribute == 'inventory_type') return _fact('upper(context.inventory_type)', 's', 3);
        // Opening and closing pass what the inventory holds and the block that holds it.
        if (scope.context.containsKey(_inventoryContents) && attribute == 'list_contents') return _fact('context.inventory_items', 'I', 3);
        if (scope.context.containsKey(_inventoryContents) && attribute == 'location') return _fact('context.inventory_location', 'L', 3);
        return const _Result<_Step>.fail('context.inventory is an inventory; Animus passes its type, and on opening and closing its contents and location');
      case 'location':
        if (attribute == null || attribute == 'distance') {
          return const _Result<_Step>.ok(_Step(_Expr.orElse('context.location', 'L', "(same(text(context.location), '') ? ", ' : context.location)'), 2));
        }
        return switch (attribute) {
          'x' || 'y' || 'z' || 'block_x' || 'block_y' || 'block_z' => _fact('context.${attribute.substring(attribute.length - 1)}', 'n', 3),
          'world' => _fact('context.world', 's', _attributeName(parts, 3) == 'name' ? 4 : 3),
          // Every event that passes a location is a block or projectile hit event, which passes the block too.
          'material' => _fact("replace(context.block, 'minecraft:', '')", 's', _attributeName(parts, 3) == 'name' ? 4 : 3),
          _ => _Result<_Step>.fail('tag attribute $attribute of context.location has no Animus expression'),
        };
      case 'item':
      case 'block':
      case 'damager':
      case 'bow':
        if (attribute == 'material' || attribute == 'name' || attribute == 'entity_type') {
          return _fact("replace(context.$mapped, 'minecraft:', '')", 's', attribute == 'material' && _attributeName(parts, 3) == 'name' ? 4 : 3);
        }
        return _fact('context.$mapped', 's', 2);
      case 'entity':
      case 'projectile':
      case 'shooter':
        if (attribute == null) return _fact('context.$mapped', 's', 2);
        return switch (attribute) {
          'is_npc' => _fact('false', 'b', 3),
          'is_player' => _fact("same(context.$mapped, 'minecraft:player')", 'b', 3),
          'uuid' => _fact('context.${mapped}_uuid', 's', 3),
          'entity_type' || 'name' => _fact("replace(context.$mapped, 'minecraft:', '')", 's', 3),
          _ => _Result<_Step>.fail('tag attribute $attribute of context.$key has no Animus expression'),
        };
      case 'slot':
        return _fact('(context.slot + 1)', 'n', 2);
      case 'click':
        return _fact(key == 'click_type' ? "(upper(context.click) + '_CLICK_BLOCK')" : 'upper(context.click)', 's', 2);
      default:
        break;
    }
    int next = 2;
    if ((key == 'origin_world' || key == 'destination_world') && attribute == 'name') next = 3;
    final String kind = _contextKinds[mapped] ?? 's';
    // An event value that is empty text stands for one the event did not have, which a fallback stands in for.
    return _Result<_Step>.ok(_Step(_Expr.orElse('context.$mapped', kind[0], "(same(text(context.$mapped), '') ? ", ' : context.$mapped)'), next));
  }

  // ---- Data scripts ----

  /// The data node a `<script[name].data_key[path]>` tag reads, if it is one.
  DenizenNode? dataNode(DenizenTag tag, _Scope scope) {
    final List<DenizenPart> parts = tag.parts;
    if (tag.base.toLowerCase() != 'script' || parts.length != 2 || tag.fallback != null) return null;
    DenizenContainer? target = scope.container;
    if (parts.first.parameter != null) {
      target = converter.containers[parts.first.parameter!.toLowerCase()];
      if (target == null) return null;
    }
    if (!<String>['data_key', 'yaml_key'].contains(parts[1].name.toLowerCase()) || parts[1].parameter == null) return null;
    DenizenNode node = target.body;
    for (final String key in parts[1].parameter!.split('.')) {
      if (node is! DenizenMapping) return null;
      final DenizenNode? child = node.get(key.toLowerCase());
      if (child == null) return null;
      node = child;
    }
    return node;
  }

  /// `<script[name].data_key[path.<[key]>]>`: the map the written path names, hoisted once as a constant with its keys
  /// lowercased, read at the computed last key ignoring case. Null when the key is not computed or the map has tags.
  _Result<_Step>? computedDataKey(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    if (parts.length < 2 || !const <String>['data_key', 'yaml_key'].contains(parts[1].name.toLowerCase()) || parts[1].parameter == null) return null;
    final String path = parts[1].parameter!;
    if (!path.contains('<')) return null;
    DenizenContainer? target = scope.container;
    if (parts.first.parameter != null) {
      target = converter.containers[parts.first.parameter!.toLowerCase()];
      if (target == null) return null;
    }
    int dot = -1;
    int depth = 0;
    for (int index = 0; index < path.length; index++) {
      final String at = path[index];
      if (at == '<') {
        depth++;
      } else if (at == '>' && depth > 0) {
        depth--;
      } else if (at == '.' && depth == 0) {
        dot = index;
      }
    }
    final String written = dot < 0 ? '' : path.substring(0, dot);
    final String key = path.substring(dot + 1);
    if (written.contains('<')) return null;
    DenizenNode node = target.body;
    if (written.isNotEmpty) {
      for (final String part in written.split('.')) {
        if (node is! DenizenMapping) return null;
        final DenizenNode? child = node.get(part.toLowerCase());
        if (child == null) return null;
        node = child;
      }
    }
    if (node is! DenizenMapping) return null;
    final JObject map = JObject();
    for (final DenizenEntry entry in node.entries) {
      if (written.isEmpty && entry.key.toLowerCase() == 'type') continue;
      final JElement? value = _data(entry.value, 1);
      if (value == null) return null;
      map.add(entry.key.toLowerCase(), value);
    }
    if (map.isEmpty) return null;
    final _Result<_Expr> computed = value(key, scope, pending);
    if (computed.failed) return _Result<_Step>.fail(computed.reason!);
    final _Result<_Step> hoisted = hoist(map, scope, pending);
    if (hoisted.failed) return hoisted;
    final String read = 'lower(${_textual(computed.value!)})';
    final String table = hoisted.value!.expr.text;
    return _Result<_Step>.ok(_Step(_Expr.orElse('get($table, $read)', 'a', 'get($table, $read, ', ')'), 2));
  }

  _Result<_Step> script(List<DenizenPart> parts, _Scope scope, _Pending pending, int depth) {
    final DenizenTag tag = DenizenTag(parts.sublist(0, parts.length < 2 ? parts.length : 2), null);
    if (parts.length >= 2 && parts[1].name.toLowerCase() == 'name' && parts[1].parameter == null) {
      DenizenContainer? target = scope.container;
      if (parts.first.parameter != null) target = converter.containers[parts.first.parameter!.toLowerCase()];
      if (target == null) return _Result<_Step>.fail('no script named ${parts.first.parameter ?? ''}');
      return _Result<_Step>.ok(_Step(_Expr(_quote(target.name), 's'), 2));
    }
    final DenizenNode? node = dataNode(tag, scope);
    if (node == null) {
      final _Result<_Step>? computed = computedDataKey(parts, scope, pending);
      if (computed != null) return computed;
      return _Result<_Step>.fail('tag script.${parts.length > 1 ? parts[1].name.toLowerCase() : ''} reads no data key that exists');
    }
    if (node is DenizenScalar) {
      if (!node.text.contains('<')) return _Result<_Step>.ok(_Step(_literal(node.text), 2));
      final _Result<_Expr> value = this.value(node.text, scope, pending);
      return value.failed ? _Result<_Step>.fail(value.reason!) : _Result<_Step>.ok(_Step(value.value!, 2));
    }
    if (node is DenizenSequence) {
      final List<String> items = <String>[];
      for (final DenizenItem item in node.items) {
        if (item.text.contains('<')) {
          final _Result<_Expr> value = this.value(item.text, scope, pending);
          if (value.failed) return _Result<_Step>.fail(value.reason!);
          items.add(value.value!.text);
        } else {
          items.add(_literal(item.text).text);
        }
      }
      return _Result<_Step>.ok(_Step(_Expr('[${items.join(', ')}]', 'l'), 2));
    }
    final JElement? json = _data(node, 0);
    if (json is! JObject) return const _Result<_Step>.fail('data maps with tags or deep nesting have no constant form');
    final _Result<_Step> hoisted = hoist(json, scope, pending);
    return hoisted.failed ? hoisted : _Result<_Step>.ok(_Step(hoisted.value!.expr, 2));
  }

  /// The items of a list a test holds for, gathered by a loop before the command into a temporary: a list of NPCs stays
  /// one. [test] writes the condition on the variable holding each item.
  _Result<_Step> filtered(_Expr list, String Function(String item) test, int next, _Scope scope, _Pending pending) {
    final String out = converter.temporary(scope);
    final String item = converter.temporary(scope);
    pending.steps.add(_setNode(out, JArray()));
    final JObject keep = JObject()
      ..addString('type', 'condition')
      ..addString('expression', test(item))
      ..add('then', _setNode(out, _operandNode('append($out, $item)')));
    pending.steps.add(_each(list, item, <JObject>[keep]));
    return _Result<_Step>.ok(_Step(_Expr(out, list.kind == 'N' ? 'N' : 'l'), next));
  }

  /// `list.filter_tag[test]`, `list.filter[attribute]`, `list.parse_tag[value]` and `list.parse[attribute]`: the test or
  /// value read for each item as `<[filter_value]>` or `<[parse_value]>`, by a loop before the command. A list of NPCs
  /// gives NPC items.
  _Result<_Step> perItem(_Expr list, String name, String written, int next, _Scope scope, _Pending pending) {
    final bool filter = name.startsWith('filter');
    final String out = converter.temporary(scope);
    final String item = converter.temporary(scope);
    final String word = filter ? 'filter_value' : 'parse_value';
    final SplayTreeMap<String, String> definitions = SplayTreeMap<String, String>.of(scope.definitions);
    definitions[word] = '${list.kind == 'N' ? '@npc:' : '@'}$item';
    final _Scope inner = scope.loop(definitions, scope.loops);
    final _Pending body = _Pending();
    final _Result<_Expr> value = this.value(name.endsWith('_tag') ? written : '<[$word].$written>', inner, body);
    if (value.failed) return _Result<_Step>.fail(value.reason!);
    pending.steps.add(_setNode(out, JArray()));
    final List<JObject> steps = <JObject>[...body.steps];
    if (filter) {
      steps.add(JObject()
        ..addString('type', 'condition')
        ..addString('expression', _truth(value.value!))
        ..add('then', _setNode(out, _operandNode('append($out, $item)'))));
    } else {
      steps.add(_setNode(out, _operandNode('append($out, ${value.value!.text})')));
    }
    pending.steps.add(_each(list, item, steps));
    return _Result<_Step>.ok(_Step(_Expr(out, filter && list.kind == 'N' ? 'N' : 'l'), next));
  }

  /// A constant map set into a temporary variable before the command, since expressions have no map literal.
  _Result<_Step> hoist(JObject map, _Scope scope, _Pending pending) {
    if (map.length == 1 && (map.has('variable') || map.has('expression') || map.has('template'))) {
      return const _Result<_Step>.fail('a one-key map named variable, expression or template reads as an operand');
    }
    final String temporary = converter.temporary(scope);
    pending.steps.add(JObject()
      ..addString('type', 'set')
      ..addString('variable', temporary)
      ..add('value', map));
    return _Result<_Step>.ok(_Step(_Expr(temporary, 'a'), 1));
  }

  _Result<_Step> procedure(List<DenizenPart> parts, _Scope scope, _Pending pending) {
    final String? written = parts.first.parameter;
    if (written == null || written.contains('<')) return const _Result<_Step>.fail('a computed procedure name has no Animus expression');
    final DenizenContainer? procedure = converter.containers[written.toLowerCase()];
    if (procedure == null || procedure.type != 'procedure') return _Result<_Step>.fail('no procedure script named $written');
    List<String> values = <String>[];
    int next = 1;
    if (parts.length > 1 && parts[1].name.toLowerCase() == 'context' && parts[1].parameter != null) {
      values = _pipes(parts[1].parameter!);
      next = 2;
    }
    final List<String> names = _definitionNames(procedure);
    if (values.length > names.length) return _Result<_Step>.fail('procedure ${procedure.name} takes ${names.length} definitions');
    final JObject arguments = JObject();
    for (int index = 0; index < values.length; index++) {
      final _Result<JElement> operand = this.operand(values[index], scope, pending);
      if (operand.failed) return _Result<_Step>.fail(operand.reason!);
      final String variable = _definitionVariable(names[index]);
      converter.declare(scope, variable, 'any');
      arguments.add(variable, operand.value);
    }
    final _Result<String> routine = converter.procedureRoutine(procedure, scope);
    if (routine.failed) return _Result<_Step>.fail(routine.reason!);
    final String temporary = converter.temporary(scope);
    final JObject call = JObject()
      ..addString('type', 'call')
      ..addString('routine', routine.value!);
    if (arguments.isNotEmpty) call.add('arguments', arguments);
    call.addString('result', temporary);
    pending.steps.add(call);
    return _Result<_Step>.ok(_Step(_Expr(temporary, converter.returnKind(routine.value!)), next));
  }

  _Result<_Step> entry(List<DenizenPart> parts, _Scope scope) {
    final String? written = parts.first.parameter;
    if (written == null) return const _Result<_Step>.fail('entry without a name');
    final String? variable = scope.saves[written.toLowerCase()];
    if (variable == null) return _Result<_Step>.fail('entry $written was not saved by a converted run');
    if (_attributeName(parts, 1) != 'created_queue' || _attributeName(parts, 2) != 'determination') {
      return const _Result<_Step>.fail('only <entry[...].created_queue.determination> has an Animus expression');
    }
    int next = 3;
    if (_attributeName(parts, 3) == 'first') {
      next = 4;
    } else if (parts.length > 3 && parts[3].name.toLowerCase() == 'get' && parts[3].parameter == '1') {
      next = 4;
    }
    return _Result<_Step>.ok(_Step(_Expr(variable, 'a'), next));
  }

  /// A value for a `set`, `call` argument or return: a literal, or an operand object holding an expression or template.
  _Result<JElement> operand(String raw, _Scope scope, _Pending pending) {
    final List<DenizenSegment> segments = denizenSegments(raw);
    bool tags = false;
    for (final DenizenSegment segment in segments) {
      if (segment.tag && _literalTag(denizenTag(segment.text), false) == null) tags = true;
    }
    if (!tags) {
      final _Result<_Text> text = this.text(raw, scope, pending, false, 0);
      if (text.failed) return _Result<JElement>.fail(text.reason!);
      return _Result<JElement>.ok(denizenScalar(text.value!.literal!));
    }
    final JObject operand = JObject();
    if (segments.length == 1) {
      final _Result<_Expr> expr = value(raw, scope, pending);
      if (expr.failed) return _Result<JElement>.fail(expr.reason!);
      if (expr.value!.text.length > _maximumExpression) return const _Result<JElement>.fail('expression longer than $_maximumExpression characters');
      operand.addString('expression', expr.value!.text);
      return _Result<JElement>.ok(operand);
    }
    final _Result<_Text> text = this.text(raw, scope, pending, false, 0);
    if (text.failed) return _Result<JElement>.fail(text.reason!);
    if (!text.value!.isDynamic) return _Result<JElement>.ok(denizenScalar(text.value!.literal!));
    operand.addString('template', text.value!.template);
    return _Result<JElement>.ok(operand);
  }
}
