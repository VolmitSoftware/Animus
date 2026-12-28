/// What a chest GUI shows, slot by slot, as the server lays it out: mask keys,
/// explicit slots over them, list cells over everything (wiki
/// animus/11-guis-holograms-menus) and the chosen variant's replacements. Each
/// cell records where its component is defined so a click edits it.
library;

import 'dart:math' as math;

import 'gui_expr.dart';
import 'gui_expression.dart';
import 'gui_json.dart';
import 'gui_text.dart';
import 'gui_validation.dart';
import 'gui_values.dart';
import 'window_item.dart';

enum ChestCellSource { empty, mask, slot, list, entry, control }

/// What one slot draws. [definition] is the path of the component (or shop
/// entry) in the document; null for empty cells and shop controls.
final class ChestCell {
  const ChestCell({
    required this.slot,
    required this.source,
    this.icon = const <String, Object?>{},
    this.item,
    this.definition,
    this.maskChar,
    this.hidden = false,
    this.label,
  });

  final int slot;
  final ChestCellSource source;

  /// The icon drawn: `item`, `count`, `name`, `lore`, `player`, `type`.
  final JsonMap icon;

  /// The item with its texts filled for the viewer; null for an empty slot.
  final WindowItem? item;
  final List<JsonStep>? definition;
  final String? maskChar;

  /// The component's `show` is false with sample data; the editor dims it.
  final bool hidden;

  /// A short marker for list cells and controls.
  final String? label;

  String? get itemId {
    if (asString(icon['type']) == 'playerHead') return 'minecraft:player_head';
    return asString(icon['item']);
  }

  /// This cell drawing [icon] instead, dimmed when [hidden].
  ChestCell copyWith({JsonMap? icon, WindowItem? item, bool? hidden}) => ChestCell(
    slot: slot,
    source: source,
    icon: icon ?? this.icon,
    item: item ?? this.item,
    definition: definition,
    maskChar: maskChar,
    hidden: hidden ?? this.hidden,
    label: label,
  );
}

/// A slot as people count them, from 1 at the top left; documents store it
/// from 0.
String slotLabel(int slot) => 'Slot ${slot + 1}';

final class ChestLayout {
  const ChestLayout({required this.width, required this.rows, required this.title, required this.cells, this.shownTitle = '', this.page = 0, this.pages = 1});

  final int width;
  final int rows;

  /// The raw title text (codes and holes not yet rendered).
  final String title;

  /// The title as the viewer reads it, coloured.
  final String shownTitle;
  final List<ChestCell> cells;

  /// The page of the list, from 0, and how many there are.
  final int page, pages;

  ChestCell cell(int slot) => cells[slot];
}

/// The `presentation` a variant replaces fields with, or the document.
JsonMap _presentation(JsonMap doc, int? variant) {
  if (variant == null) return doc;
  final JsonList variants = asList(doc['variants']);
  if (variant < 0 || variant >= variants.length) return doc;
  return asMap(asMap(variants[variant])['presentation']);
}

/// Where field [name] of the shown presentation lives: the variant when it
/// replaces the field, otherwise the document.
List<JsonStep> chestFieldOwner(JsonMap doc, int? variant, String name) {
  if (variant == null) return const <JsonStep>[];
  final JsonMap presentation = _presentation(doc, variant);
  return presentation.containsKey(name) ? <JsonStep>['variants', variant, 'presentation'] : const <JsonStep>[];
}

/// What a variant's replaced [field] starts as: a copy of the window's own,
/// with the mask one row per window row, each exactly the window's width.
Object? variantFieldStart(JsonMap doc, String field) {
  if (field != 'mask') return deepCopy(doc[field] ?? (field == 'title' ? '' : <String, Object?>{}));
  final (int width, int rows) = chestSize(asString(doc['resolution']));
  final JsonList mask = asList(doc['mask']);
  return <String>[for (int row = 0; row < rows; row++) (row < mask.length ? asString(mask[row]) ?? '' : '').padRight(width).substring(0, width)];
}

/// Whether a toggle shows its true side: its condition reads as the text it
/// waits for. A menu does not mind upper and lower case, a window does.
bool guiToggled(JsonMap toggle, GuiValues values, {bool ignoreCase = false}) {
  final String condition = asString(toggle['condition']) ?? 'false';
  final Object? value = values.value(condition);
  if (value == null) return values.assumed(condition);
  final String actual = previewStringify(value), expected = '${toggle['expectedValue'] ?? true}';
  return ignoreCase ? actual.toLowerCase() == values.text(expected).toLowerCase() : actual == expected;
}

/// The icon a component shows with sample data: a toggle shows its true or
/// false side.
JsonMap componentIcon(JsonMap component, {PExprScope? scope}) => _icon(component, GuiValues(scope ?? GuiSampleScope(), assumes: true));

JsonMap _icon(JsonMap component, GuiValues values) {
  if (asString(component['type']) != 'toggle') return asMap(component['icon']);
  return asMap(guiToggled(component, values) ? component['trueIcon'] : component['falseIcon']);
}

