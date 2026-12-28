import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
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

/// The parts of a tab, in two columns where there is room. What a search finds
/// stands under each other, for the tabs have the columns then.
class TabColumn extends StatelessWidget {
  const TabColumn(this.file, this.children, {super.key});

  final FileContext file;
  final List<Widget> children;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);

  /// How many rows [part] is tall, counted by the settings that it shows.
  int _tall(Widget part) => switch (part) {
        SettingGroup() => part.tall,
        SettingPlace(:final Iterable<String> places) => 1 + file.settings.where((SettingEntry each) => (file.tab == null || each.tab == file.tab!.slug) && places.any((String path) => pathWithin(each.path, file.full(path)))).length,
        _ => 1,
      };

  @override
  Widget build(BuildContext context) => file.finding ? StyledBox(styles: const <BoxStyle>[_column], children: children) : WorkColumns(heights: <int>[for (final Widget each in children) _tall(each)], children: children);
}
