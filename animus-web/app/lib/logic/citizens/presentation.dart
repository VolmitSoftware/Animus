/// Port of core's `CitizensPresentation`: equipment, inventory, hologram, pose, armor stand, facing, owner and nameplate.
library;

import '../../mc/npc/mc_text.dart';
import '../../mc/npc/npc_look.dart' show NpcSlot, mcDrawnSlots;
import '../gui/gui_text.dart';
import '../npc/npc_appearance.dart' show poseAvailable;
import 'citizens_items.dart';
import 'field_notes.dart';
import 'java_json.dart';
import 'java_lang.dart';
import 'runtime_behaviors.dart' show listEntries;

part 'presentation_poses.dart';

const int maxText = 256;
const int maxLines = 16;
const int maxInventorySize = 72;
const int maxItemCount = 99;
const int maxImportedBytes = 16384;

/// `EquipmentSlot` keys in enum order.
const List<String> equipmentSlots = <String>['main_hand', 'off_hand', 'head', 'chest', 'legs', 'feet', 'body', 'saddle'];

const Map<String, String> _slots = <String, String>{
  'hand': 'main_hand',
  'off_hand': 'off_hand',
  'helmet': 'head',
  'chestplate': 'chest',
  'leggings': 'legs',
  'boots': 'feet',
  'body': 'body',
  'saddle': 'saddle',
};
const Set<String> _itemBasics = <String>{'type', 'type_key', 'type_namespace', 'id', 'amount', 'durability', 'data'};
/// Citizens renderer settings per hologram line, with the Animus hologram field each becomes.
const Map<String, String> _renderer = <String, String>{
  'billboard': 'billboard', 'seeThrough': 'seeThrough', 'shadowed': 'shadowed', 'interpolationDelay': 'interpolationDelay', //
  'interpolationDuration': 'interpolationDuration',
};
const Set<String> _billboards = <String>{'center', 'fixed', 'vertical', 'horizontal'};
const double _maxLineHeight = 4;
const double _maxMargin = 4;
const double _maxViewRange = 512;
const int _maxInterpolation = 1200;
const int _maxComponents = 4096;
const List<String> _standParts = <String>['head', 'body', 'leftArm', 'rightArm', 'leftLeg', 'rightLeg'];

final RegExp _itemId = RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$');

/// `NpcItem.validId`.
bool validItemId(String? id) => id != null && id.length <= 128 && _itemId.hasMatch(id);

class Facing {
  const Facing(this.yaw, this.pitch);

  final double yaw;
  final double pitch;
}

class PresentationResult {
  const PresentationResult(this.fields, this.facing, this.warnings, this.converted, this.notes);

  final JObject fields;
  final Facing? facing;
  final List<String> warnings;
  final Set<String> converted;
  final Map<String, FieldNote> notes;
}

PresentationResult mapPresentation(String type, JObject traits, JObject record) {
  final _Presentation mapping = _Presentation(type, traits, record);
  mapping.equipment();
  mapping.inventory();
  mapping.hologram();
  mapping.pose();
  mapping.sleep();
  mapping.contents();
  mapping.armorStand();
  mapping.facingFromPoses();
  mapping.owner();
  mapping.nameplate();
  final List<String> sorted = List<String>.of(mapping.warnings)..sort();
  return PresentationResult(mapping.fields.deepCopy(), mapping.facing, sorted, Set<String>.of(mapping.converted), Map<String, FieldNote>.of(mapping.notes));
}

/// `BodyVariant.ID`.
final RegExp _id = RegExp(r'^([a-z0-9_.-]+:)?[a-z0-9_./-]+$');

/// A Minecraft account name, as Citizens' owner trait saved it before it saved UUIDs.
final RegExp citizensPlayerName = RegExp(r'^[A-Za-z0-9_]{1,16}$');

/// `CitizensImporter.resolveOwner`: gives an owner trait that names its player the UUID [players] knows for that name.
/// [players] is keyed by lowercase name.
void resolveCitizensOwner(JObject traits, Map<String, String> players) {
  final JElement? found = traits.get('owner');
  if (players.isEmpty || found is! JObject) return;
  final JElement? uuid = found.get('uuid');
  if (uuid is JPrimitive && canonicalUuid(uuid.asString)) return;
  final JElement? named = found.get('owner');
  if (named is! JPrimitive || !citizensPlayerName.hasMatch(named.asString)) return;
  final String? known = players[javaLower(named.asString)];
  if (known != null) found.addString('uuid', known);
}

