import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart';
import '../../logic/gui/hologram_lines.dart';
import '../../logic/gui/text_animation.dart';
import '../../logic/npc/npc_appearance.dart' show hologramLineText;
import '../../logic/suggest/field_profile.dart';
import '../../mc/npc/mc_text.dart';
import '../../model/animus_document.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/game_text.dart';
import '../../parts/gui/component_rows.dart' show showWhenTip;
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/gui/icon_rows.dart';
import '../../parts/gui/look_icon.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../parts/text/guide_field.dart';
import 'hologram_view.dart';

const Map<String, String> lineKindLabels = <String, String>{'text': 'Text', 'item': 'Item', 'head': 'Player head', 'block': 'Block', 'entity': 'Entity'};

/// The lines from top to bottom, each as it reads in the world.
class LineRows extends StatelessWidget {
  const LineRows(this.view, this.names, {super.key});

  final HologramView view;
  final ExpressionNames names;

  FileContext get file => view.file;

  /// Every text line is a row of one text display, so a color goes on into the
  /// lines below. A line that the sample viewer does not see passes nothing on.
  List<List<McTextRun>> _looks(List<Object?> all) {
    final Map<String, JsonMap> animations = workspaceAnimations(file.store.workspace?.documents ?? const <AnimusDocument>[]);
    // An animation shows its first frame.
    final List<Object?> lines = <Object?>[for (final Object? line in all) hologramLineKind(line) == 'text' ? withHologramLineValue(line, renderAnimationTokens(hologramLineText(line), file.id, animations, 0)) : line];
    final List<String> shown = <String>[for (final Object? line in lines) hologramLineKind(line) == 'text' && (line is! JsonMap || sampleCondition(line['show'])) ? hologramLineText(line) : ''];
    final List<List<List<McTextRun>>> rows = guiDisplayRows(shown);
    return <List<McTextRun>>[
      for (final (int at, Object? line) in lines.indexed) _inOneRow(hologramLineText(line) == shown[at] ? rows[at] : guiDisplayRows(<String>[...shown.take(at), hologramLineText(line)])[at]),
    ];
  }

  static List<McTextRun> _inOneRow(List<List<McTextRun>> rows) => <McTextRun>[
        for (final (int at, List<McTextRun> row) in rows.indexed) ...<McTextRun>[if (at > 0) const McTextRun(' '), ...row],
      ];

  /// Begins where the letters of a sample do.
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6)));

  /// The ground of a sample ends with its words.
  static const BoxStyle _sample = BoxStyle(display: BoxDisplay.flex, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) {
    final List<List<McTextRun>> looks = _looks(asList(file.at(view.lines)));
    return OrderedRows(
      file,
      view.lines,
      label: 'Lines',
      noun: 'line',
      max: 128,
      keeps: true,
      also: names.animations.join('\n'),
      nothing: 'No lines yet',
      adds: (void Function(Object? value) add, {String? disabledBecause}) => ButtonGroup(children: <Widget>[
        GuiAct('Add line', () => add(newHologramLine('text')), adds: true, because: disabledBecause),
        ArcaneDropdownMenu(
          trigger: IconButton(icon: ArcaneIcon.chevronDown(size: IconSize.sm), tooltip: disabledBecause ?? 'Add another kind of line', semanticLabel: 'Add another kind of line', variant: ButtonVariant.outline, size: ButtonSize.iconSm, disabled: disabledBecause != null),
          items: <ArcaneMenuItem>[
            for (final String kind in hologramLineKinds)
              if (kind != 'text' && (file.advanced || kind == 'item')) MenuItemAction(label: lineKindLabels[kind]!, onSelect: () => add(newHologramLine(kind))),
          ],
        ),
      ]),
      item: (int index, Object? line) => _item(index, line, looks[index]),
    );
  }

  OrderedItem _item(int index, Object? line, List<McTextRun> look) {
    final String kind = hologramLineKind(line);
    final JsonMap object = asMap(line);
    final String condition = conditionText(object['show']);
    final List<Widget> marks = <Widget>[
      if (condition.isNotEmpty) RowFact('When $condition'),
    ];
    Widget body() => _LineForm(file, indexPath(view.lines, index), index, line, names);
    if (kind == 'text') {
      final String words = look.map((McTextRun run) => run.text).join().trim();
      return OrderedItem(words.isEmpty ? 'Line ${index + 1}' : words, content: words.isEmpty ? const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('Empty line')]) : StyledBox(styles: const <BoxStyle>[_sample], children: <Widget>[GameText.runs(look, oneLine: true)]), marks: marks, body: body);
    }
    final JsonMap icon = kind == 'item' ? asMap(object['item']) : <String, Object?>{'type': kind == 'head' ? 'playerHead' : kind, if (kind == 'head') 'player': object['head'] else kind: object[kind]};
    final String words = iconWords(icon);
    return OrderedItem(words, leading: LookIcon(icon), content: NamedWords(lineKindLabels[kind]!, words), marks: marks, body: body);
  }
}

