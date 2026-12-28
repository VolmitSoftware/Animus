/// The conditions of `if` and `while`.
part of 'denizen_converter.dart';

extension _Conditions on _Expressions {
  // ---- Conditions ----

  /// An if condition: comparisons joined by `&&`, `||`, `!` and parentheses.
  _Result<_Cond> condition(List<String> raw, _Scope scope, _Pending pending) {
    if (raw.isEmpty) return const _Result<_Cond>.fail('if without a condition');
    final List<String> tokens = _conditionTokens(raw);
    final List<int> position = <int>[0];
    final _Result<_Cond> result = or(tokens, position, scope, pending);
    if (result.failed) return result;
    if (position[0] != tokens.length) return _Result<_Cond>.fail('condition has unbalanced parentheses or a stray ${tokens[position[0]]}');
    if (!_capabilities(result.value!) && _render(result.value!).length > _maximumExpression) {
      return const _Result<_Cond>.fail('condition longer than $_maximumExpression characters');
    }
    return result;
  }

  _Result<_Cond> or(List<String> tokens, List<int> position, _Scope scope, _Pending pending) {
    _Result<_Cond> left = and(tokens, position, scope, pending);
    while (!left.failed && position[0] < tokens.length && tokens[position[0]] == '||') {
      position[0]++;
      final _Result<_Cond> right = and(tokens, position, scope, pending);
      if (right.failed) return right;
      left = _Result<_Cond>.ok(_Or(left.value!, right.value!));
    }
    return left;
  }

  _Result<_Cond> and(List<String> tokens, List<int> position, _Scope scope, _Pending pending) {
    _Result<_Cond> left = unary(tokens, position, scope, pending);
    while (!left.failed && position[0] < tokens.length && tokens[position[0]] == '&&') {
      position[0]++;
      final _Result<_Cond> right = unary(tokens, position, scope, pending);
      if (right.failed) return right;
      left = _Result<_Cond>.ok(_And(left.value!, right.value!));
    }
    return left;
  }

  _Result<_Cond> unary(List<String> tokens, List<int> position, _Scope scope, _Pending pending) {
    if (position[0] >= tokens.length) return const _Result<_Cond>.fail('condition ends early');
    final String token = tokens[position[0]];
    if (token == '!') {
      position[0]++;
      final _Result<_Cond> inner = unary(tokens, position, scope, pending);
      return inner.failed ? inner : _Result<_Cond>.ok(_Not(inner.value!));
    }
    if (token == '(') {
      position[0]++;
      final _Result<_Cond> inner = or(tokens, position, scope, pending);
      if (inner.failed) return inner;
      if (position[0] >= tokens.length || tokens[position[0]] != ')') return const _Result<_Cond>.fail('condition has an unclosed parenthesis');
      position[0]++;
      return inner;
    }
    return comparison(tokens, position, scope, pending);
  }

  _Result<_Cond> comparison(List<String> tokens, List<int> position, _Scope scope, _Pending pending) {
    String left = tokens[position[0]++];
    if (<String>['&&', '||', ')'].contains(left) || _operators.contains(left)) return _Result<_Cond>.fail('condition has $left where a value belongs');
    final bool negated = left.length > 1 && left.startsWith('!');
    if (negated) left = left.substring(1);
    final String? operator =
        position[0] < tokens.length && _operators.contains(tokens[position[0]].toLowerCase()) ? tokens[position[0]].toLowerCase() : null;
    final _Result<_Cond> atom;
    if (operator == null) {
      atom = single(left, scope, pending);
    } else {
      position[0]++;
      if (position[0] >= tokens.length) return _Result<_Cond>.fail('operator $operator without a right side');
      atom = compare(left, operator, tokens[position[0]++], scope, pending);
    }
    if (atom.failed || !negated) return atom;
    return _Result<_Cond>.ok(_Not(atom.value!));
  }

  _Result<_Cond> single(String token, _Scope scope, _Pending pending) {
    if (token.startsWith('<') && token.endsWith('>') && denizenTagEnd(token, 0) == token.length - 1) {
      final DenizenTag tag = denizenTag(token.substring(1, token.length - 1));
      if (tag.parts.length == 2 &&
          tag.base.toLowerCase() == 'player' &&
          tag.parts.first.parameter == null &&
          tag.fallback == null &&
          tag.parts[1].name.toLowerCase() == 'has_permission' &&
          tag.parts[1].parameter != null) {
        final String permission = tag.parts[1].parameter!;
        if (permission.contains('<')) return const _Result<_Cond>.fail('a computed permission has no Animus condition');
        return _Result<_Cond>.ok(_Capability('animus:has-permission', JObject()..addString('permission', permission)));
      }
      final _Result<_Cond>? items = holds(tag, scope, pending);
      if (items != null) return items;
      final _Result<_Cond>? room = fits(tag, scope, pending);
      if (room != null) return room;
    }
    final _Result<_Expr> value = this.value(token, scope, pending);
    if (value.failed) return _Result<_Cond>.fail(value.reason!);
    return _Result<_Cond>.ok(_Atom(_truth(value.value!)));
  }

