import '../../config/docs_links.dart';
import '../../logic/page/setting_index.dart';
import '../../parts/gui/component_rows.dart' show showWhenTip;

const String _tab = 'window';

/// Every setting of a chest GUI, for Search and for the places of problems.
/// Those of a slot stand in the dock under Slot, the others under Window.
const List<SettingEntry> chestEntries = <SettingEntry>[
  SettingEntry(r'$.title', 'Title', tab: _tab, group: 'Window', words: <String>['name', 'heading', 'text'], docs: Docs.chestGuis),
  SettingEntry(r'$.resolution', 'Size', tab: _tab, group: 'Window', words: <String>['rows', 'slots', 'resolution', 'hopper', 'dispenser'], tip: '5x1 and 3x3 do not open on modded servers.', docs: Docs.chestGuis),
  SettingEntry(r'$.mask', 'Mask', tab: _tab, group: 'Window', words: <String>['layout', 'letters', 'pattern'], docs: Docs.chestGuis),
  SettingEntry(r'$.show', 'Show when', tab: _tab, group: 'Window', words: <String>['condition', 'visible', 'permission'], tip: showWhenTip, docs: Docs.guiExpressions),
  SettingEntry(r'$.closeOnTeleport', 'Close on teleport', tab: _tab, group: 'Window', words: <String>['teleport', 'close'], docs: Docs.chestGuis),
  SettingEntry(r'$.preset', 'Preset', tab: _tab, group: 'Window', words: <String>['shared values']),
  SettingEntry(r'$.slots', 'Slots', tab: _tab, group: 'Slot', words: <String>['own slot', 'item', 'icon'], docs: Docs.chestGuis),
  SettingEntry(r'$.keys', 'Keys', tab: _tab, group: 'Keys', words: <String>['letters', 'buttons', 'items', 'icons'], tip: 'Each key is drawn in every slot of the mask with its letter.', docs: Docs.chestGuis),
  SettingEntry(r'$.list', 'List', tab: _tab, group: 'List', words: <String>['entries', 'pages', 'online players'], tip: 'Fills the slots of one letter with an entry each, from an expression that gives a list.', docs: Docs.chestGuis),
  SettingEntry(r'$.list.area', 'Letter', tab: _tab, group: 'List', words: <String>['area'], tip: 'The letter of the mask whose slots hold the entries.', docs: Docs.chestGuis),
  SettingEntry(r'$.list.source', 'Entries', tab: _tab, group: 'List', words: <String>['source'], tip: 'An expression that gives a list, such as online players.', docs: Docs.guiExpressions),
  SettingEntry(r'$.list.var', 'Entry name', tab: _tab, group: 'List', words: <String>['variable'], tip: 'What the template calls each entry.', docs: Docs.chestGuis),
  SettingEntry(r'$.list.pageSize', 'Page size', tab: _tab, group: 'List', words: <String>['pages'], tip: 'Buttons that navigate with the mode page turn it, to next or prev.', docs: Docs.chestGuis),
  SettingEntry(r'$.list.refreshTicks', 'Refresh', tab: _tab, group: 'List', words: <String>['update'], tip: 'How often the entries are read again.', docs: Docs.chestGuis),
  SettingEntry(r'$.list.template', 'Template', tab: _tab, group: 'List', words: <String>['entry icon'], docs: Docs.chestGuis),
  SettingEntry(r'$.variants', 'Variants', tab: _tab, group: 'Variants', words: <String>['condition', 'other window', 'night'], tip: 'Another title, mask, keys or slots while a condition holds.', docs: Docs.chestGuis),
  SettingEntry(r'$.variants[*].id', 'Name', tab: _tab, group: 'Variants', docs: Docs.chestGuis),
  SettingEntry(r'$.variants[*].when', 'When', tab: _tab, group: 'Variants', tip: 'The variant replaces the window while this holds.', docs: Docs.guiExpressions),
  SettingEntry(r'$.variants[*].priority', 'Priority', tab: _tab, group: 'Variants', tip: 'The highest priority whose condition holds wins.', docs: Docs.chestGuis),
  SettingEntry(r'$.variants[*].presentation', 'Replaces', tab: _tab, group: 'Variants', tip: 'What the variant draws in place of the base window. Nothing is merged.', docs: Docs.chestGuis),
  SettingEntry(r'$.actions', 'Named actions', tab: _tab, group: 'Named actions', words: <String>['call', 'reuse', 'lists'], docs: Docs.guiActions),
  SettingEntry(r'$.refresh.mode', 'Redraw', tab: _tab, group: 'Refresh', words: <String>['update', 'flicker'], docs: Docs.chestGuis),
  SettingEntry(r'$.refresh.titleTicks', 'Title', tab: _tab, group: 'Refresh', docs: Docs.chestGuis),
  SettingEntry(r'$.refresh.slotsTicks', 'Slots', tab: _tab, group: 'Refresh', docs: Docs.chestGuis),
  SettingEntry(r'$.refresh.conditionsTicks', 'Conditions', tab: _tab, group: 'Refresh', docs: Docs.chestGuis),
  SettingEntry(r'$.refresh.listTicks', 'List', tab: _tab, group: 'Refresh', tip: 'Only counts with Gloss.', docs: Docs.gloss),
  SettingEntry(r'$.select.priority', 'Priority', tab: _tab, group: 'With Gloss', tip: 'Gloss picks one GUI for each way to open one. Animus does not read the priority.', docs: Docs.gloss),
  SettingEntry(r'$.select.when', 'Pick when', tab: _tab, group: 'With Gloss', words: <String>['condition'], docs: Docs.gloss),
];
