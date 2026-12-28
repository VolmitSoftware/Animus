/// Books, items and inventories.
part of 'denizen_converter.dart';

extension _Containers on _Converter {
  // ---- Books, items and inventories ----

  /// A book script as an `animus:give-book` action, or the reason it has none.
  _Result<JObject> bookAction(DenizenContainer book, _Scope scope, _Pending pending) {
    final _Action action = _Action();
    for (final String field in <String>['title', 'author']) {
      final String? value = book.body.text(field);
      if (value == null) return _Result<JObject>.fail('book script without a $field');
      final _Result<_Text> text = expressions.text(value, scope, pending, false, 0);
      if (text.failed) return _Result<JObject>.fail(text.reason!);
      if (!text.value!.isDynamic && text.value!.literal!.length > 32) return _Result<JObject>.fail('book $field longer than 32 characters');
      // A signed book needs a visible title and author, so a blank one (often <&sp>) falls back to the script name or Server.
      if (!text.value!.isDynamic && text.value!.literal!.trim().isEmpty) {
        action.put(field, JString(field == 'title' ? book.name.substring(0, book.name.length < 32 ? book.name.length : 32) : _blankBookAuthor));
      } else {
        action.text(field, text.value!);
      }
    }
    final DenizenNode? pages = book.body.get('text');
    if (pages is! DenizenSequence || pages.items.isEmpty) return const _Result<JObject>.fail('book script without text pages');
    if (pages.items.length > 50) return const _Result<JObject>.fail('book with more than 50 pages');
    final JArray list = JArray();
    for (int index = 0; index < pages.items.length; index++) {
      final _Result<_Text> text = expressions.text(pages.items[index].text, scope, pending, false, 0);
      if (text.failed) return _Result<JObject>.fail(text.reason!);
      if (!text.value!.isDynamic) {
        if (text.value!.literal!.length > 1024) return const _Result<JObject>.fail('book page longer than 1024 characters');
        list.addString(text.value!.literal!);
      } else {
        list.add(JNull.instance);
        action.templates.addString('/pages/$index', text.value!.template);
      }
    }
    action.put('pages', list);
    return _Result<JObject>.ok(action.node('animus:give-book'));
  }

  JObject? book(DenizenContainer book, _Scope scope, _Pending pending) {
    final _Result<JObject> action = bookAction(book, scope, pending);
    return action.failed ? null : action.value;
  }

  void bookContainer(DenizenContainer container, SplayTreeMap<String, String> documents) {
    final _Doc doc = _Doc(true);
    final _Scope scope = _Scope.of(doc, true, container, null, -1, const <String, String>{});
    final _Pending pending = _Pending();
    final _Result<JObject> action = bookAction(container, scope, pending);
    if (action.failed) {
      preserveContainer(container, action.reason!);
      return;
    }
    doc.routines['main'] = _sequence(<JObject>[...pending.steps, action.value!]);
    record(container, container.line, 'container', 'book', container.name, true, '');
    otherKeys(container, <String>['type', 'title', 'author', 'signed', 'text', 'debug'], 'book');
    document(behaviorId('book', container), doc, container, JArray(), documents);
  }

  /// Fills a give-item action from an item script with only a material, a display name and lore; otherwise the reason.
  String? itemScript(DenizenContainer item, _Action action, _Scope scope, _Pending pending) {
    for (final DenizenEntry entry in item.body.entries) {
      if (!_itemKeys.contains(entry.key.toLowerCase())) return 'item script ${item.name} sets ${entry.key}, which Animus items lack';
    }
    final String? written = item.body.text('material');
    final String? material = written == null ? null : commands.material(written);
    if (material == null) return 'item script ${item.name} has no plain material';
    action.put('item', JString(material));
    final String? name = item.body.text('display name');
    if (name != null) {
      final _Result<_Text> text = expressions.text(name, scope, pending, false, 0);
      if (text.failed) return text.reason;
      action.text('name', text.value!);
    }
    final DenizenNode? lore = item.body.get('lore');
    if (lore != null) {
      if (lore is! DenizenSequence || lore.items.length > 16) return 'item lore must be a list of up to 16 lines';
      final JArray list = JArray();
      for (final DenizenItem line in lore.items) {
        final _Result<_Text> text = expressions.text(line.text, scope, pending, false, 0);
        if (text.failed) return text.reason;
        if (text.value!.isDynamic) return 'item lore with tags has no Animus equivalent';
        list.addString(text.value!.literal!);
      }
      action.put('lore', list);
    }
    return null;
  }