bool? _bool(JElement? value) {
  if (value is! JPrimitive) return null;
  if (value is JBool) return value.value;
  final String text = value.asString;
  return text == 'true' ? true : (text == 'false' ? false : null);
}

bool _flag(JObject object, String key, bool fallback) => _bool(object.get(key)) ?? fallback;

double? _number(JElement? value) {
  if (value is! JPrimitive) return null;
  try {
    final double number = javaParseDouble(value.asString);
    return number.isFinite ? number : null;
  } on FormatException {
    return null;
  }
}

BigInt _integer(JElement? value, int fallback) {
  final double? number = _number(value);
  return number == null ? BigInt.from(fallback) : javaDoubleToLong(number.floorToDouble());
}

class _Presentation {
  _Presentation(this.type, this.traits, this.record);

  final String type;
  final JObject traits;
  final JObject record;
  final JObject fields = JObject();
  final List<String> warnings = <String>[];
  final Set<String> converted = <String>{};
  final Map<String, FieldNote> notes = <String, FieldNote>{};
  Facing? facing;

  void equipment() {
    final JObject? equipment = objectOf(traits.get('equipment'));
    if (equipment == null) {
      final Map<String, JObject> shown = <String, JObject>{};
      _horse(shown);
      _store(shown);
      return;
    }
    final Map<String, JObject> shown = <String, JObject>{};
    for (final MapEntry<String, JElement> entry in equipment.entries) {
      final String key = entry.key;
      final String path = '/traits/equipment/$key';
      final bool cosmetic = key.startsWith('cosmetic_');
      final String realKey = cosmetic ? key.substring('cosmetic_'.length) : key;
      final String? slot = _slots[realKey];
      if (slot == null) {
        warnings.add('$path: unknown Citizens equipment slot; kept for review');
        continue;
      }
      if (!cosmetic &&
          equipment.has('cosmetic_$key') &&
          _item(equipment.get('cosmetic_$key'), '/traits/equipment/cosmetic_$key', <String>[], <String>{}) != null) {
        continue;
      }
      final JObject? item = _shown(entry.value, path, slot);
      if (item == null) continue;
      if (cosmetic) warnings.add('$path: cosmetic item shown in $slot${equipment.has(realKey) ? ' instead of /traits/equipment/$realKey' : ''}');
      shown[slot] = item;
    }
    _horse(shown);
    _store(shown);
  }

  void _store(Map<String, JObject> shown) {
    if (shown.isEmpty) return;
    final JObject result = JObject();
    for (final String slot in equipmentSlots) {
      final JObject? item = shown[slot];
      if (item != null) result.add(slot, item);
    }
    fields.add('equipment', result);
  }

  /// A horse's saddle and armour from HorseModifiers fill the saddle and body slots that Equipment left empty.
  void _horse(Map<String, JObject> shown) {
    final bool? saddled = _bool(traits.get('saddle'));
    if (saddled == true && !shown.containsKey('saddle')) {
      final JObject saddle = JObject()
        ..addString('id', 'minecraft:saddle')
        ..addInt('count', 1);
      if (mcDrawnSlots(type).contains(NpcSlot.saddle)) {
        shown['saddle'] = saddle;
        converted.add('/traits/saddle');
      } else {
        notes['/traits/saddle'] = FieldNote(unsupportedPreserved, 'a $type body does not show a saddle');
      }
    } else if (saddled != null) {
      converted.add('/traits/saddle');
    }
    final JObject? horse = objectOf(traits.get('horsemodifiers'));
    if (horse == null) return;
    for (final MapEntry<String, String> part in const <MapEntry<String, String>>[MapEntry<String, String>('saddle', 'saddle'), MapEntry<String, String>('armor', 'body')]) {
      if (!horse.has(part.key) || horse.get(part.key)!.isNull) continue;
      final String path = '/traits/horsemodifiers/${part.key}';
      if (shown.containsKey(part.value)) {
        notes[path] = const FieldNote(unsupportedPreserved, 'the Equipment trait already fills this slot');
        continue;
      }
      final JObject? item = _shown(horse.get(part.key), path, part.value);
      if (item != null) shown[part.value] = item;
    }
  }

