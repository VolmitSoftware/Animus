import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/page/setting_index.dart';
import '../../parts/no_matches.dart';
import '../../parts/row_fact.dart';
import '../editor_view.dart';
import 'file_editor.dart';

/// The field of Find a setting, for the key that leads there.
const String findSettingId = 'find-setting';

/// Finds rows of the open file by what they are called, from every tab.
class FindSetting extends StatelessWidget {
  const FindSetting(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) {
    final FileState state = file.state;
    final int set = file.settings.where((SettingEntry each) => isSet(each, file.document.json)).length;
    return WorkBar.header(
      label: 'Settings',
      gap: 8,
      middle: StyledBox(styles: const <BoxStyle>[_grow], children: <Widget>[
        WorkSearch(
          id: findSettingId,
          label: 'Find a setting',
          value: state.find,
          matches: file.found?.entries.length,
          onChanged: (String text) => file.editor.view.change(() => state.find = text),
        ),
      ]),
      end: <Widget>[
        WorkChoice<bool>(
          label: 'Settings shown',
          value: state.onlySet,
          options: <WorkOption<bool>>[const WorkOption<bool>(false, 'All'), WorkOption<bool>(true, 'Set $set')],
          onChanged: (bool only) => file.editor.view.change(() => state.onlySet = only),
        ),
      ],
    );
  }

  static const BoxStyle _grow = BoxStyle(grow: 1, minWidth: Length.zero);
}

/// What was found: the rows themselves, from every tab under each other.
/// Those of a map or a stage lead to their place.
class FoundRows extends StatelessWidget {
  const FoundRows(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column);

  @override
  Widget build(BuildContext context) {
    final List<SettingEntry> found = file.found!.entries;
    if (found.isEmpty) {
      return NoMatches(() => file.editor.view.change(() => file.state
        ..find = ''
        ..onlySet = false));
    }
    final Map<String, FileTab> tabs = <String, FileTab>{for (final FileTab tab in file.editor.editorOf(file.kind).tabs(file)) tab.slug: tab};
    bool leads(SettingEntry each) => tabs[each.tab]?.fills ?? false;
    final List<SettingEntry> elsewhere = <SettingEntry>[for (final SettingEntry each in found) if (tabs.containsKey(each.tab) && leads(each)) each];
    final Set<String> here = <String>{for (final SettingEntry each in found) if (!leads(each)) each.tab};
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      if (here.isNotEmpty)
        WorkColumns(heights: <int>[
          for (final FileTab tab in tabs.values)
            if (here.contains(tab.slug)) found.where((SettingEntry each) => each.tab == tab.slug).length,
        ], children: <Widget>[
          for (final FileTab tab in tabs.values)
            if (here.contains(tab.slug)) StyledBox(key: ValueKey<String>(tab.slug), styles: const <BoxStyle>[_column], children: <Widget>[file.editor.editorOf(file.kind).body(file.onTab(tab), tab.slug)]),
        ]),
      if (elsewhere.isNotEmpty)
        WorkList(label: 'Settings in other places', children: <Widget>[
          for (final (int at, SettingEntry each) in elsewhere.indexed)
            WorkRow(
              id: 'found-$at',
              name: each.label,
              marks: <Widget>[RowFact('${tabs[each.tab]!.label}, ${each.group}')],
              tools: <Widget>[Button.ghost(label: 'Show', semanticLabel: 'Show ${each.label}', size: ButtonSize.sm, onPressed: () => _show(each))],
              keepsTools: true,
              onTap: () => _show(each),
            ),
        ]),
    ]);
  }

  void _show(SettingEntry each) => file.editor.actions.openAt(file.kind, file.id, placeOf(each, file.document.json));
}
