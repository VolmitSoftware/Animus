import '../../config/docs_links.dart';
import '../../logic/page/setting_index.dart';
import '../../parts/gui/component_rows.dart' show showWhenTip;

const String _parts = 'components', _menu = 'menu';
const String _part = r'$.components[*]';

/// Every setting of a menu, for Search and for the places of problems.
const List<SettingEntry> menuEntries = <SettingEntry>[
  SettingEntry(r'$.components', 'Components', tab: _parts, group: 'Components', words: <String>['parts', 'buttons', 'items', 'text'], docs: Docs.menus),
  SettingEntry('$_part.id', 'Name', tab: _parts, group: 'Components', words: <String>['id'], tip: 'Unique in the menu. Actions find a list by it.', docs: Docs.menus),
  SettingEntry('$_part.offset', 'Position', tab: _parts, group: 'Components', words: <String>['place', 'offset', 'x', 'y', 'z'], tip: 'Blocks from the center of the menu: right, up, toward the viewer.', docs: Docs.menus),
  SettingEntry('$_part.data', 'Component', tab: _parts, group: 'Components', words: <String>['icon', 'actions', 'tooltip', 'hover', 'click box', 'slider', 'tabs', 'toggle'], docs: Docs.menus),
  SettingEntry('$_part.show', 'Show when', tab: _parts, group: 'Components', words: <String>['condition', 'visible'], tip: showWhenTip, docs: Docs.guiExpressions),
  SettingEntry('$_part.motion', 'Motion', tab: _parts, group: 'Components', words: <String>['animation', 'moves', 'scale', 'shift'], docs: Docs.menus),

  SettingEntry(r'$.offset', 'Opens at', tab: _menu, group: 'Menu', words: <String>['place', 'position', 'offset'], tip: 'Blocks from the feet of the viewer: right, up, ahead.', docs: Docs.menus),
  SettingEntry(r'$.followPlayer', 'Follows', tab: _menu, group: 'Menu', words: <String>['moves with the viewer', 'follow player'], tip: 'The menu moves with the viewer.', docs: Docs.menus),
  SettingEntry(r'$.lockPosition', 'Holds still', tab: _menu, group: 'Menu', words: <String>['freeze', 'lock position', 'viewer'], tip: 'The viewer cannot walk while the menu is open.', docs: Docs.menus),
  SettingEntry(r'$.maxDistance', 'Closes after', tab: _menu, group: 'Menu', words: <String>['distance', 'walk away'], tip: 'How far the viewer can walk away before it closes.', docs: Docs.menus),
  SettingEntry(r'$.closeOnDeath', 'Close on death', tab: _menu, group: 'Menu', words: <String>['dies'], docs: Docs.menus),
  SettingEntry(r'$.closeOnTeleport', 'Close on teleport', tab: _menu, group: 'Menu', words: <String>['teleports'], docs: Docs.menus),
  SettingEntry(r'$.show', 'Show when', tab: _menu, group: 'Menu', words: <String>['condition', 'visible'], tip: showWhenTip, docs: Docs.guiExpressions),
  SettingEntry(r'$.vars', 'Constants', tab: _menu, group: 'Constants', words: <String>['variables', 'vars', 'values'], tip: "Named values such as 5 or 'gold' that every expression of the menu can read.", docs: Docs.guiExpressions),
  SettingEntry(r'$.actions', 'Named actions', tab: _menu, group: 'Named actions', words: <String>['call', 'reuse', 'lists'], docs: Docs.guiActions),
];