  /// The item for [slot], or null with the item kept when this body does not show that slot.
  JObject? _shown(JElement? value, String path, String slot) {
    final List<String> problems = <String>[];
    final Set<String> paths = <String>{};
    final JObject? item = _item(value, path, problems, paths);
    if (item != null && !mcDrawnSlots(type).map((NpcSlot drawn) => drawn.key).contains(slot)) {
      notes[path] = FieldNote(unsupportedPreserved, 'a $type body does not show the $slot slot');
      return null;
    }
    warnings.addAll(problems);
    converted.addAll(paths);
    return item;
  }

  void inventory() {
    final JElement? declared = traits.get('inventory');
    if (declared is! JObject && declared is! JArray) return;
    final List<MapEntry<String, JElement>> entries = declared is JArray
        ? <MapEntry<String, JElement>>[for (int i = 0; i < declared.length; i++) MapEntry<String, JElement>('$i', declared[i])]
        : (declared! as JObject).entries.toList();
    final Map<int, JObject> slots = <int, JObject>{};
    for (final MapEntry<String, JElement> entry in entries) {
      final String path = '/traits/inventory/${entry.key}';
      if (entry.value.isNull) {
        converted.add(path);
        continue;
      }
      if (!RegExp(r'^(?:0|[1-9][0-9]{0,3})$').hasMatch(entry.key)) {
        warnings.add('$path: not a slot number; kept for review');
        continue;
      }
      final int slot = int.parse(entry.key);
      if (slot >= maxInventorySize) {
        warnings.add('$path: slot outside 0..${maxInventorySize - 1}; kept for review');
        continue;
      }
      final JObject? item = _item(entry.value, path, warnings, converted);
      if (item != null) slots[slot] = item;
    }
    if (slots.isEmpty) return;
    final List<int> order = slots.keys.toList()..sort();
    final JObject contents = JObject();
    for (final int slot in order) {
      contents.add('$slot', slots[slot]);
    }
    final JObject result = JObject();
    final int size = (order.last ~/ 9 + 1) * 9;
    result.addInt('size', size < 9 ? 9 : size);
    result.add('slots', contents);
    fields.add('inventory', result);
  }

  JObject? _item(JElement? value, String path, List<String> problems, Set<String> paths) {
    final JObject? source = objectOf(value);
    if (source == null) {
      problems.add('$path: item is not a mapping; kept for review');
      return null;
    }
    String? raw;
    if (scalarText(source.get('type_key')) != null) {
      raw = '${scalarText(source.get('type_namespace')) ?? 'minecraft'}:${scalarText(source.get('type_key'))}';
    } else {
      raw = scalarText(source.get('type')) ?? scalarText(source.get('id'));
    }
    if (raw == null) {
      problems.add('$path: item has no type; kept for review');
      return null;
    }
    String id = javaLower(raw);
    if (!id.contains(':')) id = 'minecraft:$id';
    if (id == 'minecraft:air') return null;
    if (!validItemId(id)) {
      problems.add('$path: item type is not a namespaced id; kept for review');
      return null;
    }
    BigInt count = _integer(source.get('amount'), 1);
    if (count < BigInt.one) {
      problems.add('$path: item count below 1; kept for review');
      return null;
    }
    if (count > BigInt.from(maxItemCount)) {
      problems.add('$path: count $count shown as $maxItemCount');
      count = BigInt.from(maxItemCount);
    }
    final JObject item = JObject();
    item.addString('id', id);
    item.addBig('count', count);
    final BigInt damage = _integer(source.has('durability') ? source.get('durability') : source.get('data'), 0);
    final ItemMetaResult meta = readCitizensItem(source, damage);
    bool shown = true;
    if (meta.components != null && meta.components!.length > _maxComponents) {
      notes['$path/meta'] = const FieldNote(requiresReview, "the item's components are longer than $_maxComponents characters; the item shows without them");
      shown = false;
    } else if (meta.components != null) {
      item.addString('components', meta.components!);
    }
    final List<String> other = <String>[
      for (final String key in source.keys)
        if (!_itemBasics.contains(key) && key != 'meta' && key != 'editable_components') key,
    ]..sort();
    if (source.has('meta')) {
      if (!meta.readable) {
        notes['$path/meta'] = const FieldNote(requiresReview, 'the item meta could not be read; the item shows without it');
        problems.add("$path: the item's name, enchantments and other data could not be read, so it shows as a plain $id; set the item again in the editor if it matters");
      } else if (meta.unmapped.isNotEmpty) {
        final List<String> keys = meta.unmapped.toList()..sort();
        notes['$path/meta'] = FieldNote(requiresReview, "item meta ${keys.join(', ')} has no item component here; kept in the item's imported data");
      } else if (shown) {
        paths.add('$path/meta');
      }
    }
    if (source.has('editable_components')) {
      notes['$path/editable_components'] = const FieldNote(statusConverted, "Citizens' copy of the item name and lore, read with the meta");
    }
    for (final String key in other) {
      notes['$path/${pointerKey(key)}'] = FieldNote(requiresReview, "item field $key has no item component here; kept in the item's imported data");
    }
    if (other.isNotEmpty || !meta.readable || meta.unmapped.isNotEmpty || !shown) {
      if (javaUtf8(writeJson(source)).length <= maxImportedBytes) item.add('imported', source.deepCopy());
    }
    for (final String key in source.keys) {
      if (_itemBasics.contains(key)) paths.add('$path/$key');
    }
    return item;
  }

