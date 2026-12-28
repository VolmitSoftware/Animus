import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../model/animus_document.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';

/// The first settings of a tab, which stand there without a name over them.
/// Like a [SettingGroup] it is built again only when something at [paths] or
/// [also] has changed.
class LooseRows extends StatelessWidget implements SettingPlace {
  const LooseRows(this.file, {required this.group, required this.paths, required this.rows, this.also, super.key});

  final FileContext file;

  /// What Find a setting calls them.
  final String group;
  final List<String> paths;
  final List<Widget> Function() rows;
  final Object? also;

  @override
  Iterable<String> get places => paths;

  static const BoxStyle _heading = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));

  @override
  Widget build(BuildContext context) => Watch<(int?,)>(
        read: (Editor editor) => (paths.map((String path) => editor.reveal.lights(file.kind, file.id, file.full(path))).nonNulls.firstOrNull,),
        also: (
          file.key,
          file.root,
          file.parts(paths),
          <String>[for (final String path in paths) for (final Diagnostic each in file.problemsAt(path)) '${each.path} ${each.message}'].join('\n'),
          file.advanced,
          file.found,
          file.phone,
          also,
        ),
        builder: (BuildContext context, Editor editor, (int?,) now) => file.finding ? _found() : WorkProperties(children: rows()),
      );

  Widget _found() {
    final List<Widget> shown = shownRows(file, rows());
    if (shown.isEmpty) return const StyledBox();
    return StyledBox(tag: BoxTag.section, children: <Widget>[
      StyledBox(styles: const <BoxStyle>[_heading], children: <Widget>[WorkHeading(file.tab == null ? group : '${file.tab!.label}, $group')]),
      WorkProperties(children: shown),
    ]);
  }
}

/// The parts of a tab under each other. A group that closes keeps the ones
/// below it in place.
class TabColumn extends StatelessWidget {
  const TabColumn(this.children, {super.key});

  final List<Widget> children;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_column], children: children);
}
