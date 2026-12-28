import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/action_targets.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/page/setting_index.dart';
import '../../parts/gui/action_rows.dart' show namedLists;
import '../../parts/gui/animated.dart';
import '../../parts/gui/gui_scope.dart';
import 'components_tab.dart';
import 'menu_entries.dart';
import 'menu_preview.dart';
import 'menu_tab.dart';

/// A menu that floats in the world.
final class MenuEditor extends FileEditor {
  const MenuEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('components', 'Components'),
        FileTab('menu', 'Menu'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true),
      ];

  @override
  List<SettingEntry> get settings => menuEntries;

  @override
  Widget body(FileContext file, String tab) => AnimatedNames(file, (ExpressionNames names) {
        final JsonMap json = asMap(file.document.json);
        final GuiScope scope = GuiScope(names: names, lists: namedLists(json), pages: menuListIds(json));
        return tab == 'menu' ? MenuTab(file, scope) : ComponentsTab(file, scope);
      });

  @override
  Widget dockBody(FileContext file, String dockTab) => MenuPreview(file);
}
