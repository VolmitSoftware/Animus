import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../parts/form/json_field.dart' show FaultLine;

/// A text that counts once it is left or Enter is pressed. Escape takes the
/// old one back, and a refused one stays with the reason under it.
class CommitText extends StatefulWidget {
  const CommitText({required this.value, required this.label, required this.onCommit, this.id, this.code = false, this.placeholder, this.disabled = false, super.key});

  final String value, label;

  /// Takes the text. Answers why it cannot, or null.
  final String? Function(String text) onCommit;
  final String? id, placeholder;
  final bool code, disabled;

  @override
  State<CommitText> createState() => _CommitTextState();
}

class _CommitTextState extends State<CommitText> {
  String? _typed, _fault;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(3), grow: 1, minWidth: Length.zero);

  void _commit() {
    final String? typed = _typed;
    if (typed == null) return;
    final String text = typed.trim();
    final String? fault = text == widget.value ? null : widget.onCommit(text);
    if (!mounted) return;
    setState(() {
      _fault = fault;
      if (fault == null) _typed = null;
    });
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || _typed == null) return false;
    setState(() => _typed = _fault = null);
    return true;
  }

  /// The id of the reason, which a screen reader reads with the field.
  String? get _why => widget.id == null ? null : '${widget.id}-why';

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        WorkText(
          id: widget.id,
          value: _typed ?? widget.value,
          label: widget.label,
          code: widget.code,
          placeholder: widget.placeholder,
          disabled: widget.disabled,
          semantics: _fault == null ? const BoxSemantics() : BoxSemantics(invalid: true, describedBy: _why),
          onChanged: (String text) => setState(() {
            _typed = text;
            _fault = null;
          }),
          onSubmitted: (String _) => _commit(),
          onFocus: (bool inside) {
            if (!inside) _commit();
          },
          onKey: _key,
        ),
        if (_fault case final String fault) StyledBox(id: _why, children: <Widget>[FaultLine(fault)]),
      ]);
}