/// The variant a viewer sees, by its place in `variants`: the highest priority
/// that applies, the first of equals. Null for the window's own look.
int? chestVariant(JsonMap doc, GuiValues values) {
  int? chosen;
  int highest = 0;
  for (final (int index, Object? variant) in asList(doc['variants']).indexed) {
    final int priority = asInt(asMap(variant)['priority']) ?? 0;
    if ((chosen == null || priority > highest) && values.holds(asMap(variant)['when'] ?? false)) {
      chosen = index;
      highest = priority;
    }
  }
  return chosen;
}

/// The page, from 0, a click with [target] turns to: `next`, `prev` or the
/// number of a page, counted from 0 as well.
int chestTurned(String target, {required int page, required int pages}) {
  final int next = switch (target.toLowerCase()) {
    'next' => page + 1,
    'prev' || 'previous' => page - 1,
    _ => int.tryParse(target) ?? page,
  };
  return next.clamp(0, pages - 1);
}

/// What a host such as a shop draws into the list of a window instead of the
/// list's own entries.
typedef ChestFill = ({int count, ChestCell Function(int index, int slot) cell});

/// Lays out a chest GUI on [page] of its list, from 0. [variant] indexes
/// `variants` (null for the base), [listEntries] is how many entries the list
/// preview fills. [values] are the viewer's, those of the sample by default.
ChestLayout layoutChest(JsonMap doc, {int? variant, int listEntries = 1 << 20, GuiValues? values, int page = 0, ChestFill? fill}) {
  final (int width, int rows) = chestSize(asString(doc['resolution']));
  final JsonMap shown = _presentation(doc, variant);
  JsonMap pick(String name) => asMap(shown.containsKey(name) ? shown[name] : doc[name]);
  JsonList pickList(String name) => asList(shown.containsKey(name) ? shown[name] : doc[name]);
  final List<JsonStep> keysOwner = <JsonStep>[...chestFieldOwner(doc, variant, 'keys'), 'keys'];
  final List<JsonStep> slotsOwner = <JsonStep>[...chestFieldOwner(doc, variant, 'slots'), 'slots'];
  final JsonMap keys = pick('keys');
  final Map<int, String> slots = <int, String>{for (final String key in pick('slots').keys) ?int.tryParse(key): key};
  final JsonList mask = pickList('mask');
  final String title = asString(shown['title']) ?? asString(doc['title']) ?? '';
  final JsonMap list = asMap(doc['list']);
  final String? area = list['template'] is Map<String, Object?> ? asString(list['area']) : null;

  String? charAt(int slot) {
    final String? line = slot ~/ width < mask.length ? asString(mask[slot ~/ width]) : null;
    final int column = slot % width;
    return line != null && column < line.length && line[column] != ' ' ? line[column] : null;
  }

  final GuiValues given = values ?? GuiValues.sample();
  final List<int> areaSlots = <int>[
    for (int slot = 0; slot < width * rows; slot++)
      if (area != null && charAt(slot) == area) slot,
  ];
  final List<Object?> entries = area == null || fill != null
      ? const <Object?>[]
      : given.list(asString(list['source']) ?? '[]') ?? (given.assumes ? List<Object?>.filled(areaSlots.length, null) : const <Object?>[]);
  final int count = fill?.count ?? entries.length;
  final int size = asInt(list['pageSize']) ?? areaSlots.length;
  final int pages = size < 1 || count == 0 ? 1 : (count + size - 1) ~/ size;
  final int at = page.clamp(0, pages - 1);
  final GuiValues read = given.withLocal('page', at + 1.0).withLocal('pages', pages.toDouble());

  ChestCell draw(int slot, ChestCellSource source, JsonMap component, List<JsonStep> definition, {GuiValues? entry, String? label}) {
    final GuiValues own = entry ?? read;
    final JsonMap icon = _icon(component, own);
    return ChestCell(
      slot: slot,
      source: source,
      icon: entry == null || icon['name'] is! String ? icon : <String, Object?>{...icon, 'name': own.text(icon['name']! as String)},
      item: WindowItem.of(icon, own),
      definition: definition,
      maskChar: charAt(slot),
      hidden: !own.holds(component['show']),
      label: label,
    );
  }

  final List<ChestCell> cells = <ChestCell>[
    for (int slot = 0; slot < width * rows; slot++)
      if (pick('slots')[slots[slot]] case final JsonMap explicit)
        draw(slot, ChestCellSource.slot, explicit, <JsonStep>[...slotsOwner, slots[slot]!])
      else if (keys[charAt(slot)] case final JsonMap keyed)
        draw(slot, ChestCellSource.mask, keyed, <JsonStep>[...keysOwner, charAt(slot)!])
      else
        ChestCell(slot: slot, source: ChestCellSource.empty, maskChar: charAt(slot)),
  ];
  final int filled = <int>[areaSlots.length, size, count - at * size, listEntries].reduce(math.min);
  for (int index = 0; index < filled; index++) {
    if (fill != null) {
      cells[areaSlots[index]] = fill.cell(at * size + index, areaSlots[index]);
      continue;
    }
    final Object? entry = entries[at * size + index];
    cells[areaSlots[index]] = draw(
      areaSlots[index],
      ChestCellSource.list,
      asMap(list['template']),
      const <JsonStep>['list', 'template'],
      entry: read.withLocal(asString(list['var']) ?? 'entry', entry),
      label: '${index + 1}',
    );
  }
  return ChestLayout(width: width, rows: rows, title: title, shownTitle: guiColorize(read.text(title)), cells: cells, page: at, pages: pages);
}
