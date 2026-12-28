import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/route_fields.dart';
import '../../../logic/npc/route_model.dart' show navigationModule, routeMaxWait;
import '../../../logic/page/setting_index.dart';
import '../../../parts/form/module_rows.dart' show modulePath;
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../npc_values.dart';
import '../state_rows.dart';

const String _group = 'Pauses';
final String _path = '${modulePath(navigationModule)}.pause';

List<SettingEntry> pauseSettings(String navigation, String tab) => <SettingEntry>[
      SettingEntry('$navigation.pause.playerRange', 'Near players', tab: tab, group: _group, module: navigationModule, words: const <String>['stop', 'wait', 'halt'], tip: 'Stops while a player is this close.'),
      SettingEntry('$navigation.pause.onClick', 'On click', tab: tab, group: _group, module: navigationModule, words: const <String>['stop'], tip: 'Stops when a player right-clicks the NPC.'),
      SettingEntry('$navigation.pause.ticks', 'For', tab: tab, group: _group, module: navigationModule, words: const <String>['pause length'], tip: 'How long it stands still.'),
      SettingEntry('$navigation.pause.lockoutTicks', 'Wait before next', tab: tab, group: _group, module: navigationModule, advanced: true, words: const <String>['pause lockout'], tip: 'No new pause for this long after one starts.'),
    ];

/// It stops walking for a while when a player comes near or clicks it.
class PauseGroup extends StatelessWidget implements SettingPlace {
  const PauseGroup(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_path];

  String? _summary() {
    final JsonMap pause = asMap(values.at(const <String>['modules', navigationModule, 'pause']));
    final List<String> set = <String>[
      if (asDouble(pause['playerRange']) case final double range) 'Near players ${jsonNumber(range)}',
      if (pause['onClick'] == true) 'On click',
    ];
    return set.isEmpty ? null : set.join(', ');
  }

  String? _from(String key) => values.from('modules.$navigationModule.pause.$key');
  Object? _inherited(String key) => values.inherited('modules.$navigationModule.pause.$key');

  NumberRow _seconds(FileContext pause, String key, {required int standard, required int least}) => NumberRow(
        pause,
        '$_path.$key',
        min: ticksToSeconds(least).toDouble(),
        max: ticksToSeconds(routeMaxWait).toDouble(),
        step: .5,
        unit: 's',
        standard: ticksToSeconds(standard).toDouble(),
        read: (double ticks) => ticksToSeconds(ticks.round()).toDouble(),
        write: secondsToTicks,
        from: _from(key),
        inherited: _inherited(key),
      );

  @override
  Widget build(BuildContext context) {
    final FileContext pause = file.tidy(_path);
    return SettingGroup(
      file,
      label: _group,
      paths: <String>[_path],
      also: values,
      summary: _summary,
      rows: () => <Widget>[
        NumberRow(pause, '$_path.playerRange', min: 0, max: 64, unit: 'blocks', placeholder: 'Never', from: _from('playerRange'), inherited: _inherited('playerRange')),
        StateRow(pause, '$_path.onClick', values, at: const <String>['modules', navigationModule, 'pause', 'onClick']),
        _seconds(pause, 'ticks', standard: 20, least: 1),
        if (file.advanced || file.at('$_path.lockoutTicks') != null) _seconds(pause, 'lockoutTicks', standard: 0, least: 0),
      ],
    );
  }
}
