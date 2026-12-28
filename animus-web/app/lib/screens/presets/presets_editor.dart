import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'presets_tab.dart';

const String _tab = 'presets';

/// The settings that every kind has, for Search and for the places of
/// problems. The values take their names from the kind of file they fill.
const List<SettingEntry> presetEntries = <SettingEntry>[
  SettingEntry(r'$.defaults.*', 'Defaults', tab: _tab, group: 'Defaults', words: <String>['shared values'], tip: 'Values that every file of the kind starts from.', docs: Docs.gloss),
  SettingEntry(r'$.presets.*', 'Presets', tab: _tab, group: 'Presets', words: <String>['shared values', 'template'], tip: 'Values that a file takes by the name of the preset.', docs: Docs.gloss),
  SettingEntry(r'$.presets.*.*.extends', 'Builds on', tab: _tab, group: 'Presets', words: <String>['extends', 'base'], tip: 'Another preset whose values this one starts from.', docs: Docs.gloss),
];

/// The values that GUIs start from.
final class PresetsEditor extends FileEditor {
  const PresetsEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab(_tab, 'Presets'),
      ];

  @override
  List<SettingEntry> get settings => presetEntries;

  @override
  Widget body(FileContext file, String tab) => PresetsTab(file);
}
