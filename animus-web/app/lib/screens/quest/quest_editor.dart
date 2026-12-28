import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'quest_names.dart';
import 'quest_preview.dart';
import 'quest_tab.dart';
import 'rewards_tab.dart';
import 'stages_tab.dart';

/// A quest.
final class QuestEditor extends FileEditor {
  const QuestEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab(questTab, 'Quest'),
        FileTab(stagesTab, 'Stages'),
        FileTab(rewardsTab, 'Rewards'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview'),
      ];

  @override
  List<SettingEntry> get settings => questSettings;

  @override
  Widget body(FileContext file, String tab) => switch (tab) {
        stagesTab => StagesTab(file),
        rewardsTab => RewardsTab(file),
        _ => QuestTab(file),
      };

  @override
  Widget dockBody(FileContext file, String dockTab) => QuestPreview(file);
}
