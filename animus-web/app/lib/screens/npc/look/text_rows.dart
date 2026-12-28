import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/gui/gui_text.dart';
import '../../../logic/inspect/schema_fields.dart' show FieldSpec;
import '../../../logic/npc/npc_appearance.dart';
import '../../../logic/plural.dart';
import '../../../mc/npc/mc_text.dart';
import '../../../mc/npc/npc_look.dart' show NpcLook;
import '../../../parts/form/number_field.dart';
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/game_text.dart';
import '../npc_values.dart';
import '../rich_text_field.dart';
import '../state_rows.dart';
import '../taken_line.dart';

const String _hologram = r'$.hologram', _lines = r'$.hologram.lines';

/// Whether its name shows. The file keeps a word only for one that does not.
class NameShownRow extends StatelessWidget implements SettingPlace {
  const NameShownRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.nameplate.visible'];

  @override
  Widget build(BuildContext context) => StateRow(file.tidy(r'$.nameplate'), r'$.nameplate.visible', values, at: const <String>['nameplate', 'visible'], standard: true);
}

/// The lines of text above it, each as players see it. A line opens in place
/// for its text.
class HologramLines extends StatelessWidget implements SettingPlace {
  const HologramLines(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[_lines];

  @override
  Widget build(BuildContext context) {
    final String? from = values.from('hologram.lines');
    final List<Object?> lines = asList(values.at(const <String>['hologram', 'lines']));
    final List<String> texts = <String>[for (final Object? line in lines) hologramLineText(line)];
    final List<List<List<McTextRun>>> looks = guiDisplayRows(texts, separate: NpcLook.separateRowsOf(values.json['hologram']), sample: false);
    if (from != null) {
      return SettingRow(
        file,
        _lines,
        from: from,
        named: false,
        onSetHere: () => file.edit(_lines, deepCopy(lines), step: 'set lines here'),
        control: (String _) => StyledBox(styles: const <BoxStyle>[_column], children: <Widget>[for (final List<List<McTextRun>> look in looks) _shown(look)]),
      );
    }
    // Without lines only a style that is left would keep the text.
    final bool styled = asMap(file.at(_hologram)).keys.any((String key) => key != 'lines');
    return OrderedRows(
      file.tidy(_hologram),
      _lines,
      label: 'Lines above it',
      noun: 'line',
      max: hologramMaxLines,
      keeps: styled,
      blank: () => '',
      nothing: 'None',
      also: JsonPart(values.json['hologram']),
      item: (int index, Object? line) {
        final String plain = guiPlainText(texts[index]).trim();
        return OrderedItem(
          plain.isEmpty ? 'Line ${index + 1}' : plain,
          content: plain.isEmpty ? _Empty(index) : _shown(looks[index]),
          body: () => _Line(file, index),
        );
      },
    );
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.start, rowGap: Length.px(2), minWidth: Length.zero);
  static const BoxStyle _oneLine = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, minWidth: Length.zero);

  /// A line of the file can be several in the game. The row shows them behind
  /// each other.
  static Widget _shown(List<List<McTextRun>> look) => StyledBox(styles: const <BoxStyle>[
        _oneLine
      ], children: <Widget>[
        GameText.runs(<McTextRun>[
          for (final (int at, List<McTextRun> row) in look.indexed) ...<McTextRun>[if (at > 0) const McTextRun('  '), ...row],
        ]),
      ]);
}

class _Empty extends StatelessWidget {
  const _Empty(this.index);

  final int index;

  @override
  Widget build(BuildContext context) => StyledBox.text('Empty line', tag: BoxTag.span, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]);
}

/// The text of a line, and the room around it where the file has some.
class _Line extends StatelessWidget {
  const _Line(this.file, this.index);

  final FileContext file;
  final int index;

  @override
  Widget build(BuildContext context) {
    final String path = indexPath(_lines, index);
    final Object? line = file.at(path);
    final bool roomy = line is JsonMap;
    return WorkProperties(depth: 1, children: <Widget>[
      SettingRow(
        file,
        path,
        label: 'Text',
        own: roomy,
        control: (String id) => RichTextField(
          id: id,
          label: 'Line ${index + 1}',
          value: hologramLineText(line),
          sample: false,
          onChanged: (String text) => file.edit(_lines, setHologramLineText(asList(file.latest.at(_lines)), index, text), step: 'change line', coalesce: path),
        ),
      ),
      if (roomy || file.advanced) ...<Widget>[
        _MarginRow(file, index, 'marginTop', 'Space above'),
        _MarginRow(file, index, 'marginBottom', 'Space below'),
      ],
    ]);
  }
}

/// Room above or below a line. A line that is a plain text becomes an object
/// with its first one, and a text again without any.
class _MarginRow extends StatelessWidget {
  const _MarginRow(this.file, this.index, this.name, this.label);

  final FileContext file;
  final int index;
  final String name, label;

  @override
  Widget build(BuildContext context) {
    final String line = indexPath(_lines, index), path = '$line.$name';
    final double? value = asDouble(asMap(file.at(line))[name]);
    return SettingRow(
      file,
      path,
      label: label,
      control: (String id) => NumberField(
        id: id,
        label: label,
        value: value,
        min: -4,
        max: 4,
        step: .1,
        unit: 'blocks',
        placeholder: '0',
        onChanged: (double? next) {
          final Object? now = file.latest.at(line);
          final JsonMap changed = <String, Object?>{'text': hologramLineText(now), ...asMap(now)}..remove(name);
          if (next != null && next != 0) changed[name] = jsonNumber(next);
          file.edit(line, changed.length == 1 ? changed['text'] : changed, step: changeStep(label), coalesce: path);
        },
      ),
    );
  }
}

/// How the lines are drawn, for a body that has some.
class TextStylePart extends StatelessWidget implements SettingPlace {
  const TextStylePart(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  /// Whether there is a text whose style can be set.
  static bool applies(NpcValues values) => values.own['hologram'] != null;

  @override
  Iterable<String> get places => const <String>[_hologram];

  JsonMap get _node => file.schema.at(const <Object>['hologram'], <String, Object?>{'hologram': file.at(_hologram)}) ?? const <String, Object?>{};

  @override
  Widget build(BuildContext context) => SettingGroup(
        file,
        label: 'Text style',
        id: 'text-style',
        depth: 1,
        // Without the lines, or it would open with each one that is added.
        paths: <String>[
          for (final FieldSpec field in file.schema.fields(_node, file.at(_hologram)))
            if (field.key != 'lines') childPath(_hologram, field.key),
        ],
        also: values,
        summary: () => switch (asMap(values.json['hologram']).keys.where((String key) => key != 'lines').length) {
          0 => 'Default',
          final int count => countOf(count, 'setting'),
        },
        rows: () => <Widget>[
          ...SchemaForm.rows(file, _hologram, view: file.schema, node: _node, skip: const <String>{'lines'}, depth: 1),
          ...TakenLine.of(values, _hologram, const <String>['hologram'], without: const <String>{'lines'}),
        ],
      );
}