  /// `<player.inventory.can_fit[<[item]>]>`, or the inventory of a player held in a definition: whether the item, an item
  /// value or a material, fits without dropping any, as `animus:can-fit` checks it. Null for any other tag.
  _Result<_Cond>? fits(DenizenTag tag, _Scope scope, _Pending pending) {
    final List<DenizenPart> parts = tag.parts;
    if (tag.fallback != null ||
        parts.length != 3 ||
        parts[1].name.toLowerCase() != 'inventory' ||
        parts[1].parameter != null ||
        parts[2].name.toLowerCase() != 'can_fit' ||
        parts[2].parameter == null) {
      return null;
    }
    final bool player = parts.first.name.toLowerCase() == 'player' && parts.first.parameter == null;
    final bool held = parts.first.name.isEmpty && parts.first.parameter != null && _full('[A-Za-z0-9_]{1,64}', parts.first.parameter!);
    if (!player && !held) return null;
    final _Result<_Expr> item = value(parts[2].parameter!, scope, pending);
    if (item.failed) return _Result<_Cond>.fail(item.reason!);
    final JObject arguments = JObject()..add('stack', JNull.instance);
    final JObject expressions = JObject()..addString('/stack', stack(item.value!, scope, pending));
    if (held) {
      final _Result<_Step> who = definition(parts.first.parameter!, scope);
      if (who.failed) return _Result<_Cond>.fail(who.reason!);
      arguments.add('player', JNull.instance);
      expressions.addString('/player', "get(players(${who.value!.expr.text}), 0, '')");
    }
    return _Result<_Cond>.ok(_Capability('animus:can-fit', arguments, expressions));
  }

  /// `<player.inventory.contains_item[iron_ingot].quantity[3]>`, or the inventory of a player held in a definition:
  /// whether the player holds that many of the material, as `animus:can-afford` checks it. Null for any other tag.
  _Result<_Cond>? holds(DenizenTag tag, _Scope scope, _Pending pending) {
    final List<DenizenPart> parts = tag.parts;
    if (tag.fallback != null ||
        parts.length < 3 ||
        parts.length > 4 ||
        parts[1].name.toLowerCase() != 'inventory' ||
        parts[1].parameter != null ||
        parts[2].name.toLowerCase() != 'contains_item' ||
        parts[2].parameter == null) {
      return null;
    }
    final bool player = parts.first.name.toLowerCase() == 'player' && parts.first.parameter == null;
    final bool held = parts.first.name.isEmpty && parts.first.parameter != null && _full('[A-Za-z0-9_]{1,64}', parts.first.parameter!);
    if (!player && !held) return null;
    String item = parts[2].parameter!.toLowerCase();
    if (item.startsWith('minecraft:')) item = item.substring(10);
    String? computed;
    if (item.contains('<')) {
      // A material read as the check runs; an item script name there finds nothing, as no item has that material.
      final _Result<_Expr> named = value(parts[2].parameter!, scope, pending);
      if (named.failed) return _Result<_Cond>.fail(named.reason!);
      final String material = "lower(replace(${_textual(named.value!)}, 'i@', ''))";
      computed = "(contains($material, ':') ? $material : 'minecraft:' + $material)";
    } else if (!_full('[a-z0-9_]{1,64}', item) || converter.containers.containsKey(item)) {
      return const _Result<_Cond>.fail('contains_item checks only a plain material in Animus');
    }
    int amount = 1;
    if (parts.length == 4) {
      if (parts[3].name.toLowerCase() != 'quantity' || parts[3].parameter == null || !_full('[0-9]{1,4}', parts[3].parameter!)) {
        return const _Result<_Cond>.fail('contains_item takes a literal quantity in Animus');
      }
      amount = int.parse(parts[3].parameter!);
      if (amount < 1 || amount > 6400) return const _Result<_Cond>.fail('quantity must be from 1 to 6400');
    }
    final JObject expressions = JObject();
    final JObject id = JObject();
    if (computed != null) {
      id.add('id', JNull.instance);
      expressions.addString('/items/0/item/id', computed);
    } else {
      id.addString('id', 'minecraft:$item');
    }
    final JObject arguments = JObject()
      ..add(
          'items',
          JArray()
            ..add(JObject()
              ..add('item', id)
              ..addInt('amount', amount)))
      ..addString('match', 'material');
    if (held) {
      final _Result<_Step> who = definition(parts.first.parameter!, scope);
      if (who.failed) return _Result<_Cond>.fail(who.reason!);
      arguments.add('player', JNull.instance);
      expressions.addString('/player', "get(players(${who.value!.expr.text}), 0, '')");
    }
    return _Result<_Cond>.ok(_Capability('animus:can-afford', arguments, expressions));
  }

  _Result<_Cond> compare(String leftRaw, String operator, String rightRaw, _Scope scope, _Pending pending) {
    final _Result<_Expr> left = value(leftRaw, scope, pending);
    if (left.failed) return _Result<_Cond>.fail(left.reason!);
    if (operator == 'matches') {
      if (rightRaw.contains('<')) return const _Result<_Cond>.fail('matches with a computed pattern has no Animus expression');
      return _matcher(left.value!, rightRaw);
    }
    final _Result<_Expr> right = value(rightRaw, scope, pending);
    if (right.failed) return _Result<_Cond>.fail(right.reason!);
    final _Expr l = left.value!;
    final _Expr r = right.value!;
    return _Result<_Cond>.ok(_Atom(switch (operator) {
      '==' => '${_equality(l, r)}(${l.text}, ${r.text})',
      '!=' => '!${_equality(l, r)}(${l.text}, ${r.text})',
      'contains' => 'contains(${l.text}, ${r.text})',
      'in' => 'contains(${r.text}, ${l.text})',
      _ => '${_numeric(l)} $operator ${_numeric(r)}',
    }));
  }
}
