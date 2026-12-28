import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkSize;

import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_text.dart';
import '../../logic/suggest/field_profile.dart';
import '../game_text.dart';
import '../text/guide_field.dart';

/// What a text of a window, a menu, a hologram or a shop can hold.
enum GuiTextMode {
  /// Nothing but its letters.
  plain,

  /// Color codes, tags and `{{ }}`.
  template,

  /// One expression.
  expression,
}

FieldProfile guiTextProfile(GuiTextMode mode) => switch (mode) {
      GuiTextMode.plain => FieldProfile.none,
      GuiTextMode.template => FieldProfile.guiText,
      GuiTextMode.expression => FieldProfile.guiExpression,
    };

/// Whether players read [text] in another way than it is written.
bool guiTextIsMarked(String text) => text.contains('{{') || guiFormatted(text);

/// A text that players read, with a sample of it once it holds colors or
/// placeholders.
class GuiTextField extends StatelessWidget {
  const GuiTextField({
    required this.value,
    required this.onChanged,
    this.mode = GuiTextMode.template,
    this.names = ExpressionNames.standard,
    this.label,
    this.id,
    this.placeholder,
    this.lines = 1,
    this.item = false,
    this.sample = true,
    this.disabled = false,
    this.autofocus = false,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final GuiTextMode mode;

  /// The names that its expressions can use besides those every one can.
  final ExpressionNames names;
  final String? label, id, placeholder;
  final int lines;

  /// Read as the name of an item.
  final bool item;
  final bool sample, disabled, autofocus;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.stretch, rowGap: Length.px(WorkSize.gap), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        GuideField(value: value, onChanged: onChanged, profile: guiTextProfile(mode), gui: names, label: label, id: id, placeholder: placeholder, lines: lines, code: mode == GuiTextMode.expression, disabled: disabled, autofocus: autofocus),
        if (sample && mode == GuiTextMode.template && guiTextIsMarked(value)) StyledBox(children: <Widget>[GameText(value, item: item)]),
      ]);
}
