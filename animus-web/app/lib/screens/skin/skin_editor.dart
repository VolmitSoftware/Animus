import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import '../npc/loose_rows.dart' show TabColumn;
import '../preview/skin_preview.dart';
import 'skin_form.dart';
import 'skin_wearers.dart';

/// A skin.
final class SkinEditor extends FileEditor {
  const SkinEditor();

  @override
  List<SettingEntry> get settings => const <SettingEntry>[
        SettingEntry(skinLabelPath, 'Label', tab: 'skin', group: 'Skin', words: <String>['name'], docs: Docs.npcSkins),
        SettingEntry(skinArmsPath, 'Arms', tab: 'skin', group: 'Skin', words: <String>['slim', 'classic', 'alex', 'steve', 'model'], tip: 'Changes them for everyone who wears it.', docs: Docs.npcSkins),
        SettingEntry(skinSignaturePath, 'Signature', tab: 'skin', group: 'Skin', words: <String>['sign', 'mojang'], tip: 'Without one players see the default skin.', docs: Docs.npcSkins),
      ];

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('skin', 'Skin'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true, keeps: true),
      ];

  @override
  Widget body(FileContext file, String tab) => TabColumn(file, <Widget>[
        SkinForm(file, key: ValueKey<String>('skin ${file.id}')),
        if (!file.finding) SkinWearers(file.id, key: ValueKey<String>('wearers ${file.id}')),
      ]);

  @override
  Widget dockBody(FileContext file, String dockTab) => SkinPreview(skinId: file.id);
}
