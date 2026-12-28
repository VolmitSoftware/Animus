import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_names.dart';
import '../../parts/gui/component_rows.dart' show freeCopyId;
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/gui/preset_notice.dart';
import '../../parts/gui/style_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import 'hologram_view.dart';
import 'line_rows.dart';

/// The lines of a hologram, of one of its pages or of a variant.
class LinesTab extends StatelessWidget {
  const LinesTab(this.file, this.names, {super.key});

  final FileContext file;
  final ExpressionNames names;

  @override
  Widget build(BuildContext context) => Watch<HologramView>(
        read: (Editor editor) => HologramView.of(file),
        also: (file, names.animations.join('\n')),
        builder: (BuildContext context, Editor editor, HologramView view) => _tab(view),
      );

  Widget _tab(HologramView view) {
    final Map<String, String> choices = HologramView.choices(file);
    if (file.finding) {
      return StyledBox(children: <Widget>[
        if (file.shows(view.lines)) LineRows(view, names),
        if (file.advanced) ...<Widget>[_pages(view), _variants(view)],
      ]);
    }
    return StyledBox(children: <Widget>[
      PresetNotice(file),
      if (choices.length > 1 || !choices.containsKey('own'))
        WorkProperties(children: <Widget>[
          WorkProperty(
            label: 'Lines of',
            tip: 'Each page and each variant has lines of its own. The picture shows the ones that are edited.',
            control: ChoiceField<String>(
              label: 'Lines of',
              beside: false,
              value: view.key,
              options: <Pick<String>>[for (final MapEntry<String, String> each in choices.entries) Pick<String>(each.key, each.value)],
              onChanged: (String key) => HologramView.show(file, key),
            ),
          ),
        ]),
      if (view.takesLines)
        GuiNotice(
          '${choices[view.key]} takes the lines of the hologram',
          tone: WorkTone.neutral,
          acts: <Widget>[GuiAct('Set here', () => file.latest.edit(view.lines, HologramView.firstLines(asMap(file.latest.document.json)), step: 'replace the lines'))],
        )
      else
        LineRows(view, names),
      if (file.advanced) ...<Widget>[_pages(view), _variants(view)],
    ]);
  }

  static String _count(int count) => count == 0 ? 'None' : '$count';

  Widget _show(String key, String name) => IconButton(icon: ArcaneIcon.eye(size: IconSize.sm), tooltip: 'Show the lines of $name', size: ButtonSize.iconSm, onPressed: () => HologramView.show(file, key));

  // ---- pages ----------------------------------------------------------------

  Widget _pages(HologramView view) => partGroup(
        file,
        'Pages',
        const <String>[pagesPath],
        () => <Widget>[
          OrderedRows(
            file,
            pagesPath,
            label: 'Pages',
            noun: 'page',
            max: 64,
            also: view.page,
            nothing: 'No pages yet',
            copy: (Object? twin) => _copy(twin, 'page', pagesPath),
            removed: (Object? value) => 'Removed ${partName(value, 'page', 0)} with ${countOf(asList(asMap(value)['lines']).length, 'line')}',
            adds: (void Function(Object? value) add, {String? disabledBecause}) => GuiAct('Add page', _addPage, adds: true, because: disabledBecause),
            item: (int index, Object? value) {
              final String name = partName(value, 'page', index), path = indexPath(pagesPath, index);
              return OrderedItem(
                name,
                marks: <Widget>[RowFact(countOf(asList(asMap(value)['lines']).length, 'line')), if (view.page == index) const RowFact('Shown')],
                tools: <Widget>[if (view.page != index) _show('page:$index', name)],
                body: () => WorkProperties(depth: 1, children: <Widget>[
                  _name(path, value, 'page', pagesPath),
                  GuiTextRow.condition(file, childPath(path, 'show'), names: names),
                ]),
              );
            },
          ),
        ],
        also: (view.page, names.animations.length),
        depth: 0,
        startsOpen: asList(file.at(pagesPath)).isNotEmpty,
        summary: () => _count(asList(file.at(pagesPath)).length),
      );

