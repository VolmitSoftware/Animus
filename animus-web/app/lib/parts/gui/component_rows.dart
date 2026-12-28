import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_catalog.dart';
import '../../logic/gui/gui_json.dart';
import '../form/choice_field.dart';
import '../form/ordered_rows.dart';
import '../form/setting_row.dart';
import '../pick/pick_field.dart';
import 'action_rows.dart';
import 'gui_rows.dart';
import 'gui_scope.dart';
import 'gui_text_field.dart';
import 'icon_rows.dart';
import 'place_rows.dart';
import 'style_rows.dart';

/// The kinds of components by their names.
const Map<String, String> componentTypeLabels = <String, String>{
  'decoration': 'Decoration',
  'button': 'Button',
  'toggle': 'Toggle',
  'list': 'List',
  'slider': 'Slider',
  'tabs': 'Tabs',
};

const String showWhenTip = 'An expression such as viewer.level > 5. Players it is not true for do not see it.';

/// The icon that stands for the component on its row.
JsonMap componentLook(JsonMap data) => switch (asString(data['type'])) {
      'toggle' => asMap(data['trueIcon']),
      'list' => componentLook(asMap(data['template'])),
      _ => asMap(data['icon']),
    };

/// What the component at [path] is and does: a key or a slot of a chest
/// window, or the `data` of a component of a menu.
List<Widget> componentRows(FileContext file, String path, GuiScope scope, {int depth = 1, bool typed = true}) {
  final JsonMap data = asMap(file.at(path));
  final String type = asString(data['type']) ?? 'decoration';
  final List<String> types = scope.chest ? chestComponentTypes : menuComponentTypes;
  final bool refused = !types.contains(type);
  String at(String keys) => below(path, keys);
  final FileContext tidy = file.tidy(at('hitbox')).tidy(at('tooltip')).tidy(at('flow'));

  Widget icon(String key, String label, {bool opens = true}) => partGroup(
        file,
        label,
        <String>[at(key)],
        () => iconRows(file, at(key), scope, depth: depth),
        also: scope,
        depth: depth,
        startsOpen: opens,
        summary: () => iconWords(asMap(file.at(at(key)))),
      );
  Widget actions(String key, String label) => partGroup(
        file,
        label,
        <String>[at(key)],
        () => <Widget>[ActionRows(file, at(key), label: label, names: scope.names, lists: scope.lists, pages: scope.pages, unavailable: scope.unavailable)],
        also: scope,
        depth: depth,
        startsOpen: asList(file.at(at(key))).isNotEmpty,
        summary: () => switch (asList(file.at(at(key))).length) {
          0 => 'None',
          final int count => '$count',
        },
      );
  Widget text(String key, String label, {GuiTextMode mode = GuiTextMode.plain, String? tip, String? placeholder, bool required = false}) =>
      GuiTextRow(file, at(key), label: label, mode: mode, names: scope.names, tip: tip, placeholder: placeholder, required: required);

  return <Widget>[
    if (typed)
      ChoiceRow<String>(
        file,
        at('type'),
        label: 'Type',
        standard: 'decoration',
        keepsStandard: true,
        options: <Pick<String>>[for (final String each in types) Pick<String>(each, componentTypeLabels[each] ?? each), if (refused) Pick<String>(type, '${componentTypeLabels[type] ?? type} (not available here)')],
        beside: false,
        onChanged: (String next) => changeComponentType(file, path, next, chest: scope.chest),
      ),
    if (refused)
      SettingPart(
        places: <String>[at('type')],
        child: GuiNotice(scope.chest && menuComponentTypes.contains(type) ? '${componentTypeLabels[type]} is a part of a menu and does nothing in a chest window' : "'$type' is not available in Animus"),
      )
    else ...<Widget>[
      if (scope.chest) GuiTextRow.condition(file, at('show'), label: 'Show when', tip: showWhenTip, names: scope.names),
      if (type == 'button' || type == 'decoration') icon('icon', 'Icon'),
      if (type == 'button') actions('actions', 'Actions'),
      if (type == 'toggle') ...<Widget>[
        text('condition', 'Condition', mode: GuiTextMode.expression, required: true),
        _ExpectedRow(file, at('expectedValue')),
        icon('trueIcon', 'Icon while true'),
        actions('trueActions', 'Actions while true'),
        icon('falseIcon', 'Icon while false'),
        actions('falseActions', 'Actions while false'),
      ],
      if (!scope.chest && (type == 'button' || type == 'toggle'))
        partGroup(tidy, 'Hover and click box', <String>[at('highlightModifier'), at('hoverDurationTicks'), at('hoverEasing'), at('hitbox')], () => _hover(tidy, path), depth: depth),
      if (!scope.chest && type == 'button')
        partGroup(
          tidy,
          'Tooltip',
          <String>[at('tooltip')],
          () => <Widget>[
            GuiLinesRow(tidy, at('tooltip.lines'), label: 'Lines', names: scope.names),
            NumberRow(tidy, at('tooltip.delayTicks'), label: 'Delay', unit: 'ticks', whole: true, min: 0, standard: 10),
            styleGroup(tidy, at('tooltip.style'), depth: depth + 1),
          ],
          also: scope,
          depth: depth,
          summary: () => switch (asList(file.at(at('tooltip.lines'))).length) {
            0 => file.at(at('tooltip')) == null ? 'Not set' : 'None',
            1 => '1 line',
            final int count => '$count lines',
          },
        ),
      if (type == 'list') ..._list(tidy, path, scope, depth, text),
      if (type == 'slider') ...<Widget>[
        text('var', 'Variable', tip: 'The number is session.<variable> in expressions.', required: true),
        NumberRow(file, at('min'), label: 'Minimum', standard: 0),
        NumberRow(file, at('max'), label: 'Maximum', standard: 100),
        NumberRow(file, at('step'), label: 'Step', standard: 1, min: 0),
        NumberRow(file, at('width'), label: 'Width', unit: 'blocks', min: 0.01, max: 64, step: 0.1, standard: 2),
        text('label', 'Label', mode: GuiTextMode.template, placeholder: '{{ session.${asString(data['var']) ?? 'value'} }}'),
        styleGroup(file, at('style'), depth: depth),
      ],
      if (type == 'tabs') ...<Widget>[
        text('var', 'Variable', tip: 'Holds the id of the tab that was picked.', required: true),
        NumberRow(file, at('spacing'), label: 'Spacing', unit: 'blocks', step: 0.1, standard: 1),
        partGroup(file, 'Tabs', <String>[at('tabs')], () => <Widget>[_tabs(file, at('tabs'), scope)], also: scope, depth: depth, startsOpen: true, summary: () => '${asList(file.at(at('tabs'))).length}'),
        styleGroup(file, at('style'), depth: depth),
      ],
    ],
  ];
}

