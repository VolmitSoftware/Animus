import '../../config/docs_links.dart';
import '../../logic/page/setting_index.dart';
import '../../parts/gui/component_rows.dart' show showWhenTip;
import '../../parts/gui/style_rows.dart';

const String _lines = 'lines', _where = 'where', _style = 'style', _clicks = 'clicks';

/// The lines of the hologram, of its pages and of its variants have the same
/// settings.
const List<String> _owners = <String>[r'$.lines', r'$.pages[*].lines', r'$.variants[*].presentation.lines'];

/// Every setting of a hologram, for Search and for the places of problems.
final List<SettingEntry> hologramEntries = <SettingEntry>[
  for (final String lines in _owners) ...<SettingEntry>[
    SettingEntry(lines, 'Lines', tab: _lines, group: 'Lines', words: const <String>['text', 'rows', 'item', 'head', 'block', 'entity'], docs: Docs.holograms),
    if (lines == r'$.lines') ...<SettingEntry>[
      SettingEntry('$lines[*].show', 'Show when', tab: _lines, group: 'Lines', words: const <String>['condition', 'visible'], tip: showWhenTip, docs: Docs.guiExpressions),
      SettingEntry('$lines[*].scale', 'Scale', tab: _lines, group: 'Lines', words: const <String>['size', 'big'], docs: Docs.holograms),
    ],
  ],
  const SettingEntry(r'$.preset', 'Preset', tab: _lines, group: 'Lines', words: <String>['shared values']),
  const SettingEntry(r'$.pages', 'Pages', tab: _lines, group: 'Pages', words: <String>['turn', 'next page'], advanced: true, tip: 'Each viewer sees one page. A click can turn them.', docs: Docs.holograms),
  const SettingEntry(r'$.pages[*].id', 'Name', tab: _lines, group: 'Pages', advanced: true, docs: Docs.holograms),
  const SettingEntry(r'$.pages[*].show', 'Show when', tab: _lines, group: 'Pages', words: <String>['condition'], advanced: true, tip: 'Viewers it is not true for skip the page.', docs: Docs.guiExpressions),
  const SettingEntry(r'$.variants', 'Variants', tab: _lines, group: 'Variants', words: <String>['condition', 'night', 'other lines'], advanced: true, tip: 'Other lines or another style while a condition holds.', docs: Docs.holograms),
  const SettingEntry(r'$.variants[*].id', 'Name', tab: _lines, group: 'Variants', advanced: true, docs: Docs.holograms),
  const SettingEntry(r'$.variants[*].when', 'When', tab: _lines, group: 'Variants', advanced: true, tip: 'The variant shows while this holds.', docs: Docs.guiExpressions),
  const SettingEntry(r'$.variants[*].priority', 'Priority', tab: _lines, group: 'Variants', advanced: true, tip: 'The highest priority whose condition holds wins.', docs: Docs.holograms),
  const SettingEntry(r'$.variants[*].presentation.style', 'Style', tab: _lines, group: 'Variants', advanced: true, tip: 'Counts over the style of the hologram.', docs: Docs.holograms),

  const SettingEntry(r'$.anchor.world', 'World', tab: _where, group: 'Where', docs: Docs.holograms),
  const SettingEntry(r'$.anchor.position', 'Position', tab: _where, group: 'Where', words: <String>['place', 'coordinates', 'x', 'y', 'z', 'anchor'], docs: Docs.holograms),
  const SettingEntry(r'$.yaw', 'Turn', tab: _where, group: 'Where', words: <String>['yaw', 'rotation'], tip: 'Only seen while the style keeps its direction.', docs: Docs.holograms),
  const SettingEntry(r'$.pitch', 'Tilt', tab: _where, group: 'Where', words: <String>['pitch', 'rotation'], docs: Docs.holograms),
  const SettingEntry(r'$.viewDistance', 'Seen from', tab: _where, group: 'Where', words: <String>['view distance', 'range'], docs: Docs.holograms),
  const SettingEntry(r'$.show', 'Show when', tab: _where, group: 'Where', words: <String>['condition', 'visible', 'permission'], tip: showWhenTip, docs: Docs.guiExpressions),
  const SettingEntry(r'$.refreshTicks', 'Redraw', tab: _where, group: 'Refresh', words: <String>['update', 'refresh'], advanced: true, docs: Docs.holograms),
  const SettingEntry(r'$.refresh.contentTicks', 'Content', tab: _where, group: 'Refresh', words: <String>['text', 'update'], advanced: true, tip: 'Counts for the text in place of Redraw.', docs: Docs.holograms),
  const SettingEntry(r'$.refresh.visibilityTicks', 'Visibility', tab: _where, group: 'Refresh', words: <String>['show when'], advanced: true, tip: 'How often Show when is read again.', docs: Docs.holograms),
  const SettingEntry(r'$.refresh.motionTicks', 'Motion', tab: _where, group: 'Refresh', advanced: true, docs: Docs.holograms),

  for (final StylePart part in StylePart.values)
    for (final MapEntry<String, String> each in part.labels.entries) SettingEntry('\$.style.${each.key}', each.value, tab: _style, group: part.label, words: const <String>['style'], advanced: true, docs: Docs.holograms),

  const SettingEntry(r'$.actions', 'Actions', tab: _clicks, group: 'Actions', words: <String>['click', 'command', 'message', 'open'], advanced: true, docs: Docs.guiActions),
  const SettingEntry(r'$.hitbox.width', 'Width', tab: _clicks, group: 'Click box', words: <String>['hitbox', 'size'], advanced: true, docs: Docs.holograms),
  const SettingEntry(r'$.hitbox.height', 'Line height', tab: _clicks, group: 'Click box', words: <String>['hitbox', 'size'], advanced: true, docs: Docs.holograms),
  const SettingEntry(r'$.hitbox.perLine', 'One box a line', tab: _clicks, group: 'Click box', words: <String>['hitbox', 'per line'], advanced: true, docs: Docs.holograms),
];