  /// Citizens keeps hologram lines bottom-up; Animus lists them top-down, so the order is reversed. Citizens draws
  /// every line as its own entity, so each starts unstyled; lines sharing one Animus display carry a style down, so a
  /// line that would take one on from the lines above starts with `&r`.
  void hologram() {
    final JObject? hologram = objectOf(traits.get('hologramtrait'));
    if (hologram == null) return;
    const String base = '/traits/hologramtrait';
    final List<MapEntry<String, JElement>> entries = listEntries(hologram.get('lines'));
    final JArray lines = JArray();
    final JObject style = JObject();
    JObject? first;
    final List<JElement> shown = <JElement>[];
    final List<String> shownPaths = <String>[];
    for (final MapEntry<String, JElement> entry in entries) {
      final String path = '$base/lines/${pointerKey(entry.key)}';
      String? line = scalarText(entry.value);
      String linePath = path;
      final JObject? structured = objectOf(entry.value);
      double top = 0;
      double bottom = 0;
      if (structured != null) {
        final String key = structured.has('text') ? 'text' : '';
        line = scalarText(structured.get(key));
        linePath = '$path/$key';
        final JObject? margin = objectOf(structured.get('margin'));
        if (margin != null) {
          final double? t = _number(margin.get('top'));
          final double? b = _number(margin.get('bottom'));
          if (t != null) {
            top = _clampMargin(t, '$path/margin/top');
            converted.add('$path/margin/top');
          }
          if (b != null) {
            bottom = _clampMargin(b, '$path/margin/bottom');
            converted.add('$path/margin/bottom');
          }
        }
        final JObject? renderer = objectOf(structured.get('renderer'));
        if (renderer != null) {
          first ??= renderer;
          for (final MapEntry<String, JElement> setting in renderer.entries) {
            final String at = '$path/renderer/${pointerKey(setting.key)}';
            if (!_renderer.containsKey(setting.key)) {
              notes[at] = FieldNote(requiresReview, 'renderer setting ${setting.key} has no hologram equivalent');
              continue;
            }
            if (identical(renderer, first)) continue;
            if (_sameJson(setting.value, first.get(setting.key))) {
              converted.add(at);
            } else {
              notes[at] = FieldNote(requiresReview, "every hologram line shares one style; the bottom line's ${setting.key} is used");
            }
          }
        }
        for (final String field in structured.keys) {
          if (field != 'text' && field != '' && field != 'margin' && field != 'renderer') {
            notes['$path/${pointerKey(field)}'] = FieldNote(requiresReview, 'line setting $field has no hologram equivalent');
          }
        }
      }
      if (line == null) {
        warnings.add('$path: the line has no text and was left out; add it in the editor if it is needed');
        continue;
      }
      if (lines.length == maxLines) {
        warnings.add('$base/lines: only the bottom $maxLines lines are shown; move the others into fewer lines');
        break;
      }
      final String cleaned = _fit(String.fromCharCodes(line.runes.map((int point) => javaIsIsoControl(point) ? 0x20 : point)), path);
      if (top != 0 || bottom != 0) {
        final JObject object = JObject()..addString('text', cleaned);
        if (top != 0) object.addDouble('marginTop', top);
        if (bottom != 0) object.addDouble('marginBottom', bottom);
        shown.add(object);
      } else {
        shown.add(JString(cleaned));
      }
      shownPaths.add(path);
      lines.addString(cleaned);
      converted.add(linePath);
    }
    if (first != null) {
      final String index = entries[_firstIndex(entries)].key;
      for (final MapEntry<String, JElement> setting in first.entries) {
        final String? field = _renderer[setting.key];
        if (field == null) continue;
        final String at = '$base/lines/$index/renderer/${pointerKey(setting.key)}';
        final JElement value = setting.value;
        if (field == 'billboard') {
          final String billboard = scalarText(value) == null ? '' : javaLower(scalarText(value)!);
          if (!_billboards.contains(billboard)) {
            notes[at] = FieldNote(requiresReview, 'billboard ${scalarText(value)} is not one Animus knows');
            continue;
          }
          if (billboard != 'center') style.addString('billboard', billboard);
        } else if (field.startsWith('interpolation')) {
          final double? ticks = _number(value);
          if (ticks == null) continue;
          BigInt whole = javaDoubleToLong(ticks.floorToDouble());
          if (whole < BigInt.zero) whole = BigInt.zero;
          if (whole > BigInt.from(_maxInterpolation)) whole = BigInt.from(_maxInterpolation);
          if (whole != BigInt.zero) style.addBig(field, whole);
        } else {
          final bool? flag = _bool(value);
          if (flag == null) continue;
          if (flag) style.addBool(field, true);
        }
        converted.add(at);
      }
    }
    final double? height = _number(hologram.get('lineHeight'));
    if (height != null) {
      if (height >= 0 && height <= _maxLineHeight) {
        style.addDouble('lineHeight', height);
      } else if (height >= 0) {
        style.addDouble('lineHeight', _maxLineHeight);
        warnings.add('$base/lineHeight: lines more than 4 blocks apart became 4 apart; lower lineHeight in the editor if that matters');
      }
      converted.add('$base/lineHeight');
    }
    final double? range = _number(hologram.get('viewRange'));
    if (range != null) {
      if (range >= 1) style.addDouble('viewRange', range < _maxViewRange ? range : _maxViewRange);
      converted.add('$base/viewRange');
    }
    if (hologram.has('hologramUpdateRate')) {
      notes['$base/hologramUpdateRate'] = const FieldNote(statusConverted, 'Animus hologram text has no placeholders to refresh');
    }
    if (hologram.has('verticalViewRange')) {
      notes['$base/verticalViewRange'] = const FieldNote(requiresReview, 'holograms are hidden by distance only, not by height');
    }
    if (hologram.has('default_renderer')) {
      notes['$base/default_renderer'] = const FieldNote(requiresReview, 'Animus draws every hologram line as text');
    }
    if (lines.isEmpty) return;
    final bool ownDisplays = style.has('lineHeight') || shown.any((JElement line) => line.isObject);
    final JArray ordered = JArray();
    final List<String> above = <String>[];
    for (int index = shown.length - 1; index >= 0; index--) {
      JElement line = shown[index];
      if (!ownDisplays) {
        String text = (line as JString).value;
        if (_inherits(above, text)) line = JString(text = _fit('&r$text', shownPaths[index]));
        above.add(text);
      }
      ordered.add(line);
    }
    final JObject result = JObject()..add('lines', ordered);
    for (final MapEntry<String, JElement> entry in style.entries) {
      result.add(entry.key, entry.value);
    }
    fields.add('hologram', result);
  }

