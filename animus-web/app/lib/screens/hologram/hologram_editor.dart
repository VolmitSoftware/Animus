import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/page/setting_index.dart';
import '../../parts/gui/animated.dart';
import '../../parts/gui/style_rows.dart';
import 'clicks_tab.dart';
import 'hologram_entries.dart';
import 'hologram_preview.dart';
import 'lines_tab.dart';
import 'where_tab.dart';

/// A hologram: text and things that hang in the world.
final class HologramEditor extends FileEditor {
  const HologramEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('lines', 'Lines'),
        FileTab('where', 'Where'),
        FileTab('style', 'Style', advanced: true),
        FileTab('clicks', 'Clicks', advanced: true),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true),
      ];

  @override
  List<SettingEntry> get settings => hologramEntries;

  @override
  Widget body(FileContext file, String tab) => AnimatedNames(
        file,
        (ExpressionNames names) => switch (tab) {
          'where' => WhereTab(file, names),
          'style' => StyledBox(children: styleGroups(file, r'$.style', facing: 'center', through: true, opens: true)),
          'clicks' => ClicksTab(file, names),
          _ => LinesTab(file, names),
        },
      );

  @override
  Widget dockBody(FileContext file, String dockTab) => HologramPreview(file);
}
