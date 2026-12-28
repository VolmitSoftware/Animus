import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../logic/quest/quest_model.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/time_row.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/items/item_row.dart';
import '../../parts/pick/npc_id_row.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/text/expression_field.dart';
import '../../parts/text/guide_field.dart';
import '../../state/editor_store.dart';
import '../npc/loose_rows.dart';
import 'file_chips.dart';
import 'quest_names.dart';

/// What the quest is called, who offers it, and who gets it how often.
class QuestTab extends StatelessWidget {
  const QuestTab(this.file, {super.key});

  final FileContext file;

  static const List<String> _first = <String>[r'$.title', r'$.description', r'$.icon', r'$.givers', r'$.turnIn'];
  static const List<String> _who = <String>[r'$.requirements', r'$.repeat'];

  @override
  Widget build(BuildContext context) => Watch<(int, int)>(
        // The names of the NPCs and the quests.
        read: (Editor editor) => (editor.store.libraryRevisionOf(DocumentKind.npc), editor.store.libraryRevisionOf(DocumentKind.quest)),
        also: file,
        builder: (BuildContext context, Editor editor, (int, int) now) => TabColumn(<Widget>[
          LooseRows(file, group: questGroup, paths: _first, also: now, rows: _rows),
          if (file.advanced) ...<Widget>[
            SettingGroup(file, label: whoGroup, paths: _who, also: now, summary: _whoSays, rows: _whoRows),
            SettingGroup(
              file,
              label: messagesGroup,
              paths: const <String>[r'$.messages'],
              summary: () => file.at(r'$.messages') == null ? 'Default' : null,
              rows: () => <Widget>[for (final String key in questMessageKeys) _message(file.tidy(r'$.messages'), '\$.messages.$key')],
            ),
          ],
        ]),
      );

  List<Widget> _rows() => <Widget>[
        SettingRow(file, r'$.title', control: (String id) => GuiTextField(id: id, value: asString(file.at(r'$.title')) ?? '', onChanged: (String next) => file.edit(r'$.title', next, step: 'change title', coalesce: 'title'))),
        TextRow(file, r'$.description', lines: 5, placeholder: 'Not set'),
        ItemRow(file, r'$.icon', given: true, counted: false, first: const <String>['minecraft:writable_book', 'minecraft:book', 'minecraft:map', 'minecraft:paper']),
        FileChips(file, r'$.givers', kind: DocumentKind.npc, noun: 'giver', max: maxGivers),
        if (file.advanced) NpcIdRow(file, r'$.turnIn', placeholder: 'None'),
      ];

  String get _mode => asString(asMap(file.at(r'$.repeat'))['mode']) ?? 'never';

  static const Map<String, String> _modes = <String, String>{'never': 'Once per player', 'cooldown': 'After a cooldown', 'daily': 'Daily'};

  String _whoSays() {
    final int needs = asMap(file.at(r'$.requirements')).length;
    return <String>[_modes[_mode] ?? _mode, if (needs > 0) countOf(needs, 'condition')].join(', ');
  }

  void _repeat(String mode) => file.edit(
        r'$.repeat',
        switch (mode) {
          'cooldown' => <String, Object?>{'mode': 'cooldown', 'seconds': asInt(asMap(file.at(r'$.repeat'))['seconds']) ?? 3600},
          'daily' => const <String, Object?>{'mode': 'daily'},
          _ => null,
        },
        step: 'change repeat',
      );

  List<Widget> _whoRows() {
    final FileContext needs = file.tidy(r'$.requirements');
    return <Widget>[
      SettingRow(
        file,
        r'$.repeat',
        control: (String id) => ChoiceField<String>(
          id: id,
          label: 'Repeat',
          value: _mode,
          options: <Pick<String>>[for (final MapEntry<String, String> each in _modes.entries) Pick<String>(each.key, each.value)],
          onChanged: _repeat,
        ),
      ),
      if (_mode == 'cooldown') TimeRow(
          file,
          r'$.repeat.seconds',
          value: file.at(r'$.repeat.seconds'),
          seconds: true,
          max: 31536000,
          onChanged: (int? next) => file.edit(r'$.repeat.seconds', next, step: 'change cooldown', coalesce: r'$.repeat.seconds'),
        ),
      TextRow(needs, r'$.requirements.permission', code: true, placeholder: 'None'),
      FileChips(needs, r'$.requirements.quests', kind: DocumentKind.quest, noun: 'quest', max: maxRequired),
      SettingRow(
        needs,
        r'$.requirements.condition',
        control: (String id) => ExpressionField(
          id: id,
          value: asString(file.at(r'$.requirements.condition')) ?? '',
          placeholder: "flag('player', 'helped_mayor')",
          onChanged: (String next) => needs.edit(r'$.requirements.condition', next.trim().isEmpty ? null : next, step: 'change condition', coalesce: 'condition'),
        ),
      ),
    ];
  }

  Widget _message(FileContext file, String path) => SettingRow(
        file,
        path,
        control: (String id) => GuideField(
          id: id,
          value: asString(file.at(path)) ?? '',
          profile: messageProfile,
          placeholder: 'Default',
          onChanged: (String next) => file.edit(path, next.isEmpty ? null : next, step: 'change message', coalesce: path),
        ),
      );
}