  /// Whether [line] under [above] in one text display draws differently from the same line on its own.
  static bool _inherits(List<String> above, String line) {
    if (above.isEmpty) return false;
    List<McTextRun> glyphs(String last) => <McTextRun>[
          for (final List<McTextRun> row in guiDisplayRows(<String>[...above, last], sample: false).last)
            for (final McTextRun run in row)
              for (final int point in run.text.runes)
                McTextRun(String.fromCharCode(point),
                    color: run.color, bold: run.bold, italic: run.italic, underlined: run.underlined, strikethrough: run.strikethrough, obfuscated: run.obfuscated),
        ];
    final List<McTextRun> carried = glyphs(line), alone = glyphs('&r$line');
    if (carried.length != alone.length) return true;
    for (int index = 0; index < carried.length; index++) {
      if (carried[index] != alone[index]) return true;
    }
    return false;
  }

  /// [text] cut to the longest hologram line, warning once for [path].
  String _fit(String text, String path) {
    if (text.length <= maxText) return text;
    final int unit = text.codeUnitAt(maxText - 1);
    final int end = unit >= 0xD800 && unit <= 0xDBFF ? maxText - 1 : maxText;
    final String warning = '$path: shortened to $maxText characters; shorten the line in the editor';
    if (!warnings.contains(warning)) warnings.add(warning);
    return text.substring(0, end);
  }

