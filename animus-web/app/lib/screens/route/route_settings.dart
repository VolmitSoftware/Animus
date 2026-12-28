import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_fields.dart';
import '../../logic/npc/route_model.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/plural.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart';
import 'point_form.dart' show stylePicks;
import 'route_tools.dart' show orderSelect;
import 'route_work.dart';
import 'wait_field.dart';

const String _group = 'Route settings';

const List<(String, String, List<String>)> _named = <(String, String, List<String>)>[
  ('points', 'Points', <String>['waypoints', 'path']),
  ('guides', 'Guides', <String>['diamonds', 'helper spots']),
  ('order', 'Order', <String>['random', 'wander', 'back and forth', 'patrol']),
  ('loop', 'Loop', <String>['repeat', 'circle']),
  ('speed', 'Speed', <String>['fast', 'slow', 'blocks a second']),
  ('mode', 'Travel', <String>['walk', 'swim', 'fly']),
  ('style', 'Style', <String>['sneak', 'sprint', 'crawl', 'glide']),
  ('waitTicks', 'Wait', <String>['pause', 'rest', 'seconds']),
  ('seed', 'Random picks', <String>['seed']),
  ('startOffset', 'Start at', <String>['first', 'random start']),
  ('jitter', 'Spread', <String>['jitter', 'offset']),
  ('linkDistance', 'Link reach', <String>['distance', 'neighbours']),
  ('wander', 'Wander', <String>['roam', 'radius']),
];

/// The settings of a route that begins at [base], for the tab [tab].
List<SettingEntry> routeEntries(String base, String tab, {String? module, String? group}) => <SettingEntry>[
      for (final (String key, String label, List<String> words) in _named)
        SettingEntry('$base.$key', label, tab: tab, group: group ?? (key == 'points' || key == 'guides' ? 'Points' : _group), words: words, module: module, docs: key == 'order' ? Docs.routes : null),
    ];

/// How the whole route is walked.
class RouteSettings extends StatelessWidget implements SettingPlace {
  const RouteSettings(this.file, {this.named = false, super.key});

  final FileContext file;

  /// Order and Loop stand here too, where the bar over the map has no room.
  final bool named;

  static const List<String> _paths = <String>[r'$.order', r'$.loop', r'$.speed', r'$.mode', r'$.style', r'$.waitTicks', r'$.seed', r'$.startOffset', r'$.jitter', r'$.linkDistance', r'$.wander'];

  @override
  Iterable<String> get places => _paths;

  static List<Pick<String>> _picks(List<String> values, Map<String, String> labels) => <Pick<String>>[for (final String value in values) Pick<String>(value, labels[value]!)];

  @override
  Widget build(BuildContext context) {
    final double? own = walkerOf(file).speed;
    return SettingGroup(
      file,
      label: _group,
      paths: _paths,
      also: (own, named),
      summary: () => _summary(own),
      rows: () => _rows(own),
    );
  }

  String _summary(double? own) {
    final String mode = asString(file.at(r'$.mode')) ?? 'walk';
    final double? speed = asDouble(file.at(r'$.speed')) ?? own;
    return <String>[routeModeLabels[mode] ?? mode, if (speed != null) speedLine(speed)].join(', ');
  }

  List<Widget> _rows(double? own) {
    final RouteSpec spec = RouteSpec(asMap(file.at(r'$')));
    final bool wander = spec.order == 'wander';
    final FileContext sized = file.tidy(r'$.wander');
    return <Widget>[
      if (named) ...<Widget>[
        SettingRow(file, r'$.order', label: 'Order', control: (String id) => orderSelect(file, id: id)),
        if (spec.order == 'sequence') SwitchRow(file, r'$.loop', label: 'Loop', standard: false),
      ],
      NumberRow(file, r'$.speed', label: 'Speed', tip: own == null ? null : "Empty walks at the NPC's own speed.", min: 1, max: 5, step: .5, unit: 'blocks/s', placeholder: own == null ? "NPC's own" : '${jsonNumber(own)}'),
      ChoiceRow<String>(file, r'$.mode', label: 'Travel', tip: 'Walking points stand on whole blocks; swimming and flying ones may float.', standard: 'walk', options: _picks(routeModes, routeModeLabels)),
      ChoiceRow<String>(
        file,
        r'$.style',
        label: 'Style',
        tip: "Sneak and crawl go at 0.3 times the speed, sprint and swim at 1.3. Empty uses each NPC's own.",
        standard: '',
        options: <Pick<String>>[const Pick<String>.unset('', "NPC's own"), ...stylePicks],
      ),
      WaitRow(file, r'$.waitTicks', placeholder: '1', tip: 'How long the NPC stands at each point. Range draws a new wait each time.'),
      ChoiceRow<String>(file, r'$.seed', label: 'Random picks', tip: 'Whether random choices repeat for each NPC or change every time the route starts.', standard: 'npc', options: _picks(routeSeeds, routeSeedLabels)),
      ChoiceRow<String>(file, r'$.startOffset', label: 'Start at', tip: 'A random start spreads out NPCs that share the route.', standard: 'first', options: _picks(routeStartOffsets, routeStartLabels)),
      if (!wander || file.at(r'$.jitter') != null)
        NumberRow(file, r'$.jitter', label: 'Spread', tip: 'Each arrival lands up to this many blocks from the point.', min: 0, max: routeMaxJitter.toDouble(), whole: true, unit: 'blocks', standard: 0),
      if (spec.order == 'random') NumberRow(file, r'$.linkDistance', label: 'Link reach', tip: 'Random order only moves between points this close.', min: 1, max: 256, unit: 'blocks', standard: 32),
      if (wander) ...<Widget>[
        NumberRow(sized, r'$.wander.radius', label: 'Wander width', min: 1, max: 32, whole: true, unit: 'blocks', standard: 25),
        NumberRow(sized, r'$.wander.height', label: 'Wander height', min: 0, max: 8, whole: true, unit: 'blocks', standard: 3),
      ],
    ];
  }
}
