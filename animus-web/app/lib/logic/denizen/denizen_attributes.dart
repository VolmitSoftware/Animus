/// What a tag asks of the value before it.
part of 'denizen_converter.dart';

extension _Attributes on _Expressions {
  // ---- Attributes ----

  /// Attributes of a value holding a player: the fact player_info reads, its value when the player is offline, and the
  /// kind.
  static const Map<String, List<String>> _playerAttributes = <String, List<String>>{
    'name': <String>['name', "''", 's'], 'is_online': <String>['online', 'false', 'b'], 'is_op': <String>['op', 'false', 'b'],
    'health': <String>['health', '0', 'n'], 'world': <String>['world', "''", 's'], 'location': <String>['location', "''", 'L'],
    'gamemode': <String>['gamemode', "''", 's'],
  };

  /// Attributes of a value holding an NPC: the fact npc_info reads and its value when the NPC is unknown.
  static const Map<String, List<String>> _npcAttributes = <String, List<String>>{
    'id': <String>['citizens_id', "''", 'a'], 'name': <String>['name', "''", 's'], 'is_spawned': <String>['spawned', 'false', 'b'],
    'location': <String>['location', "''", 'L'], 'world': <String>['world', "''", 's'], 'health': <String>['health', '0', 'n'],
  };

  /// The attributes of a time (`t`, epoch milliseconds) and a duration (`d`, seconds), as Denizen's TimeTag and
  /// DurationTag read them; a duration never goes below zero. Other values take `as[duration]` and the duration reads as a
  /// duration written as text or seconds. Null for any other attribute.
  _Result<_Step>? time(_Expr expr, String name, DenizenPart part, _Expr? parameter, int next) {
    final String e = expr.text;
    if (name == 'as' && part.parameter?.toLowerCase() == 'duration' || name == 'as_duration' && parameter == null) {
      return _expressionStep(expr.kind == 'd' ? e : _seconds(expr), 'd', next);
    }
    if (expr.kind == 't') {
      if (parameter == null && name == 'from_now') return _expressionStep('max(0, ($e - now()) / 1000)', 'd', next);
      if (parameter == null && const <String>['epoch_millis', 'millis'].contains(name)) return _expressionStep(e, 'n', next);
      if (parameter != null && name == 'duration_since') return _expressionStep('max(0, ($e - ${_numeric(parameter)}) / 1000)', 'd', next);
      if (parameter != null && (name == 'add' || name == 'sub')) return _expressionStep('($e${name == 'add' ? ' + ' : ' - '}${_seconds(parameter)} * 1000)', 't', next);
      if (parameter != null && (name == 'is_after' || name == 'is_before')) return _expressionStep('($e${name == 'is_after' ? ' > ' : ' < '}${_numeric(parameter)})', 'b', next);
      return null;
    }
    if (expr.kind != 'd' && (parameter != null || !_durationReads.containsKey(name) && name != 'in_ticks')) return null;
    final String duration = expr.kind == 'd' ? e : _seconds(expr);
    if (parameter == null && _durationReads.containsKey(name)) {
      return _expressionStep(_durationReads[name]!.isEmpty ? duration : '($duration${_durationReads[name]})', 'n', next);
    }
    if (parameter == null && name == 'in_ticks') return _expressionStep('floor($duration * 20)', 'n', next);
    if (parameter == null && name == 'formatted') return _expressionStep('duration_text($duration)', 's', next);
    if (parameter != null && (name == 'add' || name == 'sub')) {
      return _expressionStep(name == 'add' ? '($duration + ${_seconds(parameter)})' : 'max(0, $duration - ${_seconds(parameter)})', 'd', next);
    }
    if (parameter != null && _durationComparisons.containsKey(name)) return _expressionStep('($duration${_durationComparisons[name]}${_seconds(parameter)})', 'b', next);
    return null;
  }