/// The settings of one line. A plain text line is only a text in the file; it
/// becomes an object with the first other setting.
class _LineForm extends StatelessWidget {
  const _LineForm(this.file, this.path, this.index, this.line, this.names);

  final FileContext file;
  final String path;
  final int index;
  final Object? line;
  final ExpressionNames names;

  void _set(Object? Function(Object? line) edit, String step, {String? coalesce}) => file.latest.edit(path, edit(file.latest.at(path)), step: step, coalesce: coalesce);

  @override
  Widget build(BuildContext context) {
    final String kind = hologramLineKind(line), value = childPath(path, kind);
    final JsonMap object = asMap(line);
    return WorkProperties(depth: 1, children: <Widget>[
      if (kind == 'text') _text(object),
      SettingPart(
        places: <String>[path],
        child: WorkProperty(
          label: 'Kind',
          control: ChoiceField<String>(
            label: 'Kind',
            beside: false,
            value: kind,
            options: <Pick<String>>[for (final String each in hologramLineKinds) Pick<String>(each, lineKindLabels[each]!)],
            onChanged: (String next) {
              if (next != kind) _set((Object? now) => withHologramLineKind(now, next), 'change the kind of a line');
            },
          ),
        ),
      ),
      if (kind == 'item') ..._itemRows(value, asMap(object['item'])),
      if (kind == 'head') GuiTextRow(file, value, label: 'Player', names: names, tip: 'The player whose skin it shows.'),
      if (kind == 'block') GuiBlockRow(file, value, label: 'Block'),
      if (kind == 'entity') GuiEntityRow(file, value),
      SettingRow(
        file,
        childPath(path, 'show'),
        label: 'Show when',
        tip: showWhenTip,
        control: (String id) => GuiTextField(
          id: id,
          label: 'Show when',
          mode: GuiTextMode.expression,
          names: names,
          placeholder: 'Not set',
          value: conditionText(object['show']),
          onChanged: (String next) => _set((Object? now) => withHologramLineField(now, 'show', conditionValue(next)), 'change when a line shows', coalesce: '$path.show'),
        ),
      ),
      SettingRow(
        file,
        childPath(path, 'scale'),
        label: 'Scale',
        control: (String id) => NumberField(
          id: id,
          label: 'Scale',
          value: asDouble(object['scale']),
          placeholder: '1',
          min: 0.01,
          step: 0.1,
          onChanged: (double? next) => _set((Object? now) => withHologramLineField(now, 'scale', next == null ? null : jsonNumber(next)), 'change the scale of a line', coalesce: '$path.scale'),
        ),
      ),
    ]);
  }

  Widget _text(JsonMap object) {
    final String text = hologramLineText(line);
    return SettingRow(
      file,
      line is JsonMap ? childPath(path, 'text') : path,
      label: 'Text',
      wide: true,
      control: (String id) => GuideField(
        id: id,
        label: 'Line ${index + 1}',
        value: text,
        gui: names,
        profile: FieldProfile.guiText,
        lines: text.contains('\n') ? 3 : 1,
        onChanged: (String next) => _set((Object? now) => withHologramLineValue(now, next), 'change line ${index + 1}', coalesce: '$path.text'),
      ),
    );
  }

  List<Widget> _itemRows(String path, JsonMap icon) => <Widget>[
        GuiItemRow(file, childPath(path, 'item'), names: names),
        NumberRow(file, childPath(path, 'count'), label: 'Count', whole: true, min: 1, max: 99, standard: 1),
        GuiTextRow(file, childPath(path, 'name'), label: 'Name', item: true, names: names),
        GuiLinesRow(file, childPath(path, 'lore'), label: 'Lore', names: names),
        if (file.advanced) NumberRow(file, childPath(path, 'customModelValue'), label: 'Custom model', whole: true, placeholder: 'None'),
        if (icon.containsKey('style'))
          SettingPart(
            places: <String>[childPath(path, 'style')],
            child: GuiNotice(
              'A line has no style of its own, the one of the hologram counts',
              tone: WorkTone.warning,
              acts: <Widget>[GuiAct('Remove it', () => file.latest.edit(childPath(path, 'style'), null, step: 'remove the style of a line'))],
            ),
          ),
      ];
}
