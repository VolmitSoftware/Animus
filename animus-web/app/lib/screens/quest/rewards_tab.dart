import 'dart:convert';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/item_ids.dart';
import '../../logic/quest/quest_model.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/items/item_icon.dart';
import '../../parts/items/item_row.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../parts/text/guide_field.dart';
import '../npc/loose_rows.dart';
import 'quest_names.dart';

/// What the player gets at the end.
class RewardsTab extends StatelessWidget {
  const RewardsTab(this.file, {super.key});

  final FileContext file;

  static const List<String> _paths = <String>[r'$.rewards'];

  @override
  Widget build(BuildContext context) => TabColumn(<Widget>[LooseRows(file, group: rewardsGroup, paths: _paths, rows: () => _rows(file.tidy(r'$.rewards')))]);

  List<Widget> _rows(FileContext file) => <Widget>[
        _RewardList(file, r'$.rewards.items', noun: 'item', max: maxRewardItems, item: (int index, Object? value) => _item(file, index, asMap(value)), blank: () => const <String, Object?>{
              'item': <String, Object?>{'id': 'minecraft:emerald'},
              'amount': 1,
            }),
        NumberRow(file, r'$.rewards.money', min: .0001, max: 1000000000000, placeholder: 'None', write: (double shown) => jsonNumber((shown * 10000).roundToDouble() / 10000)),
        NumberRow(file, r'$.rewards.experience', min: 1, max: 1000000, whole: true, placeholder: 'None', unit: 'points'),
        _RewardList(file, r'$.rewards.commands', noun: 'command', max: maxRewardCommands, item: (int index, Object? value) => _command(file, index, asMap(value)), blank: () => const <String, Object?>{'command': 'say {player} finished a quest'}),
        if (file.advanced) _RewardList(file, r'$.rewards.flags', noun: 'flag', max: maxRewardFlags, item: (int index, Object? value) => _flag(file, index, asMap(value)), blank: () => const <String, Object?>{'name': 'done'}),
      ];

  static OrderedItem _item(FileContext file, int index, JsonMap reward) {
    final String path = '\$.rewards.items[$index]';
    final JsonMap item = asMap(reward['item']);
    final String id = asString(item['id']) ?? '';
    final int standard = asInt(item['count']) ?? 1;
    final String name = id.isEmpty ? 'Item ${index + 1}' : itemName(id);
    return OrderedItem(
      name,
      leading: id.isEmpty ? null : ItemIcon(id),
      marks: <Widget>[RowFact('${asInt(reward['amount']) ?? standard}')],
      body: () => WorkProperties(depth: 1, children: <Widget>[
        ItemRow(file, '$path.item', given: true, counted: false, required: true),
        NumberRow(file, '$path.amount', label: 'Amount', min: 1, max: 2304, whole: true, standard: standard.toDouble()),
      ]),
    );
  }

  static OrderedItem _command(FileContext file, int index, JsonMap reward) {
    final String path = '\$.rewards.commands[$index]', command = asString(reward['command']) ?? '';
    final bool player = reward['as'] == 'player';
    return OrderedItem(
      command.isEmpty ? 'Command ${index + 1}' : '/$command',
      marks: <Widget>[RowFact(player ? 'Player' : 'Console')],
      body: () => WorkProperties(depth: 1, children: <Widget>[
        SettingRow(
          file,
          '$path.command',
          label: 'Command',
          tip: "Without the slash. {player} becomes the player's name.",
          control: (String id) => GuideField(
            id: id,
            value: command,
            profile: commandProfile,
            code: true,
            placeholder: 'give {player} diamond 1',
            onChanged: (String next) => file.edit('$path.command', next.replaceFirst(RegExp(r'^\s*/+'), ''), step: 'change command', coalesce: '$path.command'),
          ),
        ),
        ChoiceRow<String>(file, '$path.as', label: 'Run as', standard: 'console', options: const <Pick<String>>[Pick<String>('console', 'Console'), Pick<String>('player', 'Player')]),
      ]),
    );
  }

  static OrderedItem _flag(FileContext file, int index, JsonMap reward) {
    final String path = '\$.rewards.flags[$index]', name = asString(reward['name']) ?? '';
    final Object? value = reward['value'];
    final String text = value == null ? '' : (value is String && flagValue(value) == value ? value : jsonEncode(value));
    return OrderedItem(
      name.isEmpty ? 'Flag ${index + 1}' : '$name = ${text.isEmpty ? 'true' : text}',
      marks: <Widget>[RowFact(reward['scope'] == 'global' ? 'Global' : 'Player')],
      body: () => WorkProperties(depth: 1, children: <Widget>[
        TextRow(file, '$path.name', label: 'Name', code: true, required: true, placeholder: 'helped_baker'),
        SettingRow(
          file,
          '$path.value',
          label: 'Value',
          tip: 'true, a number, or text. An empty value sets true.',
          control: (String id) => WorkText(
            id: id,
            value: text,
            code: true,
            placeholder: 'true',
            onChanged: (String next) => file.edit('$path.value', flagValue(next), step: 'change value', coalesce: '$path.value'),
          ),
        ),
        ChoiceRow<String>(file, '$path.scope', label: 'Scope', standard: 'player', options: const <Pick<String>>[Pick<String>('player', 'Player'), Pick<String>('global', 'Global')]),
      ]),
    );
  }
}

/// A list of rewards beside its name.
class _RewardList extends StatelessWidget implements SettingPlace {
  const _RewardList(this.file, this.path, {required this.noun, required this.max, required this.item, required this.blank});

  final FileContext file;
  final String path, noun;
  final int max;
  final OrderedItem Function(int index, Object? value) item;
  final Object? Function() blank;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        path,
        named: false,
        own: true,
        wide: true,
        control: (String _) => OrderedRows(file, path, label: file.entry(path)!.label, noun: noun, inRow: true, max: max, item: item, blank: blank),
      );
}
