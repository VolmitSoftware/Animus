import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../parts/form/json_field.dart' show FaultLine, refusedText;

/// Takes a new name for something that has its name in a heading. It is there
/// until the name counts: with Enter, or when the field is left. Escape keeps
/// the old one.
class RenameField extends StatefulWidget {
  const RenameField({required this.id, required this.name, required this.label, required this.refuses, required this.onRename, required this.onDone, super.key});

  final String id, name, label;

  /// Why the name cannot be this, or null.
  final String? Function(String to) refuses;
  final ValueChanged<String> onRename;
  final VoidCallback onDone;

  @override
  State<RenameField> createState() => _RenameFieldState();
}

class _RenameFieldState extends State<RenameField> {
  late String _typed = widget.name;
  String? _fault;
  bool _done = false;

  void _commit() {
    if (_done) return;
    final String to = _typed.trim();
    final String? fault = to == widget.name ? null : widget.refuses(to);
    if (fault != null) {
      if (mounted) setState(() => _fault = fault);
      return;
    }
    _done = true;
    if (to != widget.name) widget.onRename(to);
    widget.onDone();
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape) return false;
    _done = true;
    widget.onDone();
    return true;
  }

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _box
      ], children: <Widget>[
        WorkText(
          id: widget.id,
          value: _typed,
          label: widget.label,
          code: true,
          semantics: refusedText(_fault != null),
          autofocus: true,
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
        if (_fault case final String fault) FaultLine(fault),
      ]);
}
