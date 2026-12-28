import 'dart:convert';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// A value edited as JSON. Each text that is JSON is reported. One that is
/// not stays in the field with what is wrong, and changes nothing.
class JsonField extends StatefulWidget {
  const JsonField({required this.value, required this.onChanged, required this.label, this.id, this.lines = 12, this.accepts, super.key});

  final Object? value;
  final ValueChanged<Object?> onChanged;

  /// What a screen reader calls it.
  final String label;
  final String? id;

  /// How many lines it shows before it scrolls.
  final int lines;

  /// Why a value that is JSON cannot stand here, or null.
  final String? Function(Object? value)? accepts;

  @override
  State<JsonField> createState() => _JsonFieldState();
}

class _JsonFieldState extends State<JsonField> {
  String? _typed, _fault;

  static const JsonEncoder _pretty = JsonEncoder.withIndent('  ');
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), minWidth: Length.zero);

  void _change(String text) {
    String? fault;
    try {
      final Object? parsed = jsonDecode(text);
      fault = widget.accepts?.call(parsed);
      if (fault == null) widget.onChanged(parsed);
    } on FormatException catch (error) {
      fault = 'Invalid JSON: ${error.message}';
    }
    setState(() {
      _typed = text;
      _fault = fault;
    });
  }

  void _focus(bool inside) {
    // The text goes back to its tidy form, but never throws away one that is
    // still wrong.
    if (!inside && _typed != null && _fault == null) setState(() => _typed = null);
  }

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        WorkText(id: widget.id, value: _typed ?? _pretty.convert(widget.value), label: widget.label, code: true, maxLines: widget.lines, semantics: refusedText(_fault != null), onChanged: _change, onFocus: _focus),
        if (_fault case final String fault) FaultLine(fault),
      ]);
}

/// Tells a screen reader that a text is refused, which a row says only next
/// to its field.
BoxSemantics refusedText(bool refused) => refused ? const BoxSemantics(invalid: true) : const BoxSemantics();

/// What is wrong with a value, under a control that no `SettingRow` holds.
class FaultLine extends StatelessWidget {
  const FaultLine(this.text, {this.tone = WorkTone.problem, super.key});

  final String text;
  final WorkTone tone;

  @override
  Widget build(BuildContext context) => StyledBox.text(text, semantics: const BoxSemantics(role: BoxRole.status), styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).inkOf(tone), fontSize: const Length.px(12))]);
}