  double _clampMargin(double margin, String path) {
    if (margin.abs() <= _maxMargin) return margin;
    warnings.add('$path: margins beyond 4 blocks became 4; adjust the line in the editor if that matters');
    return margin < 0 ? -_maxMargin : _maxMargin;
  }

  static const List<String> _rotations = <String>[
    'none', 'clockwise_45', 'clockwise', 'clockwise_135', 'flipped', 'flipped_45', 'counter_clockwise', 'counter_clockwise_45', //
  ];

  /// What a block or item body shows: an item frame's item, rotation and
  /// facing, and the block or item Citizens keeps in the NPC's item metadata.
  void contents() {
    final JObject? frame = objectOf(traits.get('itemframe'));
    if (frame != null) {
      final String? field = type == 'minecraft:item_frame' ? 'itemFrame' : (type == 'minecraft:glow_item_frame' ? 'glowItemFrame' : null);
      if (field == null) {
        notes['/traits/itemframe'] = const FieldNote(unsupportedPreserved, 'applies only to item frame bodies, so Citizens did not show it either');
      } else {
        final JObject settings = JObject();
        if (frame.has('item') && !frame.get('item')!.isNull) {
          final JObject? item = _item(frame.get('item'), '/traits/itemframe/item', warnings, converted);
          if (item != null) settings.add('item', item);
        }
        final String rotation = (scalarText(frame.get('rotation')) ?? '').toLowerCase();
        if (_rotations.contains(rotation)) {
          if (_rotations.indexOf(rotation) > 0) settings.addInt('rotation', _rotations.indexOf(rotation));
          converted.add('/traits/itemframe/rotation');
        }
        final String facing = (scalarText(frame.get('facing')) ?? '').toLowerCase();
        if (const <String>['down', 'up', 'north', 'south', 'west', 'east'].contains(facing)) {
          settings.addString('facing', facing);
          converted.add('/traits/itemframe/facing');
        }
        if (frame.has('fixed')) notes['/traits/itemframe/fixed'] = const FieldNote(statusConverted, 'NPC frames never drop their item');
        if (settings.isNotEmpty) fields.add(field, settings);
      }
    }
    final JObject? metadata = objectOf(record.get('metadata'));
    final String? material = metadata == null ? null : scalarText(metadata.get('item-type-id'));
    if (material == null) return;
    const String path = '/metadata/item-type-id';
    String id = material.toLowerCase();
    if (!id.contains(':')) id = 'minecraft:$id';
    final String? key = switch (type) {
      'minecraft:falling_block' => 'fallingBlock',
      'minecraft:block_display' => 'blockDisplay',
      'minecraft:item_display' => 'itemDisplay',
      'minecraft:item' => 'droppedItem',
      _ => null,
    };
    if (key == null || !_id.hasMatch(id)) {
      notes[path] = FieldNote(unsupportedPreserved, key == null ? 'only block and item bodies show an item' : '$material is not an id');
      return;
    }
    final JObject settings = JObject();
    if (key == 'fallingBlock' || key == 'blockDisplay') {
      settings.addString('block', id);
    } else {
      final BigInt amount = _integer(metadata!.get('item-type-amount'), 1);
      final BigInt count = amount < BigInt.one ? BigInt.one : (amount > BigInt.from(maxItemCount) ? BigInt.from(maxItemCount) : amount);
      settings.add('item', JObject()
        ..addString('id', id)
        ..addBig('count', count));
      if (metadata.has('item-type-amount')) converted.add('/metadata/item-type-amount');
    }
    converted.add(path);
    if (metadata!.has('item-type-data')) notes['/metadata/item-type-data'] = const FieldNote(statusConverted, 'legacy data values have no meaning on current versions');
    fields.add(key, settings);
  }

