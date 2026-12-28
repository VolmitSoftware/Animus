import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/plural.dart';
import '../../logic/words.dart' show backAndForth;
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/preset_notice.dart';
import '../../parts/pick/pick_field.dart';
import 'frame_player.dart';
import 'frame_rows.dart';

const String _tab = 'frames';

/// The orders that frames can play in.
const List<Pick<String>> animationOrders = <Pick<String>>[
  Pick<String>('ascend', 'First to last'),
  Pick<String>('descend', 'Last to first'),
  Pick<String>('ascend_descend', backAndForth),
  Pick<String>('random', 'Random'),
];

/// Every setting of a text animation, for Search and for the places of
/// problems.
const List<SettingEntry> textAnimationEntries = <SettingEntry>[
  SettingEntry(r'$.mode', 'Order', tab: _tab, group: 'Order', words: <String>['mode', 'random', 'reverse', 'direction'], docs: Docs.textAnimations),
  SettingEntry(r'$.frameIntervalMs', 'Each frame', tab: _tab, group: 'Order', words: <String>['speed', 'interval', 'milliseconds', 'duration'], docs: Docs.textAnimations),
  SettingEntry(r'$.show', 'Show when', tab: _tab, group: 'Order', words: <String>['condition', 'visible'], tip: 'An expression such as viewer.level > 5. Players it is not true for see no text.', docs: Docs.guiExpressions),
  SettingEntry(r'$.preset', 'Preset', tab: _tab, group: 'Order', words: <String>['shared values']),
  SettingEntry(framesPath, 'Frames', tab: _tab, group: 'Frames', words: <String>['text', 'colors', 'rainbow'], tip: 'A frame cannot show another animation.', docs: Docs.textAnimations),
];

/// A text with frames.
final class TextAnimationEditor extends FileEditor {
  const TextAnimationEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab(_tab, 'Frames'),
      ];

  @override
  List<DockTab> dock(FileContext file) => const <DockTab>[
        DockTab('preview', 'Preview', leads: true),
      ];

  @override
  List<SettingEntry> get settings => textAnimationEntries;

  @override
  Widget body(FileContext file, String tab) => StyledBox(children: <Widget>[
        if (!file.finding) PresetNotice(file),
        openGroup(file, 'Order', const <String>[r'$.mode', r'$.frameIntervalMs', r'$.show'], () => <Widget>[
              ChoiceRow<String>(file, r'$.mode', placeholder: 'Pick an order', options: animationOrders),
              NumberRow(file, r'$.frameIntervalMs', unit: 'ms', whole: true, min: 1, max: 60000, step: 50),
              GuiTextRow.condition(file, r'$.show'),
            ]),
        partGroup(file, 'Frames', const <String>[framesPath], () => <Widget>[FrameRows(file)], depth: 0, startsOpen: true, summary: () => countOf(asList(file.at(framesPath)).length, 'frame')),
      ]);

  @override
  Widget dockBody(FileContext file, String dockTab) => FramePlayer(file);
}
