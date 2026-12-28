import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkProperties;

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../parts/form/ordered_rows.dart' show OrderedItem;
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_rows.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_scope.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/gui/named_rows.dart';
import '../../parts/gui/place_rows.dart';

final RegExp _constantName = RegExp(r'^[a-z][a-z0-9_]*$');

/// Where a menu opens, what closes it, and the names that its parts share.
class MenuTab extends StatelessWidget {
  const MenuTab(this.file, this.scope, {super.key});

  final FileContext file;
  final GuiScope scope;

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        openGroup(file, 'Menu', const <String>[r'$.offset', r'$.followPlayer', r'$.lockPosition', r'$.maxDistance', r'$.closeOnDeath', r'$.closeOnTeleport', r'$.show'], () => <Widget>[
              PlaceRow(file, r'$.offset', label: 'Opens at'),
              SwitchRow(file, r'$.followPlayer'),
              SwitchRow(file, r'$.lockPosition'),
              NumberRow(file, r'$.maxDistance', unit: 'blocks', min: 0, step: 0.5, placeholder: 'Never'),
              SwitchRow(file, r'$.closeOnDeath'),
              SwitchRow(file, r'$.closeOnTeleport'),
              GuiTextRow.condition(file, r'$.show', names: scope.names),
            ]),
        _constants(),
        namedActionsGroup(file, scope),
      ]);

  Widget _constants() => partGroup(
        file,
        'Constants',
        const <String>[r'$.vars'],
        () => <Widget>[
          NamedRows(
            file,
            r'$.vars',
            label: 'Constants',
            noun: 'constant',
            also: scope,
            nothing: 'No constants yet',
            valued: true,
            refuses: (String to) => _constantName.hasMatch(to) ? null : 'Use a-z, 0-9 and _, with a letter first',
            blank: (JsonMap now) {
              int next = now.length + 1;
              while (now.containsKey('value$next')) {
                next++;
              }
              return ('value$next', '0');
            },
            item: (String name, Object? value) => OrderedItem(
              name,
              content: NamedWords(name, '${value ?? ''}'),
              body: () => WorkProperties(depth: 1, children: <Widget>[GuiTextRow(file, childPath(r'$.vars', name), label: 'Value', mode: GuiTextMode.expression, names: scope.names, required: true)]),
            ),
          ),
        ],
        also: scope,
        depth: 0,
        startsOpen: asMap(file.at(r'$.vars')).isNotEmpty,
        summary: () => switch (asMap(file.at(r'$.vars')).length) { 0 => 'None', final int count => '$count' },
      );
}