  /// The server refuses lines beside pages, so the first page takes them.
  void _addPage() {
    final FileContext now = file.latest;
    final JsonMap json = asMap(now.document.json);
    final List<Object?> pages = asList(json['pages']), lines = asList(json['lines']);
    HologramView.showNext(file, pagesPath);
    now.edit(
      r'$',
      <String, Object?>{
        for (final MapEntry<String, Object?> each in json.entries)
          if (each.key != 'lines' && each.key != 'pages') each.key: each.value,
        'pages': <Object?>[
          ...pages,
          <String, Object?>{'id': _free('page', pagesPath), 'lines': pages.isEmpty && lines.isNotEmpty ? deepCopy(lines) : <Object?>['&fPage ${pages.length + 1}']},
        ],
      },
      step: 'add page',
    );
  }

  // ---- variants -------------------------------------------------------------

  Widget _variants(HologramView view) => partGroup(
        file,
        'Variants',
        const <String>[variantsPath],
        () => <Widget>[
          OrderedRows(
            file,
            variantsPath,
            label: 'Variants',
            noun: 'variant',
            max: 64,
            also: view.variant,
            nothing: 'No variants yet',
            copy: (Object? twin) => _copy(twin, 'variant', variantsPath),
            removed: (Object? value) => 'Removed ${partName(value, 'variant', 0)}',
            adds: (void Function(Object? value) add, {String? disabledBecause}) => GuiAct('Add variant', () {
              HologramView.showNext(file, variantsPath);
              add(<String, Object?>{
                'id': _free('variant', variantsPath),
                'priority': 0,
                'when': 'time.hour >= 20',
                'presentation': <String, Object?>{'lines': HologramView.firstLines(asMap(file.latest.document.json))},
              });
            }, adds: true, because: disabledBecause),
            item: (int index, Object? value) {
              final String name = partName(value, 'variant', index), path = indexPath(variantsPath, index);
              return OrderedItem(
                name,
                marks: <Widget>[if (view.variant == index) const RowFact('Shown')],
                tools: <Widget>[if (view.variant != index) _show('variant:$index', name)],
                body: () => WorkProperties(depth: 1, children: <Widget>[
                  _name(path, value, 'variant', variantsPath),
                  GuiTextRow(file, childPath(path, 'when'), mode: GuiTextMode.expression, names: names),
                  NumberRow(file, childPath(path, 'priority'), whole: true, placeholder: '0'),
                  styleGroup(file, '$path.presentation.style', facing: 'center', through: true),
                ]),
              );
            },
          ),
        ],
        also: (view.variant, names.animations.length),
        depth: 0,
        startsOpen: asList(file.at(variantsPath)).isNotEmpty,
        summary: () => _count(asList(file.at(variantsPath)).length),
      );

  // ---- names ----------------------------------------------------------------

  Set<String> _taken(String list) => <String>{for (final Object? each in asList(file.latest.at(list))) ?asString(asMap(each)['id'])};

  String _free(String noun, String list) {
    final Set<String> taken = _taken(list);
    int next = asList(file.latest.at(list)).length + 1;
    while (taken.contains('$noun$next')) {
      next++;
    }
    return '$noun$next';
  }

  JsonMap _copy(Object? twin, String noun, String list) => <String, Object?>{...asMap(twin), 'id': freeCopyId(asString(asMap(twin)['id']) ?? noun, _taken(list))};

  Widget _name(String path, Object? value, String noun, String list) {
    final String id = asString(asMap(value)['id']) ?? '';
    return SettingRow(
      file,
      childPath(path, 'id'),
      control: (String control) => NameField(
        id: control,
        name: id,
        label: 'Name',
        refuses: (String to) => to.isEmpty ? 'Needs a name' : (_taken(list).contains(to) ? '"$to" is taken' : null),
        // A click can turn to a page by its name.
        onRename: (String to) => noun == 'page' && id.isNotEmpty
            ? renameTarget(file, childPath(path, 'id'), to, type: 'navigate', field: 'target', from: id, to: to, step: 'rename page')
            : file.latest.edit(childPath(path, 'id'), to, step: 'rename $noun'),
      ),
    );
  }
}