  _Result<_Step> attribute(_Expr expr, List<DenizenPart> parts, int index, _Scope scope, _Pending pending) {
    final DenizenPart part = parts[index];
    final String name = part.name.toLowerCase();
    if (part.parameter != null && const <String>['filter_tag', 'filter', 'parse_tag', 'parse'].contains(name) && expr.kind != 's' && expr.kind != 'n' && expr.kind != 'b') {
      return perItem(expr, name, part.parameter!, index + 1, scope, pending);
    }
    // A value holding an NPC, such as an item of server.npcs, reads that NPC's flags and facts.
    if (expr.kind == 'e') {
      if ((name == 'has_flag' || name == 'flag') && part.parameter != null) {
        final _Result<String> flag = flagNameExpression(part.parameter!, scope, pending);
        if (flag.failed) return _Result<_Step>.fail(flag.reason!);
        if (name == 'has_flag') return _expressionStep('npc_has_flag(${expr.text}, ${flag.value})', 'b', index + 1);
        return _Result<_Step>.ok(_Step(_Expr.flagRead('npc_flag(${expr.text}, ${flag.value}, '), index + 1));
      }
      final List<String>? fact = _npcAttributes[name];
      if (part.parameter == null && fact != null) return _expressionStep("get(npc_info(${expr.text}), '${fact[0]}', ${fact[1]})", fact[2], index + 1);
      if (part.parameter == null && name == 'uuid') return _expressionStep(expr.text, 's', index + 1);
      // An NPC is its own entity, so its entity reads as the NPC.
      if (part.parameter == null && name == 'entity') return _expressionStep(expr.text, 'e', index + 1);
      if (part.parameter == null && name == 'is_npc') return _expressionStep("has(npc_info(${expr.text}), 'uuid')", 'b', index + 1);
    }
    // A location the facts write as x,y,z,world: its world, coordinates and distance to another location, and the flags of its block.
    if (expr.kind == 'L') {
      if ((name == 'has_flag' || name == 'flag') && part.parameter != null) {
        final _Result<String> flag = locationFlagName(part.parameter!.toLowerCase(), scope, pending);
        if (flag.failed) return _Result<_Step>.fail(flag.reason!);
        final String key = _blockKey(expr.text);
        final String set = "(has_flag('global', ${flag.value}) && has(flag('global', ${flag.value}, 0), $key))";
        // Whether a block has a flag is always known, so a fallback after it is never used.
        if (name == 'has_flag') return _Result<_Step>.ok(_Step(_Expr.guarded(set, 'b', 'true'), index + 1));
        final String before = "($set ? get(flag('global', ${flag.value}, 0), $key) : ";
        return _Result<_Step>.ok(_Step(_Expr.orElse("$before'')", 'a', before, ')'), index + 1));
      }
      if (name == 'distance' && part.parameter != null) {
        final _Result<_Expr> other = value(part.parameter!, scope, pending);
        if (other.failed) return _Result<_Step>.fail(other.reason!);
        return _expressionStep('distance(${expr.text}, ${_textual(other.value!)})', 'n', index + 1);
      }
      if (part.parameter == null && name == 'world') {
        return _expressionStep("get(split(${expr.text}, ','), 3, '')", 's', _attributeName(parts, index + 1) == 'name' ? index + 2 : index + 1);
      }
      if (part.parameter == null && const <String>['x', 'y', 'z'].contains(name)) {
        return _expressionStep("num(get(split(${expr.text}, ','), ${const <String>['x', 'y', 'z'].indexOf(name)}, 0))", 'n', index + 1);
      }
      // The block there, read before the command with animus:read-block.
      if (part.parameter == null && name == 'material') {
        final String result = converter.temporary(scope);
        pending.steps.add(JObject()
          ..addString('type', 'action')
          ..addString('capability', 'animus:read-block')
          ..add('arguments', JObject()..add('location', JNull.instance))
          ..add('expressions', JObject()..addString('/location', _textual(expr)))
          ..addString('result', result));
        return _expressionStep("replace(get($result, 'block', ''), 'minecraft:', '')", 's', _attributeName(parts, index + 1) == 'name' ? index + 2 : index + 1);
      }
      // Moved up or down, the players near it nearest first, and whether it is inside a noted area.
      if (name == 'above' || name == 'below') {
        String by = '1';
        if (part.parameter != null) {
          final _Result<_Expr> amount = value(part.parameter!, scope, pending);
          if (amount.failed) return _Result<_Step>.fail(amount.reason!);
          by = _numeric(amount.value!);
        }
        return _expressionStep('offset(${expr.text}, 0, ${name == 'below' ? '-($by)' : by}, 0)', 'L', index + 1);
      }
      if (name == 'find_players_within' && part.parameter != null) {
        final _Result<_Expr> radius = value(part.parameter!, scope, pending);
        if (radius.failed) return _Result<_Step>.fail(radius.reason!);
        return _expressionStep('players_near(${expr.text}, ${_numeric(radius.value!)})', 'l', index + 1);
      }
      if (name == 'is_within' && part.parameter != null) {
        final _Result<_Expr> area = value(part.parameter!, scope, pending);
        if (area.failed) return _Result<_Step>.fail(area.reason!);
        return _expressionStep('within(${expr.text}, ${area.value!.text})', 'b', index + 1);
      }
    }
    // An item: its material, amount, name and lore.
    if (expr.kind == 'i' && part.parameter == null) {
      switch (name) {
        case 'material':
          return _expressionStep("replace(get(${expr.text}, 'item', ''), 'minecraft:', '')", 's', _attributeName(parts, index + 1) == 'name' ? index + 2 : index + 1);
        case 'quantity':
          return _expressionStep("get(${expr.text}, 'amount', 1)", 'n', index + 1);
        case 'display':
          // A display name is unset on an item without one, which a fallback after later attributes stands in for.
          return _Result<_Step>.ok(_Step(_Expr.guarded("get(${expr.text}, 'name', '')", 's', "has(${expr.text}, 'name')"), index + 1));
        case 'lore':
          return _expressionStep("get(${expr.text}, 'lore', [])", 'l', index + 1);
        default:
          break;
      }
    }
    if (part.parameter == null && name == 'inventory' && _attributeName(parts, index + 1) == 'list_contents' && expr.kind != 's' && expr.kind != 'l') {
      return inventory(expr.text, index + 2, scope, pending);
    }
    // Only NPCs have an id, and both NPCs and online players are spawned.
    if (expr.kind == 'a' && part.parameter == null && name == 'id') return _expressionStep("get(npc_info(${expr.text}), 'citizens_id', '')", 'a', index + 1);
    if (expr.kind == 'a' && part.parameter == null && name == 'is_spawned') {
      return _expressionStep("get(npc_info(${expr.text}), 'spawned', get(player_info(${expr.text}), 'online', false))", 'b', index + 1);
    }
    if (expr.kind == 'a' && part.parameter == null && name == 'is_npc') return _expressionStep("has(npc_info(${expr.text}), 'uuid')", 'b', index + 1);
    if (name == 'flag_expiration' && part.parameter != null && expr.kind != 'e' && expr.kind != 'N' && expr.kind != 'l') {
      final _Result<String> flag = flagNameExpression(part.parameter!, scope, pending);
      if (flag.failed) return _Result<_Step>.fail(flag.reason!);
      final String read = 'player_flag_expiry(${expr.text}, ${flag.value})';
      return _Result<_Step>.ok(_Step(_Expr.guarded(read, 't', '$read > 0'), index + 1));
    }
    // A value holding a player, such as a fan-out's or a loop's player, reads that player's flags and facts.
    if ((name == 'has_flag' || name == 'flag') && part.parameter != null) {
      final _Result<String> flag = flagNameExpression(part.parameter!, scope, pending);
      if (flag.failed) return _Result<_Step>.fail(flag.reason!);
      if (name == 'has_flag') return _expressionStep('player_has_flag(${expr.text}, ${flag.value})', 'b', index + 1);
      final String prefix = 'player_flag(${expr.text}, ${flag.value}, ';
      return _Result<_Step>.ok(_Step(_Expr.flagRead(prefix), index + 1));
    }
    final List<String>? fact = _playerAttributes[name];
    if (part.parameter == null && expr.kind != 's' && expr.kind != 'l' && fact != null) {
      return _expressionStep("get(player_info(${expr.text}), '${fact[0]}', ${fact[1]})", fact[2], index + 1);
    }
    if (part.parameter == null && name == 'uuid' && expr.kind != 'l') return _expressionStep("replace(text(${expr.text}), 'p@', '')", 's', index + 1);
    _Expr? parameter;
    if (part.parameter != null) {
      final _Result<_Expr> value = this.value(part.parameter!, scope, pending);
      if (value.failed) return _Result<_Step>.fail(value.reason!);
      parameter = value.value;
    }
    final String e = expr.text;
    final int next = index + 1;
    final _Result<_Step>? timed = time(expr, name, part, parameter, next);
    if (timed != null) return timed;
    if (expr.kind == 'L' && parameter == null && name == 'simple') return _expressionStep(_blockKey(e), 's', next);
    if (parameter != null && const <String>['after', 'before', 'after_last', 'before_last'].contains(name)) {
      return _Result<_Step>.ok(_Step(_Expr(_around(_textual(expr), _textual(parameter), name), 's'), next));
    }
    if (parameter == null) {
      return switch (name) {
        'length' || 'size' || 'count' => _expressionStep('len($e)', 'n', next),
        'to_lowercase' || 'to_lower_case' || 'lower' => _expressionStep('lower(${_textual(expr)})', 's', next),
        'to_uppercase' || 'to_upper_case' || 'upper' => _expressionStep('upper(${_textual(expr)})', 's', next),
        'round' => _expressionStep('round(${_numeric(expr)})', 'n', next),
        'round_down' => _expressionStep('floor(${_numeric(expr)})', 'n', next),
        'round_up' => _expressionStep('ceil(${_numeric(expr)})', 'n', next),
        'abs' => _expressionStep('abs(${_numeric(expr)})', 'n', next),
        'sqrt' => _expressionStep('pow(${_numeric(expr)}, 0.5)', 'n', next),
        'trim' => _expressionStep('trim(${_textual(expr)})', 's', next),
        'strip_color' => _expressionStep('plain(${_textual(expr)})', 's', next),
        'parse_color' => _expressionStep(_textual(expr), 's', next),
        'split' => _expressionStep("split(${_textual(expr)}, ' ')", 'l', next),
        'first' => _Result<_Step>.ok(_Step(_Expr.orElse('first($e)', 'a', 'get($e, 0, ', ')'), next)),
        'last' => _Result<_Step>.ok(_Step(_Expr.orElse('last($e)', 'a', '(len($e) == 0 ? ', ' : last($e))'), next)),
        'reverse' => _expressionStep('reverse($e)', 'a', next),
        'alphabetical' || 'numerical' || 'sort' => _expressionStep('sort($e)', 'l', next),
        'space_separated' => _expressionStep("join($e, ' ')", 's', next),
        'comma_separated' => _expressionStep("join($e, ', ')", 's', next),
        'unseparated' => _expressionStep("join($e, '')", 's', next),
        'sum' => _expressionStep('sum($e)', 'n', next),
        'random' => _expressionStep('pick($e)', 'a', next),
        'is_empty' => _expressionStep('(len($e) == 0)', 'b', next),
        'exists' => _expressionStep('(len(${_textual(expr)}) > 0)', 'b', next),
        'any' => _expressionStep('(len($e) > 0)', 'b', next),
        'keys' => _expressionStep('keys($e)', 'l', next),
        'values' => _expressionStep('values($e)', 'l', next),
        'is_truthy' => _expressionStep(_truth(expr), 'b', next),
        'not' => _expressionStep('!${_truth(expr)}', 'b', next),
        'as_element' || 'as_list' || 'as_map' || 'name' => name == 'name' && expr.kind != 's'
            ? const _Result<_Step>.fail('tag attribute name has no Animus expression')
            : _Result<_Step>.ok(_Step(expr, next)),
        _ => _Result<_Step>.fail('tag attribute $name has no Animus expression'),
      };
    }
    final String p = parameter.text;
    switch (name) {
      case 'add':
        return _expressionStep('(${_numeric(expr)} + ${_numeric(parameter)})', 'n', next);
      case 'is_less_than':
        return _expressionStep('(${_numeric(expr)} < ${_numeric(parameter)})', 'b', next);
      case 'is_more_than':
        return _expressionStep('(${_numeric(expr)} > ${_numeric(parameter)})', 'b', next);
      case 'is_less_than_or_equal_to':
        return _expressionStep('(${_numeric(expr)} <= ${_numeric(parameter)})', 'b', next);
      case 'is_more_than_or_equal_to':
        return _expressionStep('(${_numeric(expr)} >= ${_numeric(parameter)})', 'b', next);
      case 'sub':
        return _expressionStep('(${_numeric(expr)} - ${_numeric(parameter)})', 'n', next);
      case 'mul':
        return _expressionStep('(${_numeric(expr)} * ${_numeric(parameter)})', 'n', next);
      case 'div':
        return _expressionStep('(${_numeric(expr)} / ${_numeric(parameter)})', 'n', next);
      case 'mod':
        return _expressionStep('mod(${_numeric(expr)}, ${_numeric(parameter)})', 'n', next);
      case 'power':
        return _expressionStep('pow(${_numeric(expr)}, ${_numeric(parameter)})', 'n', next);
      case 'max':
        return _expressionStep('max(${_numeric(expr)}, ${_numeric(parameter)})', 'n', next);
      case 'min':
        return _expressionStep('min(${_numeric(expr)}, ${_numeric(parameter)})', 'n', next);
      case 'contains':
      case 'contains_text':
      case 'contains_any_text':
        return _expressionStep('contains($e, $p)', 'b', next);
      case 'starts_with':
        return _expressionStep('starts_with(${_textual(expr)}, ${_textual(parameter)})', 'b', next);
      case 'ends_with':
        return _expressionStep('ends_with(${_textual(expr)}, ${_textual(parameter)})', 'b', next);
      case 'split':
        return _expressionStep('split(${_textual(expr)}, ${_textual(parameter)})', 'l', next);
      case 'separated_by':
        return _expressionStep('join($e, ${_textual(parameter)})', 's', next);
      case 'find':
      case 'find_text':
        return _expressionStep('(index_of($e, $p) + 1)', 'n', next);
      case 'include':
        return _expressionStep('append($e, $p)', 'l', next);
      case 'equals':
        return _expressionStep('${_equality(expr, parameter)}($e, $p)', 'b', next);
      case 'get':
        final String key = parameter.kind == 'n' ? '${_numeric(parameter)} - 1' : p;
        return _Result<_Step>.ok(_Step(_Expr.orElse('get($e, $key)', 'a', 'get($e, $key, ', ')'), next));
      case 'substring':
        final List<String> bounds = part.parameter!.split(',');
        if (bounds.length > 2) return const _Result<_Step>.fail('substring takes one or two positions');
        final _Result<_Expr> from = value(bounds[0], scope, pending);
        if (from.failed) return _Result<_Step>.fail(from.reason!);
        String to = 'len(${_textual(expr)})';
        if (bounds.length == 2) {
          final _Result<_Expr> end = value(bounds[1], scope, pending);
          if (end.failed) return _Result<_Step>.fail(end.reason!);
          to = _numeric(end.value!);
        }
        return _expressionStep('slice(${_textual(expr)}, ${_numeric(from.value!)} - 1, $to)', 's', next);
      case 'replace':
      case 'replace_text':
        if (index + 1 >= parts.length || parts[index + 1].name.toLowerCase() != 'with' || parts[index + 1].parameter == null) {
          return _expressionStep("replace(${_textual(expr)}, ${_textual(parameter)}, '')", 's', next);
        }
        final _Result<_Expr> with_ = value(parts[index + 1].parameter!, scope, pending);
        if (with_.failed) return _Result<_Step>.fail(with_.reason!);
        return _expressionStep('replace(${_textual(expr)}, ${_textual(parameter)}, ${_textual(with_.value!)})', 's', next + 1);
      case 'if_true':
        if (index + 1 >= parts.length || parts[index + 1].name.toLowerCase() != 'if_false' || parts[index + 1].parameter == null) {
          return const _Result<_Step>.fail('if_true needs if_false');
        }
        final _Result<_Expr> otherwise = value(parts[index + 1].parameter!, scope, pending);
        if (otherwise.failed) return _Result<_Step>.fail(otherwise.reason!);
        return _expressionStep('(${_truth(expr)} ? $p : ${otherwise.value!.text})', 'a', next + 1);
      default:
        return _Result<_Step>.fail('tag attribute $name has no Animus expression');
    }
  }
}
