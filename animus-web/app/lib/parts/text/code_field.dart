import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

/// Text with numbered lines, such as a script or a long value.
class CodeField extends StatelessWidget {
  const CodeField({required this.text, required this.onChanged, required this.label, this.id, this.control, this.coloring, this.problems = const <WorkProblem>[], this.lines = 16, this.readOnly = false, this.autofocus = false, this.onFocus, super.key});

  final String text;
  final ValueChanged<String> onChanged;

  /// What a screen reader calls it.
  final String label;
  final String? id;

  /// For a jump to a line.
  final CaretControl? control;

  /// `jsonColoring`, or one of the language of the text.
  final WorkColoring? coloring;
  final List<WorkProblem> problems;

  /// How many lines it shows before it scrolls.
  final int lines;
  final bool readOnly, autofocus;
  final ValueChanged<bool>? onFocus;

  @override
  Widget build(BuildContext context) => WorkCode(id: id, text: text, onChanged: onChanged, label: label, control: control, coloring: coloring, problems: problems, maxLines: lines, readOnly: readOnly, autofocus: autofocus, onFocus: onFocus);
}
