import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/page/setting_index.dart';
import '../../preview/npc_preview.dart';
import '../../skin/skin_row.dart';
import '../combat/combat_tab.dart';
import '../look/look_tab.dart';
import '../more/more_tab.dart';
import '../movement/movement_tab.dart';
import '../talk/talk_tab.dart';
import 'members_tab.dart';

/// Where the values that a trait group shares stand in its file.
const String groupValues = r'$.values';

/// A row of the form of an NPC as a trait group has it.
SettingEntry groupEntry(SettingEntry entry) => SettingEntry(
      '$groupValues${entry.path.substring(1)}',
      entry.label,
      tab: entry.tab,
      group: entry.group,
      words: entry.words,
      module: entry.module,
      // The whole kind is an advanced one, but Simple can open a file of it.
      advanced: entry.advanced,
      tip: entry.tip,
      docs: entry.docs,
      counts: entry.counts,
    );

/// A trait group: its members and the values that they share.
final class GroupEditor extends FileEditor {
  const GroupEditor();

  static final List<SettingEntry> _settings = <SettingEntry>[
    ...memberSettings,
    for (final SettingEntry each in <SettingEntry>[
      ...skinSettings(tab: 'look', group: 'Skin'),
      const SettingEntry(r'$.skins', 'Skins to pick from', tab: 'look', group: 'Skins to pick from', words: <String>['random', 'pool'], tip: 'Each member without a skin wears one of them, always the same one.', docs: Docs.groupMerge),
      ...lookSettings,
      ...movementSettings,
      ...talkSettings,
      ...combatSettings,
      ...moreSettings,
    ])
      groupEntry(each),
  ];

  @override
  List<SettingEntry> get settings => _settings;

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('members', 'Members'),
        FileTab('look', 'Look'),
        FileTab('movement', 'Movement'),
        FileTab('talk-and-trade', 'Talk and trade'),
        FileTab('combat', 'Combat'),
        FileTab('modules', 'More'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true, keeps: true),
      ];

  @override
  Widget body(FileContext file, String tab) {
    final FileContext values = file.inside(groupValues);
    return switch (tab) {
      'look' => LookTab(values),
      'movement' => MovementTab(values),
      'talk-and-trade' => TalkTab(values),
      'combat' => CombatTab(values),
      'modules' => MoreTab(values),
      _ => MembersTab(file),
    };
  }

  @override
  Widget dockBody(FileContext file, String dockTab) => NpcPreview(file);
}
