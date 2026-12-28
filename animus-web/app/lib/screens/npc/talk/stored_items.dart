import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/item_slots.dart';
import '../../../logic/plural.dart';
import '../../../model/animus_document.dart';
import '../../../parts/form/choice_field.dart';
import '../../../parts/form/module_rows.dart' show modulePath;
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../parts/slots/slot_grid.dart';
import '../npc_values.dart';
import '../taken_line.dart';

const String _path = r'$.inventory', _size = r'$.inventory.size', _slots = r'$.inventory.slots';

/// The place that a problem or a search asked for, below [path].
String? _wantedIn(FileContext file, String path) {
  final String? wanted = file.wanted;
  if (wanted == null || !wanted.startsWith(file.full(path))) return null;
  return RegExp(r'^[.\["]*(\d+)').firstMatch(wanted.substring(file.full(path).length))?.group(1);
}

/// Items that an NPC keeps for behaviors and modules. Nobody sees them.
SettingGroup storedItemsGroup(FileContext file, NpcValues values) => SettingGroup(
      file,
      label: 'Stored items',
      paths: const <String>[_path],
      also: values,
      summary: () {
        final JsonMap inventory = asMap(values.json['inventory']);
        if (inventory.isEmpty) return 'None';
        return '${countOf(asMap(inventory['slots']).length, 'item')} in ${asInt(inventory['size']) ?? 0} slots';
      },
      rows: () => <Widget>[
        _SizeRow(file),
        if (file.at(_path) is JsonMap) _Inventory(file),
        ...TakenLine.of(values, _path, const <String>['inventory']),
      ],
    );

/// How many slots there are. None takes the inventory out.
class _SizeRow extends StatelessWidget implements SettingPlace {
  const _SizeRow(this.file);

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[_size];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        _size,
        control: (String id) => ChoiceField<int>(
          id: id,
          label: 'Slots',
          value: asInt(file.at(_size)) ?? 0,
          options: <Pick<int>>[const Pick<int>(0, 'None'), for (int size = 9; size <= 72; size += 9) Pick<int>(size, '$size')],
          onChanged: (int size) {
            final JsonMap now = asMap(file.latest.at(_path));
            if (size == 0) return file.remove(_path, step: 'remove stored items', toast: asMap(now['slots']).isEmpty ? null : 'Stored items removed');
            file.edit(_path, <String, Object?>{...now, 'size': size, 'slots': asMap(now['slots'])}, step: 'change slots');
          },
        ),
      );
}

class _Inventory extends StatelessWidget implements SettingPlace {
  const _Inventory(this.file);

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[_slots];

  @override
  Widget build(BuildContext context) {
    final JsonMap inventory = asMap(file.at(_path)), items = asMap(inventory['slots']);
    final int size = asInt(inventory['size']) ?? 0;
    JsonMap now() => asMap(file.latest.at(_path));
    return SlotGrid(
      label: 'Stored items',
      selected: _wantedIn(file, _slots),
      rowIdOf: (String id) => fieldIdOf(file, childPath(_slots, id)),
      cells: <SlotCell>[
        for (final int slot in inventoryGrid(inventory))
          if (slot < size || items.containsKey('$slot'))
            SlotCell(
              '$slot',
              // People count from one, and so do the problems.
              'Slot ${slot + 1}',
              column: slot % inventoryColumns,
              row: slot ~/ inventoryColumns,
              item: items['$slot'] is JsonMap ? asMap(items['$slot']) : null,
              problem: slot >= size ? 'Slot ${slot + 1} is past the size of $size' : _problem(file, childPath(_slots, '$slot')),
            ),
      ],
      onPut: (String id, JsonMap? item) => file.edit(_path, putInventoryItem(now(), int.parse(id), item), step: item == null ? 'empty a slot' : 'change stored items', coalesce: item == null ? null : '$_slots.$id'),
      onMove: (String from, String to) => file.edit(_path, swapInventorySlots(now(), int.parse(from), int.parse(to)), step: 'move an item'),
    );
  }
}

String? _problem(FileContext file, String path) => switch (file.problemsAt(path).firstOrNull) {
      null => null,
      final Diagnostic problem => problemWords(file, problem),
    };

final String hirePath = modulePath(hireModule);

/// The items that one hire costs. The file has them without gaps.
class HireItems extends StatelessWidget implements SettingPlace {
  const HireItems(this.file, {super.key});

  final FileContext file;

  String get _path => '$hirePath.items';

  @override
  Iterable<String> get places => <String>[_path];

  void _put(List<Object?> items, String step, {String? coalesce}) => file.edit(_path, items.isEmpty ? null : items, step: step, coalesce: coalesce);

  @override
  Widget build(BuildContext context) {
    final List<Object?> items = asList(file.at(_path));
    List<Object?> now() => asList(file.latest.at(_path));
    return SettingRow(
      file,
      _path,
      own: true,
      wide: true,
      named: false,
      control: (String _) => SlotGrid(
        label: 'Items of one hire',
        selected: _wantedIn(file, _path),
        rowIdOf: (String id) => fieldIdOf(file, '$_path[$id]'),
        cells: <SlotCell>[
          for (int at = 0; at < (items.length > hireItemLimit ? items.length : hireItemLimit); at++)
            SlotCell('$at', 'Item ${at + 1}', column: at, row: 0, item: at < items.length && items[at] is JsonMap ? asMap(items[at]) : null, first: const <String>['minecraft:emerald', 'minecraft:gold_ingot', 'minecraft:diamond'], problem: _problem(file, '$_path[$at]')),
        ],
        onPut: (String id, JsonMap? item) => _put(putHireItem(now(), int.parse(id), item), item == null ? 'remove an item of the price' : 'change the price', coalesce: item == null ? null : '$_path.$id'),
        onMove: (String from, String to) => _put(moveHireItem(now(), int.parse(from), int.parse(to)), 'move an item of the price'),
      ),
    );
  }
}
