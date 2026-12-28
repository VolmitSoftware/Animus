import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'chest_entries.dart';
import 'chest_pane.dart';
import 'chest_settings.dart';
import 'chest_slot.dart';

/// A chest GUI. The window in the middle is the editor: a press on a slot
/// opens it in the dock.
final class ChestGuiEditor extends FileEditor {
  const ChestGuiEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('window', 'Layout', fills: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('slot', 'Slot'),
        DockTab('preview', 'Window'),
      ];

  @override
  List<SettingEntry> get settings => chestEntries;

  @override
  Widget body(FileContext file, String tab) => ChestPane(file);

  @override
  Widget dockBody(FileContext file, String dockTab) => dockTab == 'slot' ? ChestSlot(file) : ChestSettings(file);
}