/// Turns the component at [path] into another kind at once. A toast says
/// what the new kind has no place for, with the way back.
void changeComponentType(FileContext file, String path, String next, {required bool chest}) {
  final FileContext now = file.latest;
  final JsonMap data = asMap(now.at(path));
  if (asString(data['type']) == next) return;
  final JsonMap changed = convertComponent(data, next, chest: chest);
  final String name = (componentTypeLabels[next] ?? next).toLowerCase();
  now.edit(path, changed, step: 'change to $name');
  final List<String> gone = <String>[
    for (final (String key, String words) in const <(String, String)>[('actions', 'actions'), ('trueActions', 'actions'), ('falseActions', 'actions'), ('template', 'template'), ('tabs', 'tabs'), ('tooltip', 'tooltip')])
      if (_holds(data[key]) && !_holds(changed[key]) && !(words == 'actions' && _runs(changed))) words,
  ];
  if (gone.isNotEmpty) file.editor.toasts.undoable('Changed to $name, without its ${gone.toSet().join(' and ')}');
}

bool _holds(Object? value) => value is List<Object?> && value.isNotEmpty || value is JsonMap && value.isNotEmpty;
bool _runs(JsonMap data) => _holds(data['actions']) || _holds(data['trueActions']);

List<Widget> _hover(FileContext file, String path) {
  String at(String keys) => below(path, keys);
  return <Widget>[
    NumberRow(file, at('highlightModifier'), label: 'Highlight', min: -64, max: 64, step: 0.1, placeholder: 'Default', tip: 'How much it grows toward the player while it is looked at.'),
    NumberRow(file, at('hoverDurationTicks'), label: 'Hover time', unit: 'ticks', whole: true, min: 0, max: 40, standard: 4),
    ChoiceRow<String>(file, at('hoverEasing'), label: 'Hover easing', standard: 'ease_out_cubic', options: const <Pick<String>>[
      Pick<String>('linear', 'Linear'),
      Pick<String>('ease_out_cubic', 'Ease out'),
      Pick<String>('ease_in_out_cubic', 'Ease in and out'),
      Pick<String>('back_out', 'Overshoot'),
    ]),
    NumberRow(file, at('hitbox.width'), label: 'Box width', unit: 'blocks', min: 0.01, max: 64, step: 0.1, placeholder: 'Default'),
    NumberRow(file, at('hitbox.height'), label: 'Box height', unit: 'blocks', min: 0.01, max: 64, step: 0.1, placeholder: 'Default'),
    PlaceRow(file, at('hitbox.offset'), label: 'Box offset', standards: const <double>[0, 0, 0], min: -64, max: 64),
    ChoiceRow<String>(file, at('hitbox.anchor'), label: 'Box from', standard: 'button', options: const <Pick<String>>[Pick<String>('button', 'The button'), Pick<String>('menu', 'The menu center')]),
  ];
}

