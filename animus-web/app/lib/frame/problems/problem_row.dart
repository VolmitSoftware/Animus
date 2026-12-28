import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/offline/document_fixes.dart';
import '../../model/animus_document.dart';
import '../../parts/form/setting_row.dart' show problemWords;
import '../../parts/row_fact.dart';
import '../file/file_editor.dart';

/// One problem of a file: the field and what is wrong with it, and a button
/// that puts it right where there is one.
class ProblemRow extends StatelessWidget {
  const ProblemRow(this.file, this.problem, {required this.id, this.fix, required this.onFix, super.key});

  final FileContext file;
  final Diagnostic problem;
  final String id;
  final DocumentFix? fix;
  final void Function(DocumentFix fix) onFix;

  static const BoxStyle _row = BoxStyle(minWidth: Length.zero);
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(vertical: Length.px(4)), leading: 1.4, wordBreaking: WordBreaking.breakWord);
  static const BoxStyle _fix = BoxStyle(padding: Insets.only(left: Length.px(34), right: Length.px(8), bottom: Length.px(6)));

  @override
  Widget build(BuildContext context) {
    final bool error = problem.severity == DiagnosticSeverity.error;
    final String words = problemWords(file, problem);
    return StyledBox(styles: const <BoxStyle>[
      _row
    ], children: <Widget>[
      WorkRow(
        id: id,
        name: '${error ? 'Problem' : 'Warning'}: $words',
        content: StyledBox.text(words, styles: const <BoxStyle>[_words]),
        leading: WorkMark(error ? 'Problem' : 'Warning', tone: error ? WorkTone.problem : WorkTone.warning, icon: error ? ArcaneIcon.circleX : ArcaneIcon.triangleAlert),
        marks: <Widget>[if (file.report.server.contains(problem)) const RowFact('Server')],
        onTap: () => file.editor.actions.openAt(file.kind, file.id, problem.path),
      ),
      if (fix case final DocumentFix fix)
        StyledBox(styles: const <BoxStyle>[_fix], children: <Widget>[Button.outline(label: fix.label, size: ButtonSize.sm, onPressed: () => onFix(fix))]),
    ]);
  }
}
