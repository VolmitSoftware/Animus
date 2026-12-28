import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_catalog.dart';
import '../../logic/gui/gui_json.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_names.dart';
import '../../parts/gui/component_rows.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_scope.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/gui/icon_rows.dart' show iconWords;
import '../../parts/gui/look_icon.dart';
import '../../parts/gui/place_rows.dart';
import '../../parts/row_fact.dart';

const String componentsPath = r'$.components';

/// The parts of a menu, whose settings open under their rows.
class ComponentsTab extends StatelessWidget {
  const ComponentsTab(this.file, this.scope, {super.key});

  final FileContext file;
  final GuiScope scope;

  static Set<String> _ids(FileContext file) => <String>{for (final Object? each in asList(file.at(componentsPath))) ?asString(asMap(each)['id'])};

  static JsonMap _new(FileContext file, String type) {
    final Set<String> taken = _ids(file);
    int next = asList(file.at(componentsPath)).length + 1;
    while (taken.contains('$type$next')) {
      next++;
    }
    return newMenuComponent(type, '$type$next');
  }

  /// "0, 1.2, 0".
  static String _place(JsonMap part) => <String>[for (int at = 0; at < 3; at++) WorkNumber.write(asDouble(asList(part['offset']).elementAtOrNull(at)) ?? 0)].join(', ');

  @override
  Widget build(BuildContext context) => OrderedRows(
        file,
        componentsPath,
        label: 'Components',
        noun: 'component',
        keeps: true,
        also: scope,
        nothing: 'No components yet',
        adds: (void Function(Object? value) add, {String? disabledBecause}) => ArcaneDropdownMenu(
          trigger: Button(label: 'Add component', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm),
          items: <ArcaneMenuItem>[
            for (final MapEntry<String, String>(key: String type, value: String label) in componentTypeLabels.entries) MenuItemAction(label: label, onSelect: () => add(_new(file.latest, type))),
          ],
        ),
        copy: (Object? twin) => <String, Object?>{...asMap(twin), 'id': freeCopyId(asString(asMap(twin)['id']) ?? 'component', _ids(file.latest))},
        removed: (Object? value) => 'Removed ${asString(asMap(value)['id']) ?? 'the component'}',
        item: (int index, Object? value) {
          final JsonMap part = asMap(value), data = asMap(part['data']), look = componentLook(data);
          final String name = asString(part['id']) ?? 'Component ${index + 1}', type = asString(data['type']) ?? '';
          final String kind = componentTypeLabels[type] ?? type;
          return OrderedItem(
            name,
            leading: LookIcon(look, type: type),
            content: NamedWords(name, look.isEmpty ? kind : '$kind, ${iconWords(look)}'),
            marks: <Widget>[if (!file.phone) RowFact(_place(part))],
            body: () => _form(index, part),
          );
        },
      );

  Widget _form(int index, JsonMap part) {
    final String path = indexPath(componentsPath, index);
    String at(String keys) => below(path, keys);
    return WorkProperties(depth: 1, children: <Widget>[
      SettingRow(
        file,
        at('id'),
        control: (String id) => NameField(
          id: id,
          name: asString(part['id']) ?? '',
          label: 'Name',
          refuses: (String to) => to.isEmpty ? 'Needs a name' : (_ids(file.latest).contains(to) ? '"$to" is taken' : null),
          // The actions that turn the pages of a list find it by its name.
          onRename: (String to) => renameTarget(file, at('id'), to, type: 'navigate', field: 'list', from: asString(part['id']), to: to, step: 'rename component'),
        ),
      ),
      PlaceRow(file, at('offset'), label: 'Position'),
      ...componentRows(file, at('data'), scope),
      GuiTextRow.condition(file, at('show'), names: scope.names),
      _motion(at('motion')),
    ]);
  }

  Widget _motion(String path) {
    final FileContext tidy = file.tidy(path);
    final JsonMap motion = asMap(file.at(path));
    String at(String key) => childPath(path, key);
    Widget turn(List<String> keys, String label, {required bool words}) => IconButton(
          icon: ArcaneIcon.variable(size: IconSize.sm),
          tooltip: words ? '$label as a number' : '$label from an expression',
          size: ButtonSize.iconSm,
          onPressed: () {
            final JsonMap now = asMap(tidy.latest.at(path));
            tidy.whole.expect(at(keys.first));
            tidy.latest.editAll(<String, Object?>{
              for (final String key in keys) at(key): words ? num.tryParse(asString(now[key]) ?? '') : '${now[key] ?? 0}',
            }, step: changeStep(label));
          },
        );
    Widget one(String key, String label, {required double standard, double? min, double? max, String? unit, String? tip}) {
      final bool words = motion[key] is String;
      final List<Widget> tools = <Widget>[if (words || file.advanced) turn(<String>[key], label, words: words)];
      return words
          ? GuiTextRow(tidy, at(key), label: label, tip: tip, mode: GuiTextMode.expression, names: scope.names, required: true, tools: tools)
          : NumberRow(tidy, at(key), label: label, tip: tip, standard: standard, min: min, max: max, step: unit == 'ticks' ? 1 : .1, whole: unit == 'ticks', unit: unit, tools: tools);
    }

    const List<String> axes = <String>['x', 'y', 'z'];
    return partGroup(
      tidy,
      'Motion',
      <String>[path],
      () => <Widget>[
        if (axes.any((String each) => motion[each] is String))
          for (final String each in axes) one(each, 'Shift ${each.toUpperCase()}', standard: 0, unit: 'blocks')
        else
          PartsRow(tidy, <String>[for (final String each in axes) at(each)], label: 'Shift', tip: 'Blocks from its position.', standards: const <double>[0, 0, 0], tools: <Widget>[if (file.advanced) turn(axes, 'Shift', words: false)]),
        one('scale', 'Scale', standard: 1, min: 0),
        one('ticks', 'Time', standard: 3, min: 0, max: 59, unit: 'ticks', tip: 'How long it takes to a new place or size.'),
      ],
      also: scope,
    );
  }
}
