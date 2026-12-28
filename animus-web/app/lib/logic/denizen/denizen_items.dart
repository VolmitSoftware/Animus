/// Items that are given, taken, worn and changed.
part of 'denizen_converter.dart';

extension _Items on _Commands {
  String? material(String value) {
    String lowered = value.toLowerCase();
    if (lowered.startsWith('minecraft:')) lowered = lowered.substring(10);
    if (!_full('[a-z0-9_]{1,64}', lowered) || converter.containers.containsKey(lowered)) return null;
    return 'minecraft:$lowered';
  }

  /// An amount: a literal from 1 to 6400, or a tag read as a whole number.
  _Converted? amount(_Action action, String value, _Scope scope, _Pending pending) {
    if (_full('[0-9]{1,4}', value)) {
      final int amount = int.parse(value);
      if (amount < 1 || amount > 6400) return const _Converted.kept('quantity must be from 1 to 6400');
      action.put('amount', JInt.of(amount));
      return null;
    }
    if (!value.contains('<')) return const _Converted.kept('quantity must be a number');
    final _Result<_Expr> expr = expressions.value(value, scope, pending);
    if (expr.failed) return _Converted.kept(expr.reason!);
    action.expression('amount', 'int(${expr.value!.text})');
    return null;
  }

  _Converted give(DenizenCommand command, _Scope scope, _Pending pending) {
    String? item;
    String? quantity;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix == 'quantity') {
        quantity = arg.value;
      } else if (arg.prefix.isEmpty && item == null) {
        item = arg.value;
      } else if (arg.prefix == 'to' && arg.value.toLowerCase() == '<player.inventory>') {
        continue;
      } else {
        return _Converted.kept('give argument ${_raw(arg)} has no Animus equivalent');
      }
    }
    if (item == null) return const _Converted.kept('nothing to give');
    final String what = item;
    if (what.startsWith('<') && denizenTagEnd(what, 0) == what.length - 1) return giveValue(what, quantity, scope, pending);
    if (what.toLowerCase() == 'xp' || what.toLowerCase() == 'money') return _Converted.kept('giving $what has no Animus equivalent');
    final DenizenContainer? script = converter.containers[what.toLowerCase()];
    if (script != null && script.type == 'book') {
      if (quantity != null) return const _Converted.kept('a book is given one at a time');
      final JObject? book = converter.book(script, scope, pending);
      return book != null ? _Converted.of(<JObject>[book]) : _Converted.kept('book script ${script.name} did not convert');
    }
    final _Action action = _Action();
    if (script != null && script.type == 'item') {
      final String? problem = converter.itemScript(script, action, scope, pending);
      if (problem != null) return _Converted.kept(problem);
    } else {
      final String? material = this.material(what);
      if (material == null) return const _Converted.kept('only plain materials, simple item scripts and book scripts can be given');
      action.put('item', JString(material));
    }
    if (quantity != null) {
      final _Converted? problem = amount(action, quantity, scope, pending);
      if (problem != null) return problem;
    }
    return _Converted.of(<JObject>[_reorder(action, <String>['item', 'amount', 'name', 'lore']).node('animus:give-item')]);
  }

  /// `give <[item]>`: an item value, a list of them, or a material name read as the command runs, each given as one
  /// stack; a value that may be a list is given item by item, up to 100.
  _Converted giveValue(String raw, String? quantity, _Scope scope, _Pending pending) {
    final _Result<_Expr> value = expressions.value(raw, scope, pending);
    if (value.failed) return _Converted.kept(value.reason!);
    final String kind = value.value!.kind;
    if (const <String>['L', 'e', 'N', 'b', 'n', 't', 'd'].contains(kind)) return const _Converted.kept('only items and materials can be given');
    final _Action action = _Action();
    if (quantity != null) {
      final _Converted? problem = amount(action, quantity, scope, pending);
      if (problem != null) return problem;
    }
    if (kind == 'i') {
      action.expression('stack', value.value!.text);
      return _Converted.of(<JObject>[_reorder(action, <String>['stack', 'amount']).node('animus:give-item')]);
    }
    final String each = converter.temporary(scope);
    action.expression('stack', expressions.stack(_Expr(each, 'a'), scope, pending));
    final String text = value.value!.text;
    final JObject loop = _plain('foreach')
      ..add('list', JObject()..addString('expression', kind == 'l' || kind == 'I' ? text : "(same(type_of($text), 'list') ? $text : [$text])"))
      ..addString('as', each)
      ..addInt('maximum', 100)
      ..add('body', _reorder(action, <String>['stack', 'amount']).node('animus:give-item'));
    return _Converted.of(<JObject>[loop]);
  }

  _Converted take(DenizenCommand command, _Scope scope, _Pending pending) {
    String? item;
    String? quantity;
    for (final DenizenArg arg in command.args) {
      if (arg.prefix == 'quantity') {
        quantity = arg.value;
      } else if ((arg.prefix == 'item' || arg.prefix.isEmpty) && item == null) {
        if (arg.prefix.isEmpty &&
            <String>['money', 'xp', 'iteminhand', 'cursoritem', 'bydisplay', 'scriptname', 'slot', 'flagged'].contains(arg.value.toLowerCase())) {
          return _Converted.kept('take ${arg.value} has no Animus equivalent');
        }
        item = material(arg.value);
        if (item == null) return const _Converted.kept('only plain materials can be taken; item scripts, flags and tags have no Animus equivalent');
      } else {
        return _Converted.kept('take argument ${_raw(arg)} has no Animus equivalent');
      }
    }
    if (item == null) return const _Converted.kept('nothing to take');
    final _Action action = _Action()..put('item', JString(item));
    final _Converted? problem = amount(action, quantity ?? '1', scope, pending);
    if (problem != null) return problem;
    return _Converted.of(<JObject>[action.node('animus:take-item')]);
  }

  _Converted equip(DenizenCommand command) {
    final SplayTreeMap<int, JObject> slots = SplayTreeMap<int, JObject>();
    for (final DenizenArg arg in command.args) {
      if (arg.prefix.isEmpty) {
        if (_npcTarget(arg.value)) continue;
        return const _Converted.kept('equipping another entity has no Animus equivalent');
      }
      if (!_slots.containsKey(arg.prefix)) return _Converted.kept('equipment slot ${arg.prefix} has no Animus equivalent');
      final JObject? equipment = this.equipment(_slots[arg.prefix]!, arg.value);
      if (equipment == null) return const _Converted.kept('only plain materials can be equipped');
      slots[_slotOrder.indexOf(arg.prefix)] = equipment;
    }
    if (slots.isEmpty) return const _Converted.kept('nothing to equip');
    return _Converted(List<JObject>.of(slots.values), '');
  }

  JObject? equipment(String slot, String value) {
    final JObject arguments = JObject()..addString('slot', slot);
    if (value.toLowerCase() != 'air') {
      final String? item = material(value);
      if (item == null) return null;
      arguments.addString('item', item);
    }
    return actionNode('animus:set-equipment', arguments);
  }

  static final RegExp _enchantment = RegExp(r'^(?:minecraft:)?([a-z0-9_]{1,64})[=,]([0-9]{1,3})$');

  /// `adjust def:sword enchantments:[sharpness=5]`: an item held in a definition takes its enchantments, display name,
  /// lore or quantity into its map. Other mechanisms have no item value form.
  _Converted adjustItem(String name, DenizenArg written, _Scope scope, _Pending pending) {
    if (!_full('[A-Za-z0-9_]{1,64}', name)) return const _Converted.kept('adjust def: needs a definition name');
    const List<String> mechanisms = <String>['enchantments', 'display', 'lore', 'quantity'];
    final DenizenArg mechanism = _quotedPrefix(written, mechanisms);
    if (!mechanisms.contains(mechanism.prefix)) {
      return _Converted.kept('item mechanism ${mechanism.prefix.isEmpty ? mechanism.value.split(':').first.toLowerCase() : mechanism.prefix} has no Animus equivalent');
    }
    final String variable = _definitionVariable(name.toLowerCase());
    converter.declare(scope, variable, 'any');
    final String value;
    switch (mechanism.prefix) {
      case 'enchantments':
        String raw = mechanism.value.toLowerCase();
        if (raw.startsWith('[') && raw.endsWith(']')) raw = raw.substring(1, raw.length - 1);
        final JObject levels = JObject();
        for (final String entry in raw.split(RegExp('[;|]'))) {
          final RegExpMatch? match = _enchantment.firstMatch(javaTrim(entry));
          if (match == null) return const _Converted.kept('enchantments need written names and levels');
          final int level = int.parse(match.group(2)!);
          if (level < 1 || level > 255) return const _Converted.kept('an enchantment level is 1 to 255');
          levels.addInt('minecraft:${match.group(1)}', level);
        }
        if (levels.length > 32) return const _Converted.kept('an item takes up to 32 enchantments');
        value = "put($variable, 'enchantments', ${expressions.constant(levels, scope, pending)})";
      case 'display':
        final _Result<_Expr> named = expressions.value(mechanism.value, scope, pending);
        if (named.failed) return _Converted.kept(named.reason!);
        value = "put($variable, 'name', ${_textual(named.value!)})";
      case 'lore':
        final _Result<_Expr> lines = expressions.value(mechanism.value, scope, pending);
        if (lines.failed) return _Converted.kept(lines.reason!);
        value = "put($variable, 'lore', ${lines.value!.kind == 'l' ? lines.value!.text : "split(${_textual(lines.value!)}, '|')"})";
      default:
        final _Result<_Expr> amount = expressions.value(mechanism.value, scope, pending);
        if (amount.failed) return _Converted.kept(amount.reason!);
        value = "put($variable, 'amount', int(${_numeric(amount.value!)}))";
    }
    if (value.length > _maximumExpression) return const _Converted.kept('expression longer than 4096 characters');
    return _Converted.of(<JObject>[
      _plain('set')
        ..addString('variable', variable)
        ..add('value', JObject()..addString('expression', value)),
    ]);
  }

  _Converted inventory(DenizenCommand command) {
    if (command.args.isEmpty || !command.args.first.isWord('open')) return const _Converted.kept('only inventory open has an Animus equivalent');
    String? destination;
    for (final DenizenArg arg in command.args.sublist(1)) {
      if (arg.prefix == 'd' || arg.prefix == 'destination') {
        destination = arg.value;
      } else if (arg.prefix == 'o' || arg.prefix == 'origin' || arg.prefix == 'slot') {
        return _Converted.kept('inventory open with ${arg.prefix}: has no Animus equivalent');
      } else if (!(arg.prefix == 'player' && _playerTarget(arg.value))) {
        return _Converted.kept('inventory argument ${_raw(arg)} has no Animus equivalent');
      }
    }
    if (destination == null) return const _Converted.kept('inventory open without a destination');
    String name = destination;
    if (name.toLowerCase().startsWith('<inventory[') && name.endsWith(']>')) name = name.substring(11, name.length - 2);
    final DenizenContainer? script = converter.containers[name.toLowerCase()];
    if (script == null || script.type != 'inventory') return const _Converted.kept('inventory open needs an inventory script by name');
    final String? gui = converter.guiId(script);
    if (gui == null) return _Converted.kept('inventory script ${script.name} did not convert to a GUI');
    return _Converted.of(<JObject>[actionNode('animus:open-gui', JObject()..addString('gui', gui))]);
  }
}
