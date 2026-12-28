import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/library/file_rows.dart';
import '../../frame/same.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/fold_group.dart';
import '../../parts/mono.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../server/fact_row.dart' show RowPicture;
import 'server_rows.dart' show overviewKey;

/// Opens a file at its first problem.
void openAtProblem(Editor editor, DocumentKind kind, String id) {
  final AnimusDocument? document = editor.store.document(kind, id);
  final String? path = document == null ? null : editor.reports.of(document).problems.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).firstOrNull?.path;
  path == null || path.isEmpty || path == r'$' ? editor.actions.open(kind, id) : editor.actions.openAt(kind, id, path);
}

/// Every file with a problem, of all kinds.
class ProblemFiles extends StatefulWidget {
  const ProblemFiles({super.key});

  @override
  State<ProblemFiles> createState() => _ProblemFilesState();
}

class _ProblemFilesState extends State<ProblemFiles> {
  final WorkListPlace _place = WorkListPlace();

  /// From here on only the rows in sight are built.
  static const int _many = 100;
  static const BoxStyle _long = BoxStyle(height: Length.px(420), display: BoxDisplay.flex, direction: FlexDirection.column);

  @override
  Widget build(BuildContext context) => Watch<(Same, bool)>(
        read: (Editor editor) => (Same(editor.store.libraryAttention().where((LibraryEntry each) => each.problems > 0).toList()), editor.view.fileState(overviewKey).open['problems'] ?? true),
        builder: (BuildContext context, Editor editor, (Same, bool) now) {
          final List<LibraryEntry> files = now.$1.values.cast<LibraryEntry>();
          if (files.isEmpty) return const StyledBox();
          return FoldGroup(
            label: 'Files with problems',
            open: now.$2,
            onToggle: (bool open) => editor.view.change(() => editor.view.fileState(overviewKey).open['problems'] = open),
            marks: <Widget>[WorkCount(files.length, tone: WorkTone.problem, label: countOf(files.length, 'file'))],
            builder: () => files.length < _many
                ? WorkList(label: 'Files with problems', children: <Widget>[for (final LibraryEntry each in files) _row(editor, each)])
                : StyledBox(styles: const <BoxStyle>[_long], children: <Widget>[WorkLongList(label: 'Files with problems', place: _place, ids: <String>[for (final LibraryEntry each in files) _id(each)], row: (int at) => _row(editor, files[at]))]),
          );
        },
      );

  static String _id(LibraryEntry entry) => 'problem:${entry.key}';

  static WorkRow _row(Editor editor, LibraryEntry entry) => WorkRow(
        id: _id(entry),
        name: entry.name,
        leading: RowPicture(FileFace(entry)),
        marks: <Widget>[RowFact(countOf(entry.problems, 'problem'))],
        onTap: () => openAtProblem(editor, entry.kind, entry.id),
        menu: fileRowMenu(editor, entry),
      );
}

/// What a picked folder or zip had besides the files of the editor, and which
/// files were brought to the schema of today.
class FileLists extends StatelessWidget {
  const FileLists({super.key});

  static const int _longest = 200;
  static const BoxStyle _paths = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(2), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(6)));
  static const BoxStyle _path = BoxStyle(wordBreaking: WordBreaking.anywhere, leading: 1.4);

  @override
  Widget build(BuildContext context) => Watch<(List<String>, List<String>, bool, bool, bool)>(
        read: (Editor editor) {
          final Map<String, bool> open = editor.view.fileState(overviewKey).open;
          return (editor.store.ignored, editor.store.upgraded, editor.advanced, open['unread'] ?? false, open['upgraded'] ?? false);
        },
        builder: (BuildContext context, Editor editor, (List<String>, List<String>, bool, bool, bool) now) => StyledBox(children: <Widget>[
          if (now.$1.isNotEmpty) _group(context, editor, 'unread', 'Files not read', now.$1, open: now.$4),
          if (now.$3 && now.$2.isNotEmpty) _group(context, editor, 'upgraded', 'Upgraded files', now.$2, open: now.$5),
        ]),
      );

  static Widget _group(BuildContext context, Editor editor, String id, String label, List<String> paths, {required bool open}) => FoldGroup(
        label: label,
        open: open,
        onToggle: (bool open) => editor.view.change(() => editor.view.fileState(overviewKey).open[id] = open),
        marks: <Widget>[WorkCount(paths.length, label: countOf(paths.length, 'file'))],
        builder: () => StyledBox(tag: BoxTag.ul, styles: const <BoxStyle>[
          _paths
        ], children: <Widget>[
          for (final String path in paths.take(_longest)) StyledBox.text(path, tag: BoxTag.li, styles: <BoxStyle>[monoOf(WorkColors.of(context)), _path]),
          if (paths.length > _longest) StyledBox.text('and ${countOf(paths.length - _longest, 'file')} more', tag: BoxTag.li),
        ]),
      );
}
