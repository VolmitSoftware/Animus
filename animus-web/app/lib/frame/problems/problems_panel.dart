import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/offline/document_fixes.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../editor_scope.dart';
import '../file/file_editor.dart';
import '../file/file_report.dart';
import 'problem_row.dart';

/// Everything that is wrong with the open file. A row leads to the field,
/// and what can be put right by itself has a button for it.
class ProblemsPanel extends StatefulWidget {
  const ProblemsPanel(this.file, {super.key});

  final FileContext file;

  @override
  State<ProblemsPanel> createState() => _ProblemsPanelState();
}

class _ProblemsPanelState extends State<ProblemsPanel> {
  /// Finding fixes tries them on the file, so they are kept with it.
  FileReport? _for;
  List<DocumentFix> _fixes = const <DocumentFix>[];

  static const BoxStyle _bar = BoxStyle(padding: Insets.only(left: Length.px(8), right: Length.px(8), top: Length.px(8), bottom: Length.px(4)));
  static const BoxStyle _others = BoxStyle(margin: Insets.only(top: Length.px(6)), padding: Insets.only(top: Length.px(4)));

  List<DocumentFix> _fixesOf(FileReport report) {
    if (!identical(report, _for)) {
      _for = report;
      _fixes = fixesFor(report.document, problems: <Diagnostic>[...report.document.diagnostics, for (final Diagnostic each in report.problems) if (each.code == leftOverCode) each]);
    }
    return _fixes;
  }

  void _use(List<DocumentFix> fixes) {
    final FileContext file = widget.file.latest;
    file.edit(r'$', applyFixes(file.document.json, fixes), step: fixes.length == 1 ? 'fix ${_name(file)}' : 'fix ${countOf(fixes.length, 'problem')} of ${_name(file)}');
    file.editor.toasts.undoable(fixes.length == 1 ? 'Fixed' : 'Fixed ${countOf(fixes.length, 'problem')}');
  }

  String _name(FileContext file) => file.editor.actions.nameOf(file.kind, file.id);

  @override
  Widget build(BuildContext context) => Watch<List<LibraryEntry>>(
        read: (Editor editor) => editor.store.libraryAttention(),
        also: (identityHashCode(widget.file.report), widget.file.advanced, widget.file.phone, widget.file.store.hasCodeDraft(widget.file.kind, widget.file.id)),
        builder: (BuildContext context, Editor editor, List<LibraryEntry> all) {
          final FileContext file = widget.file;
          final List<Diagnostic> problems = file.report.problems;
          final List<DocumentFix> fixes = _fixesOf(file.report);
          final int others = all.where((LibraryEntry each) => each.problems > 0 && each.key != file.key).length;
          final Widget rest = WorkList(label: 'Other files', children: <Widget>[
            WorkRow(id: 'other-problems', name: '${countOf(others, 'more file')} ${others == 1 ? 'has' : 'have'} problems', onTap: editor.actions.overview),
          ]);
          if (problems.isEmpty) {
            return StyledBox(styles: const <BoxStyle>[
              _fill
            ], children: <Widget>[
              WorkEmpty(title: file.store.hasCodeDraft(file.kind, file.id) ? 'The code is not used yet' : 'No problems'),
              if (others > 0) rest,
            ]);
          }
          return WorkScroll(
            child: StyledBox(children: <Widget>[
              if (fixes.length > 1)
                StyledBox(styles: const <BoxStyle>[
                  _bar
                ], children: <Widget>[
                  Button.outline(label: 'Fix all ${fixes.length}', size: ButtonSize.sm, onPressed: () => _use(fixes)),
                ]),
              WorkList(label: 'Problems', children: <Widget>[
                for (final (int at, Diagnostic each) in problems.indexed)
                  ProblemRow(
                    file,
                    each,
                    id: 'problem-$at',
                    fix: fixes.where((DocumentFix fix) => fix.path == each.path && !file.report.server.contains(each)).firstOrNull,
                    onFix: (DocumentFix fix) => _use(<DocumentFix>[fix]),
                  ),
              ]),
              if (others > 0) StyledBox(styles: <BoxStyle>[_others, BoxStyle(border: BoxLines.only(top: BoxLine(1, WorkColors.of(context).divider)))], children: <Widget>[rest]),
            ]),
          );
        },
      );

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero);
}
