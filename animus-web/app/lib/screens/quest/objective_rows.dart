import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_ids.dart';
import '../../logic/quest/quest_model.dart';
import '../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/vector_field.dart';
import '../../parts/items/item_row.dart';
import '../../parts/pick/name_picker.dart';
import '../../parts/pick/npc_id_row.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import 'quest_names.dart';

/// [id], or [id] with a number after it, which none of [objectives] has.
String freeObjectiveId(String id, List<Object?> objectives) {
  final Set<String?> taken = <String?>{for (final Object? each in objectives) asString(asMap(each)['id'])};
  if (!taken.contains(id)) return id;
  final String stem = id.replaceFirst(RegExp(r'_\d+$'), '');
  int number = 2;
  while (taken.contains('${stem}_$number')) {
    number++;
  }
  return '${stem}_$number';
}

/// The first NPC of the workspace, for an objective that needs one.
String? firstNpc(FileContext file) => NpcIds.of(file.store).ids.firstOrNull;

/// What a stage asks for.
class ObjectiveRows extends StatelessWidget implements SettingPlace {
  const ObjectiveRows(this.file, this.path, {this.also, super.key});

  final FileContext file;
  final String path;
  final Object? also;

  @override
  Iterable<String> get places => <String>[path];

  JsonMap _withFreeId(JsonMap objective) => switch (objective['id']) {
        final String id => <String, Object?>{...objective, 'id': freeObjectiveId(id, asList(file.latest.at(path)))},
        _ => objective,
      };

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        path,
        named: false,
        own: true,
        wide: true,
        control: (String _) => OrderedRows(
          file,
          path,
          label: 'Objectives',
          noun: 'objective',
          inRow: true,
          min: 1,
          max: maxObjectives,
          also: also,
          copy: (Object? value) => _withFreeId(asMap(value)),
          adds: (void Function(Object? value) add, {String? disabledBecause}) => ArcaneDropdownMenu(
            trigger: Button.outline(
              label: 'Add objective',
              icon: ArcaneIcon.plus(size: IconSize.sm),
              size: ButtonSize.sm,
              disabled: disabledBecause != null,
              tooltip: disabledBecause,
            ),
            items: <ArcaneMenuItem>[
              for (final String type in questObjectiveTypes) MenuItemAction(label: questObjectiveLabels[type]!, onSelect: () => add(_withFreeId(newObjective(type, npc: firstNpc(file))))),
            ],
          ),
          item: _item,
        ),
      );

  OrderedItem _item(int index, Object? value) {
    final JsonMap objective = asMap(value);
    final String type = asString(objective['type']) ?? '';
    final bool described = (asString(objective['description']) ?? '').trim().isNotEmpty;
    final String place = '$path[$index]';
    return OrderedItem(
      switch (objectiveLine(objective, npcName: (String id) => npcNameIn(file, id))) { final String line when line.trim().isNotEmpty => line, _ => 'Objective ${index + 1}' },
      marks: <Widget>[if (described) RowFact(questObjectiveLabels[type] ?? type)],
      body: () => ObjectiveForm(file, place),
    );
  }
}

/// Everything about one objective.
class ObjectiveForm extends StatelessWidget {
  const ObjectiveForm(this.file, this.path, {super.key});

  final FileContext file;
  final String path;

  void _retype(String type) {
    final JsonMap now = asMap(file.latest.at(path));
    final JsonMap next = retypeObjective(now, type, npc: firstNpc(file));
    file.edit(path, next, step: 'change objective type');
    // An NPC, an item or a place that the new kind has no use for is gone.
    if (now.keys.any((String key) => !next.containsKey(key))) file.editor.toasts.undoable('Changed to ${questObjectiveLabels[type]!.toLowerCase().replaceAll('npc', 'NPC')}');
  }

  void _target(bool npc) {
    final JsonMap next = <String, Object?>{...asMap(file.latest.at(path))}..remove(npc ? 'entity' : 'npc');
    next[npc ? 'npc' : 'entity'] = npc ? (firstNpc(file) ?? 'npc') : 'minecraft:zombie';
    file.edit(path, next, step: 'change target');
  }

  @override
  Widget build(BuildContext context) {
    final JsonMap objective = asMap(file.at(path));
    final String type = asString(objective['type']) ?? '';
    final bool custom = type == 'custom';
    final String own = objectiveLine(<String, Object?>{...objective, 'description': null}, npcName: (String id) => npcNameIn(file, id));
    return WorkProperties(depth: 1, children: <Widget>[
      ChoiceRow<String>(
        file,
        '$path.type',
        label: 'Type',
        options: <Pick<String>>[for (final String each in questObjectiveTypes) Pick<String>(each, questObjectiveLabels[each]!)],
        onChanged: _retype,
      ),
      ..._fields(type, objective),
      if (questObjectiveTypes.contains(type) && type != 'talk' && type != 'reach') NumberRow(file, '$path.amount', label: 'Amount', min: 1, max: 100000, whole: true, standard: 1),
      if (custom || file.advanced)
        TextRow(
          file,
          '$path.id',
          label: 'Id',
          code: true,
          required: custom,
          placeholder: custom ? 'ring_bell' : 'Not set',
          tip: custom ? 'Behaviors and quest commands count this objective by its id.' : 'Unique within the stage.',
        ),
      TextRow(file, '$path.description', label: 'Journal text', placeholder: own.trim().isEmpty ? 'Objective' : own),
    ]);
  }

  List<Widget> _fields(String type, JsonMap objective) => switch (type) {
        'talk' => <Widget>[NpcIdRow(file, '$path.npc', required: true)],
        'bring' => <Widget>[NpcIdRow(file, '$path.npc', required: true), _item],
        'collect' => <Widget>[_item],
        'kill' => _killFields(objective),
        'reach' => <Widget>[
            SettingRow(
              file,
              '$path.world',
              label: 'World',
              control: (String id) => WorldPicker(id: id, label: 'World', required: true, value: asString(objective['world']), onChanged: (String? next) => file.edit('$path.world', next, step: 'change world')),
            ),
            VectorRow(file, path, label: 'Position', required: true),
            NumberRow(file, '$path.radius', label: 'Radius', tip: 'Blocks around the point, 3 by default.', min: 1, max: 256, standard: 3, unit: 'blocks'),
          ],
        _ => const <Widget>[],
      };

  Widget get _item => ItemRow(file, '$path.item', given: true, counted: false, required: true);

  List<Widget> _killFields(JsonMap objective) {
    final bool npc = objective.containsKey('npc') && !objective.containsKey('entity');
    return <Widget>[
      WorkProperty(
        label: 'Target',
        tip: 'An NPC counts only when its health can reach zero.',
        control: ChoiceField<bool>(label: 'Target', options: const <Pick<bool>>[Pick<bool>(false, 'Mob type'), Pick<bool>(true, 'An NPC')], value: npc, onChanged: _target),
      ),
      if (npc)
        NpcIdRow(file, '$path.npc', required: true)
      else
        SettingRow(
          file,
          '$path.entity',
          label: 'Mob type',
          control: (String id) => NamePicker(id: id, label: 'Mob type', registry: RegistryKind.entity, required: true, value: asString(objective['entity']), onChanged: (String? next) => file.edit('$path.entity', next, step: 'change mob type')),
        ),
    ];
  }
}