  /// Citizens' owner trait: `uuid` names the player; older saves name them in `owner` instead, where `SERVER` means no
  /// player owns the NPC. A name becomes a UUID only when the import knew it ([resolveCitizensOwner]); otherwise it is
  /// kept for review.
  void owner() {
    final JObject? owner = objectOf(traits.get('owner'));
    if (owner == null) return;
    final String? uuid = scalarText(owner.get('uuid'));
    final String? named = scalarText(owner.get('owner'));
    if (canonicalUuid(uuid) || named != null && javaLower(named) == 'server' || canonicalUuid(named)) {
      if (canonicalUuid(uuid)) {
        fields.addString('owner', uuid!);
      } else if (canonicalUuid(named)) {
        fields.addString('owner', named!);
      }
      if (owner.has('uuid') && canonicalUuid(uuid)) converted.add('/traits/owner/uuid');
      if (named != null) converted.add('/traits/owner/owner');
      if (owner.has('uuid') && !canonicalUuid(uuid)) warnings.add('/traits/owner: no player UUID; kept for review');
      return;
    }
    if (named != null && citizensPlayerName.hasMatch(named)) {
      warnings.add('/traits/owner: player $named is not known on this server; kept for review');
    } else if (owner.has('uuid') || named != null) {
      warnings.add('/traits/owner: no player UUID; kept for review');
    }
  }

  void nameplate() {
    final JObject? metadata = objectOf(record.get('metadata'));
    if (metadata == null || !metadata.has('nameplate-visible')) return;
    final String value = javaLower(scalarText(metadata.get('nameplate-visible')) ?? '');
    if (value == 'false') {
      final JObject nameplate = JObject();
      nameplate.addBool('visible', false);
      fields.add('nameplate', nameplate);
      converted.add('/metadata/nameplate-visible');
    } else if (value == 'true') {
      converted.add('/metadata/nameplate-visible');
    } else {
      warnings.add('/metadata/nameplate-visible: ${value == 'hover' ? 'hover-only nameplates show always' : 'unknown value; kept for review'}');
    }
  }
}

/// `BigDecimal.valueOf(Math.toDegrees(radians) % 360).setScale(3, HALF_UP).doubleValue()`.
double _degrees(double radians) {
  final double degrees = javaToDegrees(radians).remainder(360);
  final JavaDecimal decimal = JavaDecimal.parse(javaDoubleToString(degrees))!;
  return double.parse(roundHalfUp(decimal, 3));
}

/// A decimal rounded half up to [scale] places, as plain text.
String roundHalfUp(JavaDecimal decimal, int scale) {
  BigInt unscaled = decimal.unscaled;
  final int shift = decimal.scale - scale;
  if (shift > 0) {
    final BigInt divisor = BigInt.from(10).pow(shift);
    final bool negative = unscaled.isNegative;
    final BigInt magnitude = unscaled.abs();
    BigInt quotient = magnitude ~/ divisor;
    if ((magnitude.remainder(divisor)) * BigInt.two >= divisor) quotient += BigInt.one;
    unscaled = negative ? -quotient : quotient;
  } else if (shift < 0) {
    unscaled *= BigInt.from(10).pow(-shift);
  }
  final bool negative = unscaled.isNegative;
  final String digits = unscaled.abs().toString().padLeft(scale + 1, '0');
  final String text = '${digits.substring(0, digits.length - scale)}.${digits.substring(digits.length - scale)}';
  return unscaled == BigInt.zero ? '0.0' : (negative ? '-$text' : text);
}

double roundThousandth(double value) => double.parse(roundHalfUp(JavaDecimal.parse(javaDoubleToString(value))!, 3));

int _firstIndex(List<MapEntry<String, JElement>> entries) {
  for (int index = 0; index < entries.length; index++) {
    final JObject? line = objectOf(entries[index].value);
    if (line != null && objectOf(line.get('renderer')) != null) return index;
  }
  return 0;
}

/// `JsonElement.equals` for the scalars a renderer setting holds: numbers by value, the rest by content.
bool _sameJson(JElement a, JElement? b) {
  if (b == null) return false;
  if (a is JNumber && b is JNumber) {
    if (a is JInt && b is JInt) return a.value == b.value;
    return a.asDouble == b.asDouble;
  }
  if (a is JPrimitive && b is JPrimitive) return a == b;
  return writeJson(a) == writeJson(b);
}
