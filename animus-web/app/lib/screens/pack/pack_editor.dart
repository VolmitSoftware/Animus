import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'pack_tab.dart';

/// The manifest of a behavior pack.
final class PackEditor extends FileEditor {
  const PackEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab(packTab, 'Pack'),
      ];

  @override
  List<SettingEntry> get settings => const <SettingEntry>[
        SettingEntry(r'$.name', 'Name', tab: packTab, group: packGroup, docs: Docs.packs),
        SettingEntry(r'$.version', 'Version', tab: packTab, group: packGroup),
        SettingEntry(r'$.description', 'Description', tab: packTab, group: packGroup),
        SettingEntry(
          r'$.modules',
          'Modules',
          tab: packTab,
          group: modulesGroup,
          tip: "Java modules the pack's behaviors use. Without a required one the pack's behaviors stay off; without an optional one only what needs it does.",
          docs: Docs.packs,
          words: <String>['java', 'plugin', 'requires', 'configuration'],
        ),
      ];

  @override
  Widget body(FileContext file, String tab) => PackTab(file);
}
