import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_catalog.dart' show hologramRefusedActions;
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_rows.dart';
import '../../parts/gui/gui_rows.dart';

final Map<String, String> _refused = <String, String>{for (final String type in hologramRefusedActions) type: type == 'close' ? 'A hologram has no window' : 'A hologram has no named lists'};

/// What a click on a hologram does, and the box that takes it.
class ClicksTab extends StatelessWidget {
  const ClicksTab(this.file, this.names, {super.key});

  final FileContext file;
  final ExpressionNames names;

  @override
  Widget build(BuildContext context) {
    final FileContext tidy = file.tidy(r'$.hitbox');
    return StyledBox(children: <Widget>[
      partGroup(
        file,
        'Actions',
        const <String>[r'$.actions'],
        () => <Widget>[ActionRows(file, r'$.actions', label: 'Actions', names: names, unavailable: _refused, keeps: false)],
        also: names.animations.join('\n'),
        depth: 0,
        startsOpen: true,
        summary: () => switch (asList(file.at(r'$.actions')).length) { 0 => 'None', final int count => '$count' },
      ),
      partGroup(
        tidy,
        'Click box',
        const <String>[r'$.hitbox'],
        () => <Widget>[
          NumberRow(tidy, r'$.hitbox.width', unit: 'blocks', min: 0.01, max: 64, step: 0.1, standard: 1.2),
          NumberRow(tidy, r'$.hitbox.height', unit: 'blocks', min: 0.01, max: 64, step: 0.05, standard: 0.35),
          SwitchRow(tidy, r'$.hitbox.perLine'),
        ],
        depth: 0,
        startsOpen: asMap(file.at(r'$.hitbox')).isNotEmpty,
      ),
    ]);
  }
}