  void itemContainer(DenizenContainer container) {
    final String? problem =
        itemScript(container, _Action(), _Scope.of(_Doc(false), false, container, null, -1, const <String, String>{}), _Pending());
    if (problem != null) {
      record(container, container.line, 'container', 'item', container.name, false, '$problem; only give converts item scripts');
    } else {
      record(container, container.line, 'container', 'item', container.name, true, '');
    }
  }

  String? guiId(DenizenContainer inventory) {
    final String slugged = slug(inventory.name);
    return guis.containsKey(slugged) ? '$_namespace:$slugged' : null;
  }

  /// An inventory script as a chest GUI: its title, size and fixed items as a mask of decoration keys.
  void inventoryContainer(DenizenContainer container) {
    final _Scope scope = _Scope.of(_Doc(false), true, container, null, -1, const <String, String>{});
    final _Pending pending = _Pending();
    final String type = javaTrim(container.body.text('inventory') ?? 'chest').toLowerCase();
    int width = 9;
    int rows;
    String? resolution;
    switch (type) {
      case 'chest':
        resolution = null;
      case 'hopper':
        width = 5;
        resolution = '5x1';
      case 'dropper':
      case 'dispenser':
        width = 3;
        resolution = '3x3';
      default:
        preserveContainer(container, 'inventory type $type has no Animus chest GUI');
        return;
    }
    final DenizenNode? slots = container.body.get('slots');
    final List<List<String>> lines = <List<String>>[];
    if (slots != null) {
      if (slots is! DenizenSequence) {
        preserveContainer(container, 'slots is not a list of rows');
        return;
      }
      for (final DenizenItem line in slots.items) {
        final List<String>? cells = _cells(line.text);
        if (cells == null || cells.length > width) {
          preserveContainer(container, 'slot row ${line.text} is not up to $width [item] cells');
          return;
        }
        lines.add(cells);
      }
    }
    if (resolution == null) {
      final String? size = container.body.text('size');
      rows = lines.length > 1 ? lines.length : 1;
      if (size != null) {
        final String trimmed = javaTrim(size);
        if (!_full('[0-9]{1,2}', trimmed) || int.parse(trimmed) % 9 != 0 || int.parse(trimmed) < 9 || int.parse(trimmed) > 54) {
          preserveContainer(container, 'size $size is not 9 to 54 in rows of 9');
          return;
        }
        rows = int.parse(trimmed) ~/ 9;
      } else if (lines.isEmpty) {
        rows = 3;
      }
      if (lines.length > rows) {
        preserveContainer(container, 'more slot rows than the size holds');
        return;
      }
      if (rows > 6) {
        preserveContainer(container, 'more than 6 rows');
        return;
      }
      resolution = '9x$rows';
    } else if (lines.length > (width == 5 ? 1 : 3)) {
      preserveContainer(container, 'more slot rows than a $type holds');
      return;
    }
    final SplayTreeMap<String, String> definitions = SplayTreeMap<String, String>();
    final DenizenNode? defined = container.body.get('definitions');
    if (defined is DenizenMapping) {
      for (final DenizenEntry entry in defined.entries) {
        final DenizenNode value = entry.value;
        if (value is DenizenScalar) definitions[entry.key.toLowerCase()] = value.text;
      }
    }
    final LinkedHashMap<String, String> keys = LinkedHashMap<String, String>();
    final JObject keyObjects = JObject();
    final JArray mask = JArray();
    for (final List<String> line in lines) {
      final StringBuffer row = StringBuffer();
      for (final String cell in line) {
        final String value = javaTrim(definitions[cell.toLowerCase()] ?? cell);
        if (value.isEmpty || value.toLowerCase() == 'air') {
          row.write(' ');
          continue;
        }
        final _Result<JObject> icon = this.icon(value, scope, pending);
        if (icon.failed) {
          preserveContainer(container, icon.reason!);
          return;
        }
        final String text = icon.value!.toString();
        if (!keys.containsKey(text)) {
          if (keys.length >= _keyCharacters.length) {
            preserveContainer(container, 'more distinct items than mask keys');
            return;
          }
          final String key = _keyCharacters[keys.length];
          keys[text] = key;
          keyObjects.add(
              key,
              JObject()
                ..addString('type', 'decoration')
                ..add('icon', icon.value));
        }
        row.write(keys[text]);
      }
      while (row.length < width) {
        row.write(' ');
      }
      mask.addString(row.toString());
    }
    final int height = int.parse(resolution.substring(resolution.indexOf('x') + 1));
    while (mask.isNotEmpty && mask.length < height) {
      mask.addString(' ' * width);
    }
    final JObject gui = JObject()
      ..addInt('schemaVersion', 1)
      ..addInt('revision', 1);
    final String? title = container.body.text('title');
    if (title != null) {
      final _Result<_Text> text = expressions.text(title, scope, pending, false, 0);
      if (text.failed) {
        preserveContainer(container, 'title: ${text.reason}');
        return;
      }
      if (text.value!.isDynamic) {
        preserveContainer(container, 'a title with tags has no chest GUI equivalent');
        return;
      }
      gui.addString('title', text.value!.literal!);
    }
    gui.addString('resolution', resolution);
    if (mask.isNotEmpty) {
      gui
        ..add('mask', mask)
        ..add('keys', keyObjects);
    }
    if (pending.steps.isNotEmpty) {
      preserveContainer(container, 'inventory items read map constants or procedures');
      return;
    }
    record(container, container.line, 'container', 'inventory', container.name, true, '');
    for (final DenizenEntry entry in container.body.entries) {
      final String key = entry.key.toLowerCase();
      if (<String>['type', 'inventory', 'title', 'size', 'slots', 'definitions', 'debug'].contains(key)) continue;
      final DenizenNode value = entry.value;
      if (key == 'gui' && value is DenizenScalar && javaTrim(value.text).toLowerCase() == 'true') continue;
      final String reason = switch (key) {
        'gui' => 'gui: false lets players move items; Animus windows never let items move',
        'procedural items' => 'procedural items run a script to fill slots; Animus chest GUIs draw fixed items',
        _ => 'inventory setting $key has no Animus equivalent',
      };
      record(container, entry.line, 'event', key, entry.key, false, reason);
    }
    guis[slug(container.name)] = writeJson(gui);
  }