List<Widget> _list(FileContext file, String path, GuiScope scope, int depth, Widget Function(String key, String label, {GuiTextMode mode, String? tip, String? placeholder, bool required}) text) {
  String at(String keys) => below(path, keys);
  final String local = asString(file.at(at('var'))) ?? 'entry';
  final GuiScope inner = scope.withLocal(local);
  return <Widget>[
    text('var', 'Entry name', tip: 'What the template calls the entry.', required: true),
    text('source', 'Entries', mode: GuiTextMode.expression, tip: 'An expression that gives a list.', required: true),
    NumberRow(file, at('pageSize'), label: 'Page size', whole: true, min: 1, max: 64, standard: 6),
    partGroup(
        file,
        'Flow',
        <String>[at('flow')],
        () => <Widget>[
              NumberRow(file, at('flow.columns'), label: 'Columns', whole: true, min: 1, max: 64, standard: 3),
              PartsRow(file, <String>[at('flow.spacingX'), at('flow.spacingY')], label: 'Spacing', names: const <String>['X', 'Y'], standards: const <double>[1, 0.5]),
              PartsRow(file, <String>[at('flow.x'), at('flow.y')], label: 'Start', names: const <String>['X', 'Y'], standards: const <double>[0, 0]),
            ],
        depth: depth),
    partGroup(
      file,
      'Template',
      <String>[at('template')],
      () => componentRows(file, at('template'), inner, depth: depth + 1),
      also: inner,
      depth: depth,
      startsOpen: true,
      summary: () => iconWords(componentLook(asMap(file.at(at('template'))))),
    ),
  ];
}

/// The value of the condition that shows the true side. The file has it as a
/// text.
class _ExpectedRow extends StatelessWidget implements SettingPlace {
  const _ExpectedRow(this.file, this.path);

  final FileContext file;
  final String path;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        path,
        label: 'Expected value',
        tip: 'What the condition has to give for the true side to show.',
        control: (String id) => ChoiceField<String>(
          id: id,
          label: 'Expected value',
          value: '${file.at(path) ?? true}',
          options: const <Pick<String>>[Pick<String>('true', 'True'), Pick<String>('false', 'False')],
          onChanged: (String next) => file.edit(path, next, step: changeStep('Expected value')),
        ),
      );
}

Widget _tabs(FileContext file, String path, GuiScope scope) => OrderedRows(
      file,
      path,
      label: 'Tabs',
      noun: 'tab',
      min: 1,
      max: 32,
      also: scope,
      blank: () {
        final List<Object?> now = asList(file.latest.at(path));
        int next = now.length + 1;
        while (_tabIds(now).contains('tab$next')) {
          next++;
        }
        return <String, Object?>{'id': 'tab$next', 'label': 'Tab $next'};
      },
      copy: (Object? twin) => <String, Object?>{...asMap(twin), 'id': freeCopyId(asString(asMap(twin)['id']) ?? 'tab', _tabIds(asList(file.latest.at(path))))},
      item: (int index, Object? value) {
        final String place = indexPath(path, index), id = asString(asMap(value)['id']) ?? '', label = asString(asMap(value)['label']) ?? '';
        return OrderedItem(
          label.isEmpty ? (id.isEmpty ? 'Tab ${index + 1}' : id) : label,
          body: () => StyledBox(children: <Widget>[
            SettingRow(
              file,
              childPath(place, 'id'),
              label: 'Id',
              control: (String control) => NameField(
                id: control,
                name: id,
                label: 'Id',
                refuses: (String to) => to.isEmpty ? 'Needs an id' : (_tabIds(asList(file.latest.at(path))).contains(to) ? '"$to" is taken' : null),
                onRename: (String to) => file.latest.edit(childPath(place, 'id'), to, step: 'rename tab'),
              ),
            ),
            GuiTextRow(file, childPath(place, 'label'), label: 'Label', names: scope.names, placeholder: id),
          ]),
        );
      },
    );

Set<String> _tabIds(List<Object?> tabs) => <String>{for (final Object? tab in tabs) ?asString(asMap(tab)['id'])};

/// A free id for the copy of [id]: `shop_copy`, `shop_copy2`.
String freeCopyId(String id, Set<String> taken) {
  String next = '${id}_copy';
  for (int count = 2; taken.contains(next); count++) {
    next = '${id}_copy$count';
  }
  return next;
}
