import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkSize;

import '../../logic/gui/gui_expression.dart';
import '../form/json_field.dart' show FaultLine;
import '../game_colors.dart';
import '../game_text.dart';
import '../text/guide_field.dart';
import 'gui_text_field.dart';

/// Lines of text that players read, such as the lore of an item: one field,
/// where Enter starts the next line, and under it the lines as players see
/// them.
class GuiLines extends StatelessWidget {
  const GuiLines({
    required this.lines,
    required this.onChanged,
    required this.label,
    this.id,
    this.mode = GuiTextMode.template,
    this.names = ExpressionNames.standard,
    this.placeholder,
    this.max,
    this.faults = const <int, String>{},
    this.disabled = false,
    super.key,
  });

  final List<String> lines;
  final ValueChanged<List<String>> onChanged;
  final String label;
  final String? id, placeholder;
  final GuiTextMode mode;
  final ExpressionNames names;

  /// The most lines there can be.
  final int? max;

  /// What is wrong with a line, by its place.
  final Map<int, String> faults;
  final bool disabled;

  /// How many lines the field shows before it scrolls.
  static const int _high = 8;

  void _write(String text) {
    final List<String> next = text.isEmpty ? const <String>[] : text.split('\n');
    final int? max = this.max;
    onChanged(max != null && next.length > max ? next.sublist(0, max) : next);
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.stretch, rowGap: Length.px(WorkSize.gap), minWidth: Length.zero);
  static const BoxStyle _sample = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.start, alignSelf: BoxAlign.start, maxWidth: Length.full, background: GameColors.backdrop, corners: BoxCorners.all(Length.px(4)), padding: Insets.symmetric(vertical: Length.px(2)));

  /// An empty line is as high as the others.
  static const BoxStyle _line = BoxStyle(minHeight: Length.em(1.5), maxWidth: Length.full);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        GuideField(id: id, value: lines.join('\n'), onChanged: _write, profile: guiTextProfile(mode), gui: names, label: label, placeholder: placeholder, lines: _high, code: mode == GuiTextMode.expression, disabled: disabled),
        for (final MapEntry<int, String> each in faults.entries) FaultLine('Line ${each.key + 1}: ${each.value}'),
        if (mode == GuiTextMode.template && lines.any(guiTextIsMarked))
          StyledBox(styles: const <BoxStyle>[
            _sample
          ], children: <Widget>[
            for (final String line in lines) StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[GameText(line, on: _clear)]),
          ]),
      ]);

  static const Color _clear = Colors.transparent;
}