  /// A GUI icon: a material, a material with `[quantity=n]`, or a simple item script.
  _Result<JObject> icon(String value, _Scope scope, _Pending pending) {
    String name = value;
    int count = 1;
    if (name.endsWith(']') && name.contains('[')) {
      final String properties = name.substring(name.indexOf('[') + 1, name.length - 1);
      name = name.substring(0, name.indexOf('['));
      if (!_full('quantity=[0-9]{1,2}', properties.toLowerCase())) return _Result<JObject>.fail('item property $properties has no chest GUI equivalent');
      count = int.parse(properties.substring(9));
      if (count < 1 || count > 64) return const _Result<JObject>.fail('item quantity must be from 1 to 64');
    }
    final JObject icon = JObject()..addString('type', 'item');
    final DenizenContainer? script = containers[name.toLowerCase()];
    if (script != null && script.type == 'item') {
      final _Action action = _Action();
      final String? problem = itemScript(script, action, scope, pending);
      if (problem != null) return _Result<JObject>.fail(problem);
      if (action.templates.isNotEmpty) return _Result<JObject>.fail('item script ${script.name} has a name with tags');
      icon.add('item', action.arguments.get('item'));
      if (count > 1) icon.addInt('count', count);
      if (action.arguments.has('name')) icon.add('name', action.arguments.get('name'));
      if (action.arguments.has('lore')) icon.add('lore', action.arguments.get('lore'));
      return _Result<JObject>.ok(icon);
    }
    final String? material = commands.material(name);
    if (material == null) return _Result<JObject>.fail('slot item $value is not a material or a simple item script');
    icon.addString('item', material);
    if (count > 1) icon.addInt('count', count);
    return _Result<JObject>.ok(icon);
  }
}
