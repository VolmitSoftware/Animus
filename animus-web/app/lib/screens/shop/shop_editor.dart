import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import 'offers_tab.dart';
import 'settings_tab.dart';
import 'shop_fields.dart';
import 'shop_preview.dart';

/// A shop: what it sells for what, and by whom.
final class ShopEditor extends FileEditor {
  const ShopEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('offers', 'Offers'),
        FileTab('settings', 'Settings'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview'),
      ];

  @override
  List<SettingEntry> get settings => shopEntries;

  @override
  Widget body(FileContext file, String tab) => tab == 'settings' ? ShopSettings(file) : OffersTab(file);

  @override
  Widget dockBody(FileContext file, String dockTab) => ShopPreview(file);

  @override
  List<Widget> dockTools(FileContext file, String dockTab) => <Widget>[if (file.advanced && dockTab == 'preview') ShopPreviewMenu(file)];
}
