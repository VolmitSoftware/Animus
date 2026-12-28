import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/mount_seat.dart';
import '../../../logic/npc/route_model.dart';
import '../../../logic/npc/route_usage.dart' show routeUserPlace;
import '../../../logic/npc/schedule_model.dart';
import '../../../logic/page/setting_index.dart';
import '../../../model/document_kind.dart';
import '../../../parts/form/module_rows.dart';
import '../../../state/editor_store.dart';
import '../../route/route_map.dart';
import '../../route/route_rows.dart';
import '../../route/route_settings.dart';
import '../../route/route_tools.dart';
import '../loose_rows.dart';
import '../npc_values.dart';
import 'moves_rows.dart';
import 'pause_rows.dart';
import 'ride_rows.dart';
import 'walk_rows.dart';

const String _tab = 'movement';
const String _moves = 'Moves', _by = 'By itself';
final String _navigation = modulePath(navigationModule), _mount = modulePath(mountModuleKey), _seat = modulePath(seatModuleKey), _riding = modulePath(ridingModuleKey);
final String _look = modulePath('animus:look-close'), _home = modulePath('animus:home'), _schedule = modulePath(scheduleModule);

/// How an NPC moves: route, recording, schedule, looks, riding. `$` of [file] is the NPC, or
/// the values of a trait group.
class MovementTab extends StatelessWidget {
  const MovementTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?,)>(
        // Trait groups change what counts here.
        read: (Editor editor) => (editor.store.workspace?.documents,),
        also: file,
        // The last module that goes takes the map around it along.
        builder: (BuildContext context, Editor editor, (Object?,) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file)),
      );

  static Widget _tabOf(FileContext file, NpcValues values) {
    final Object? stored = file.at(_navigation);
    final NavigationSource? source = stored == null ? null : navigationSource(asMap(stored));
    final FileContext route = file.inside(_navigation);
    return TabColumn(<Widget>[
      LooseRows(
        file,
        group: _moves,
        paths: <String>[_navigation],
        also: (values.moduleFrom(navigationModule), file.store.libraryRevisionOf(DocumentKind.route), file.store.libraryRevisionOf(DocumentKind.recording)),
        rows: () => <Widget>[MovesRow(file, values), ...sourceRows(file, source)],
      ),
      if (source == NavigationSource.points) ..._points(route),
      if (source == NavigationSource.route && !file.finding) SavedRoute(file),
      if (source == NavigationSource.points || source == NavigationSource.route) PauseGroup(file, values),
      if (file.advanced) WalkGroup(file, values, own: source == NavigationSource.points),
      LooseRows(
        file,
        group: _by,
        paths: <String>[_look, _home, _schedule],
        also: values,
        rows: () => <Widget>[
          for (final (String module, Set<String> usual, DocLink? docs) in const <(String, Set<String>, DocLink?)>[
            ('animus:look-close', <String>{'range'}, Docs.lookClose),
            ('animus:home', <String>{'return', 'delayTicks', 'distance'}, null),
            (scheduleModule, <String>{'speed', 'locations'}, null),
          ])
            ModuleRows(
              file,
              module,
              docs: docs,
              from: values.moduleFrom(module),
              inherited: values.moduleInherited(module),
              starter: module == scheduleModule ? () => scheduleStarter(file.kind == DocumentKind.npc ? routeUserPlace(file.latest.document.json).origin : null) : null,
              skip: file.advanced ? const <String>{} : _unusual(file, module, usual),
            ),
        ],
      ),
      if (file.advanced) ...<Widget>[RideGroup(file, values), SeatGroup(file, values)],
    ]);
  }

  /// Simple shows what a module mostly needs, and what is set.
  static Set<String> _unusual(FileContext file, String module, Set<String> usual) {
    final JsonMap value = asMap(file.at(modulePath(module)));
    final Set<String> known = asMap(moduleSpec(file, module)?.schema['properties']).keys.toSet();
    return <String>{for (final String key in known) if (!usual.contains(key) && !value.containsKey(key)) key};
  }

  static List<Widget> _points(FileContext route) {
    if (route.finding) {
      return <Widget>[
        if (route.shows(r'$.points') || route.shows(r'$.guides')) RouteRows(route, opens: true),
        RouteSettings(route, named: true),
      ];
    }
    return <Widget>[
      RouteTools(route),
      StyledBox(styles: <BoxStyle>[_map, if (route.phone) _low], children: <Widget>[RouteMap(route)]),
      RouteRows(route, opens: true),
      RouteSettings(route, named: route.phone),
    ];
  }

  static const BoxStyle _map = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(320), shrink: 0);
  static const BoxStyle _low = BoxStyle(height: Length.px(280));
}

/// The rows of the tab for Find a setting, from the `$` of an NPC.
final List<SettingEntry> movementSettings = <SettingEntry>[
  SettingEntry(_navigation, 'Moves', tab: _tab, group: _moves, words: const <String>['walk', 'patrol', 'path', 'stand still', 'route', 'recording'], tip: 'Route: walks point to point. Recording: replays what you did in the game.', docs: Docs.routes),
  SettingEntry('$_navigation.route', 'Route', tab: _tab, group: _moves, module: navigationModule, words: const <String>['patrol', 'path', 'points'], tip: "The NPC's own points, or a saved route that other NPCs can walk too.", docs: Docs.routes),
  SettingEntry('$_navigation.recording', 'Recording', tab: _tab, group: _moves, module: navigationModule, words: const <String>['replay', 'recorded'], tip: 'The NPC walks to the first frame, then plays it.', docs: Docs.recordingPlayback),
  SettingEntry('$_navigation.playback', 'Playback', tab: _tab, group: _moves, module: navigationModule, words: const <String>['loop', 'once', 'back and forth'], tip: 'Loop repeats; end near the start for a clean loop.', docs: Docs.recordingPlayback),
  ...routeEntries(_navigation, _tab, module: navigationModule),
  ...pauseSettings(_navigation, _tab),
  ...walkSettings(_navigation, _tab),
  SettingEntry(_look, 'Looks at players', tab: _tab, group: _by, words: const <String>['look close', 'head', 'turn', 'watch'], docs: Docs.lookClose),
  SettingEntry('$_look.range', 'Range', tab: _tab, group: _by, module: 'animus:look-close', words: const <String>['look distance']),
  SettingEntry(_home, 'Returns home', tab: _tab, group: _by, words: const <String>['go back', 'teleport home']),
  SettingEntry(_schedule, 'Schedule', tab: _tab, group: _by, words: const <String>['day', 'night', 'time', 'daily']),
  ...rideSettings(_mount, _seat, _riding, _tab),
];
