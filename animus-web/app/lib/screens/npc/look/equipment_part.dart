import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/item_slots.dart';
import '../../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../../mc/npc/npc_look.dart' show NpcItem, NpcSlot;
import '../../../model/animus_document.dart';
import '../../../parts/form/json_field.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show MutedLine;
import '../../../parts/slots/slot_grid.dart';
import '../../../parts/stage/stage_turn.dart';
import '../npc_values.dart';

const String _path = r'$.equipment';

/// The slots in the order a person dresses somebody.
const List<NpcSlot> _order = <NpcSlot>[NpcSlot.mainHand, NpcSlot.offHand, NpcSlot.head, NpcSlot.chest, NpcSlot.legs, NpcSlot.feet, NpcSlot.saddle, NpcSlot.body];

/// What it holds and wears.
class EquipmentPart extends StatefulWidget implements SettingPlace {
  const EquipmentPart(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  State<EquipmentPart> createState() => _EquipmentPartState();
}

class _EquipmentPartState extends State<EquipmentPart> {
  FileContext get file => widget.file;
  NpcValues get values => widget.values;

  /// The slot whose row is open, and the one that was last led to.
  late String? _open = _wanted, _led = _wanted;

  @override
  void didUpdateWidget(EquipmentPart oldWidget) {
    final String? wanted = _wanted;
    final bool other = oldWidget.file.key != file.key;
    if (!other && wanted == _led) return;
    _led = wanted;
    if (other || wanted != null) _open = wanted;
  }

  /// The figure beside the form shows what is worn there.
  void _turn(String id, JsonMap? item) {
    if (NpcItem.parse(item) case final NpcItem worn) StageTurn.of(file.editor).show(NpcSlot.parse(id)!, worn);
  }

  JsonMap get _now => asMap(file.latest.at(_path));

  /// The slot that a problem or a search leads to.
  String? get _wanted {
    final String? wanted = file.wanted;
    if (wanted == null) return null;
    for (final NpcSlot slot in _order) {
      final String place = file.full(childPath(_path, slot.key));
      if (wanted == place || wanted.startsWith('$place.')) return slot.key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final JsonMap worn = asMap(values.json['equipment']);
    // A trait group has no body, so it shows the slots of its members.
    final List<String> bodies = values.memberBodies.isEmpty ? <String>[values.body] : values.memberBodies.toList();
    final Set<NpcSlot> shown = <NpcSlot>{for (final String body in bodies) ...shownEquipmentSlots(body, worn)};
    final Set<NpcSlot> unsupported = <NpcSlot>{for (final NpcSlot slot in shown) if (bodies.every((String body) => unsupportedEquipmentSlots(body, worn).contains(slot))) slot};
    final List<NpcSlot> slots = <NpcSlot>[for (final NpcSlot slot in _order) if (shown.contains(slot)) slot];
    if (slots.isEmpty) return StyledBox(styles: const <BoxStyle>[_words], children: <Widget>[MutedLine(values.isGroup ? 'No member shows equipment' : '${bodyLabel(values.body)} bodies show no equipment')]);
    return SlotGrid(
      label: 'Equipment slots',
      selected: _open,
      onSelected: (String? id) {
        setState(() => _open = id);
        if (id != null) _turn(id, asMap(worn[id]));
      },
      rowIdOf: (String id) => fieldIdOf(file, childPath(_path, id)),
      cells: <SlotCell>[for (final (int at, NpcSlot slot) in slots.indexed) _cell(at, slot, worn, unsupported: unsupported.contains(slot))],
      onPut: (String id, JsonMap? item) {
        if (_now[id] == null) _turn(id, item);
        file.edit(_path, putEquipmentItem(_now, NpcSlot.parse(id)!, item), step: item == null ? 'empty ${_name(id)}' : 'change ${_name(id)}', coalesce: item == null ? null : '$_path.$id');
      },
      onMove: (String from, String to) => file.edit(_path, swapEquipment(_now, NpcSlot.parse(from)!, NpcSlot.parse(to)!), step: 'move ${_name(from)}'),
    );
  }

  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)));

  static String _name(String id) => slotLabel(NpcSlot.parse(id)!).toLowerCase();

  SlotCell _cell(int at, NpcSlot slot, JsonMap worn, {required bool unsupported}) {
    final Diagnostic? problem = file.problemsAt(childPath(_path, slot.key)).firstOrNull;
    final bool error = problem?.severity == DiagnosticSeverity.error;
    return SlotCell(
      slot.key,
      slotLabel(slot),
      column: at,
      row: 0,
      item: worn[slot.key] is JsonMap ? asMap(worn[slot.key]) : null,
      from: values.from('equipment.${slot.key}'),
      // The game draws a shield by itself, so there is no picture of one.
      placeholder: slot == NpcSlot.offHand ? 'minecraft:totem_of_undying' : slotPlaceholder(slot, values.body),
      first: slotSuggestions(slot),
      problem: error ? problemWords(file, problem!) : null,
      warning: error
          ? null
          : unsupported
              ? values.isGroup ? 'No member shows it' : '${bodyLabel(values.body)} bodies do not show it'
              : problem == null
                  ? null
                  : problemWords(file, problem),
    );
  }
}

/// Values of `equipment` that are no slot, as an import or a plugin wrote them.
List<Widget> otherEquipmentRows(FileContext file) => <Widget>[
      for (final String key in asMap(file.at(_path)).keys)
        if (NpcSlot.parse(key) == null)
          SettingRow(
            file,
            childPath(_path, key),
            label: key,
            wide: true,
            note: 'Not a slot',
            tools: <Widget>[IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $key', size: ButtonSize.iconSm, onPressed: () => file.edit(childPath(_path, key), null, step: 'remove $key'))],
            control: (String id) => JsonField(id: id, label: key, value: file.at(childPath(_path, key)), lines: 4, onChanged: (Object? next) => file.edit(childPath(_path, key), next, step: 'change $key', coalesce: childPath(_path, key))),
          ),
    ];
