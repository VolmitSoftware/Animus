import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/plural.dart';
import 'editor_scope.dart';
import 'file/file_editor.dart';
import 'file/open_file.dart';
import 'problems/problems_panel.dart';
import 'same.dart';
import 'shortcut_keys.dart' show undoKeys;

/// The column at the right: what the open file looks like, a try of it, and
/// what is wrong with it.
class Dock extends StatelessWidget {
  const Dock({super.key});

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<(FileContext?, String?, Same?)>(
        read: (Editor editor) {
          final FileContext? file = editor.open.context;
          return (file, file == null ? null : editor.view.dockTabs[file.kind], file == null ? null : dockRests(file));
        },
        builder: (BuildContext context, Editor editor, (FileContext?, String?, Same?) now) {
          final FileContext? file = now.$1;
          if (file == null) return const StyledBox();
          final DockTab tab = dockTabOf(file);
          final WorkTabs<String> tabs = WorkTabs<String>(
            id: 'dock',
            label: 'Preview and problems',
            height: WorkSize.header,
            selected: tab.id,
            tabs: <WorkTab<String>>[for (final DockTab each in dockTabs(file)) dockWorkTab(file, each)],
            onSelected: (String id) => editor.view.change(() => editor.view.dockTabs[file.kind] = id),
          );
          return StyledBox(onKey: tab.apart ? null : (KeyPress press) => undoKeys(editor, press), styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            WorkBar.header(label: 'Dock', middle: tabs, end: editor.editorOf(file.kind).dockTools(file, tab.id)),
            WorkTabPanel(
              tabs: 'dock',
              label: tab.label,
              child: WorkFade(show: '${tab.keeps ? file.kind.wireName : file.key} ${tab.id}', fills: true, child: DockBody(file, tab.id)),
            ),
          ]);
        },
      );
}

/// What a tab of the dock holds, beside the file or on its page on a phone.
class DockBody extends StatelessWidget {
  const DockBody(this.file, this.tab, {super.key});

  final FileContext file;
  final String tab;

  @override
  Widget build(BuildContext context) => tab == problemsTab.id ? ProblemsPanel(file) : file.editor.editorOf(file.kind).dockBody(file, tab);
}

/// A tab of the dock, in the dock or in the header of a phone.
WorkTab<String> dockWorkTab(FileContext file, DockTab tab) => WorkTab<String>(tab.id, tab.label, mark: tab.id == problemsTab.id ? _problems(file) : null, disabledBecause: tab.disabledBecause);

/// The number of problems on the tab that lists them.
Widget? _problems(FileContext file) {
  final int errors = file.report.errors, warnings = file.report.warnings;
  if (errors > 0) return WorkCount(errors, tone: WorkTone.problem, label: countOf(errors, 'problem'));
  return warnings > 0 ? WorkCount(warnings, tone: WorkTone.warning, label: countOf(warnings, 'warning')) : null;
}
