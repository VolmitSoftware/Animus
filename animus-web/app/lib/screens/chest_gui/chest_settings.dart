import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_layout.dart';
import '../../logic/plural.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_rows.dart';
import '../../parts/gui/component_rows.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_scope.dart';
import '../../parts/gui/gui_text_field.dart';
import '../../parts/gui/named_rows.dart';
import '../../parts/mono.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../parts/text/guide_field.dart';
import 'chest_pane.dart';
import 'chest_slot.dart';
import 'chest_work.dart';

/// The sizes that a chest GUI can have.
const List<String> chestResolutions = <String>['9x1', '9x2', '9x3', '9x4', '9x5', '9x6', '5x1', '3x3'];

/// The settings of the whole window.
class ChestSettings extends StatelessWidget {
  const ChestSettings(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => WorkScroll(
        id: 'chest-settings',
        child: ChestWatch(file, (ChestView view) {
          final GuiScope scope = chestScope(view.json);
          return StyledBox(children: <Widget>[
            WorkProperties(children: <Widget>[
              if (view.variant != null) ShownVariant(view),
              _title(view),
              ChoiceRow<String>(file, r'$.resolution', standard: '9x3', keepsStandard: true, options: <Pick<String>>[for (final String each in chestResolutions) Pick<String>(each, each)]),
              if (_outside(view) case final List<String> outside when outside.isNotEmpty) _outsideNotice(view, outside),
              MaskRow(view),
              GuiTextRow.condition(file, r'$.show'),
              SwitchRow(file, r'$.closeOnTeleport', standard: true),
            ]),
            _keys(view, scope),
            _list(view),
            VariantGroup(view),
            namedActionsGroup(file, scope),
            _refresh(),
            _gloss(),
          ]);
        }),
      );

  /// A variant without a title of its own shows that of the base window.
  Widget _title(ChestView view) => view.takes('title')
      ? GuiTextRow(file, view.target('title'), label: 'Title', placeholder: asString(view.json['title']), note: 'Empty takes the title of the base window')
      : GuiTextRow(file, view.place('title'), label: 'Title');

  /// Slots of their own that lie after the last one of the window.
  static List<String> _outside(ChestView view) => <String>[
        for (final String each in asMap(view.file.at(view.place('slots'))).keys)
          if ((int.tryParse(each) ?? 0) >= view.layout.cells.length) each,
      ];

  Widget _outsideNotice(ChestView view, List<String> outside) {
    final String slots = view.place('slots');
    return SettingPart(
      places: <String>[slots],
      child: StyledBox(id: fieldIdOf(file, slots), children: <Widget>[
        GuiNotice(outside.length == 1 ? 'Slot ${int.parse(outside.single) + 1} lies outside of the window' : '${outside.length} slots lie outside of the window', acts: <Widget>[
          GuiAct(outside.length == 1 ? 'Remove it' : 'Remove them', () {
            final FileContext now = file.latest;
            now.edit(slots, <String, Object?>{...asMap(now.at(slots))}..removeWhere((String key, Object? _) => outside.contains(key)), step: 'remove slots');
            file.editor.toasts.undoable('Removed ${countOf(outside.length, 'slot')}');
          }),
        ]),
      ]),
    );
  }

  Widget _keys(ChestView view, GuiScope scope) {
    final String keys = view.place('keys');
    return partGroup(
      file,
      'Keys',
      <String>[keys, view.place('mask'), r'$.list.area'],
      () => <Widget>[
        if (view.takes('keys')) TakenFromBase(view, 'keys'),
        NamedRows(
          file,
          keys,
          label: 'Keys',
          noun: 'key',
          nameLabel: 'Letter',
          nameTip: 'One character. The mask changes with it.',
          also: (scope, view.variant),
          nothing: 'No keys yet',
          refuses: (String to) => to.length != 1 ? 'Use one character' : (to == ' ' ? 'A space leaves a slot empty' : null),
          blank: (JsonMap now) => switch (view.freeLetter) { final String letter => (letter, blankKey()), null => null },
          renamed: view.renameKeyLetter,
          removed: (String name, Object? value) => 'Removed key $name',
          item: (String name, Object? value) => OrderedItem(
            keyName(asMap(value), name),
            leading: _Letter(name),
            marks: <Widget>[RowFact(componentTypeLabels[asString(asMap(value)['type'])] ?? '')],
            menu: <ArcaneMenuItem>[MenuItemAction(label: 'Paint with $name', onSelect: () => view.paintWith(name))],
            body: () => WorkProperties(depth: 1, children: componentRows(file, childPath(keys, name), scope)),
          ),
        ),
      ],
      also: (scope, view.variant),
      depth: 0,
      startsOpen: true,
      summary: () => '${asMap(file.at(keys)).length}',
    );
  }

  Widget _list(ChestView view) {
    final JsonMap json = view.json;
    final bool has = asMap(json['list']).isNotEmpty;
    return partGroup(
      file,
      'List',
      const <String>[r'$.list'],
      () => <Widget>[
        if (!has)
          GroupActs(<Widget>[GuiAct('Add list', _addList, adds: true)])
        else ...<Widget>[
          SettingRow(
            file,
            r'$.list.area',
            control: (String id) => NameField(
              id: id,
              name: asString(asMap(json['list'])['area']) ?? '',
              label: 'Letter',
              refuses: (String to) => to.length == 1 && to != ' ' ? null : 'Use one character',
              onRename: (String to) => file.latest.edit(r'$.list.area', to, step: 'change the letter of the list'),
            ),
          ),
          GuiTextRow(file, r'$.list.source', mode: GuiTextMode.expression, read: (Object? value) => value is String ? value : '', placeholder: file.at(r'$.list.source') is List<Object?> ? 'A fixed list' : null),
          GuiTextRow(file, r'$.list.var', mode: GuiTextMode.plain),
          NumberRow(file, r'$.list.pageSize', whole: true, min: 1, max: 54, placeholder: 'All of the letter'),
          NumberRow(file, r'$.list.refreshTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'Default'),
          partGroup(file, 'Template', const <String>[r'$.list.template'], () => componentRows(file, r'$.list.template', chestListScope(json)), also: chestListScope(json), startsOpen: true),
          GroupActs(<Widget>[
            GuiAct('Remove list', () {
              file.latest.remove(r'$.list', step: 'remove list', toast: 'Removed the list');
            }),
          ]),
        ],
      ],
      also: (chestListScope(json), has),
      depth: 0,
      startsOpen: has,
      summary: () => has ? 'Letter ${asString(asMap(json['list'])['area']) ?? ''}' : 'None',
    );
  }

  void _addList() => file.latest.edit(
        r'$.list',
        <String, Object?>{
          'area': '.',
          'var': 'entry',
          'source': "['a', 'b', 'c']",
          'template': <String, Object?>{
            'type': 'decoration',
            'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:paper', 'name': '{{ entry }}'},
          },
        },
        step: 'add list',
      );

  Widget _refresh() {
    final FileContext tidy = file.tidy(r'$.refresh');
    return partGroup(
      tidy,
      'Refresh',
      const <String>[r'$.refresh'],
      () => <Widget>[
        ChoiceRow<String>(tidy, r'$.refresh.mode', standard: 'dynamic', options: const <Pick<String>>[Pick<String>('dynamic', 'What changed'), Pick<String>('always', 'Everything')]),
        NumberRow(tidy, r'$.refresh.titleTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'Not set'),
        NumberRow(tidy, r'$.refresh.slotsTicks', unit: 'ticks', whole: true, min: 0, standard: 20),
        NumberRow(tidy, r'$.refresh.conditionsTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'Default'),
        NumberRow(tidy, r'$.refresh.listTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'Not set'),
      ],
      depth: 0,
    );
  }

  Widget _gloss() {
    final FileContext tidy = file.tidy(r'$.select');
    return partGroup(
      tidy,
      'With Gloss',
      const <String>[r'$.select'],
      () => <Widget>[
        NumberRow(tidy, r'$.select.priority', whole: true, placeholder: '0'),
        GuiTextRow.condition(tidy, r'$.select.when'),
      ],
      depth: 0,
    );
  }
}

/// The mask as text: a line for each row of the window.
class MaskRow extends StatelessWidget implements SettingPlace {
  const MaskRow(this.view, {super.key});

  final ChestView view;

  @override
  Iterable<String> get places => <String>[view.target('mask')];

  @override
  Widget build(BuildContext context) {
    final (int width, int rows) = view.size;
    final List<Object?> mask = asList(view.file.at(view.place('mask')));
    final bool fits = mask.isEmpty || mask.length == rows && mask.every((Object? row) => '${row ?? ''}'.length <= width);
    return SettingRow(
      view.file,
      view.target('mask'),
      label: 'Mask',
      tip: 'A line for each row of the window. Each letter draws its key, and a space leaves the slot empty.',
      docs: Docs.chestGuis,
      wide: true,
      note: view.takes('mask') ? 'Taken from the base window' : null,
      warning: mask.isNotEmpty && mask.length != rows ? 'The mask has ${countOf(mask.length, 'row')} and the window $rows' : null,
      tools: <Widget>[if (!fits) Button.ghost(label: 'Fit to the window', size: ButtonSize.sm, onPressed: view.fitMask)],
      control: (String id) => GuideField(
        id: id,
        label: 'Mask',
        code: true,
        lines: rows < 3 ? 3 : rows,
        value: mask.map((Object? row) => '${row ?? ''}').join('\n'),
        onChanged: (String text) => view.file.latest.edit(view.target('mask'), text.isEmpty ? null : text.split('\n'), step: 'change the mask', coalesce: 'mask-text'),
      ),
    );
  }
}

/// Other windows that show while a condition holds.
class VariantGroup extends StatelessWidget {
  const VariantGroup(this.view, {super.key});

  final ChestView view;

  static const List<(String, String)> _fields = <(String, String)>[('title', 'Title'), ('mask', 'Mask'), ('keys', 'Keys'), ('slots', 'Slots')];
  static const BoxStyle _boxes = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(14), rowGap: Length.px(6), padding: Insets.symmetric(vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final FileContext file = view.file;
    return partGroup(
      file,
      'Variants',
      const <String>[variantsPath],
      () => <Widget>[
        OrderedRows(
          file,
          variantsPath,
          label: 'Variants',
          noun: 'variant',
          also: view.variant,
          nothing: 'No variants yet',
          removed: (Object? value) => 'Removed ${variantName(value, 0)}',
          copy: (Object? value) => <String, Object?>{...asMap(value), 'id': freeCopyId(asString(asMap(value)['id']) ?? 'variant', _ids(file.latest))},
          blank: () {
            final Set<String> taken = _ids(file.latest);
            int next = taken.length + 1;
            while (taken.contains('variant$next')) {
              next++;
            }
            return <String, Object?>{
              'id': 'variant$next',
              'priority': 0,
              'when': 'viewer.level > 10',
              'presentation': <String, Object?>{'title': asString(file.latest.at(r'$.title')) ?? ''},
            };
          },
          item: (int index, Object? value) => OrderedItem(
            variantName(value, index),
            marks: <Widget>[if (view.variant == index) const RowFact('Shown')],
            menu: <ArcaneMenuItem>[MenuItemAction(label: view.variant == index ? 'Show base window' : 'Show in window', onSelect: () => view.show(view.variant == index ? null : index))],
            body: () => _form(file, index, asMap(value)),
          ),
        ),
      ],
      also: view.variant,
      depth: 0,
      startsOpen: asList(view.json['variants']).isNotEmpty,
      summary: () => switch (asList(view.json['variants']).length) { 0 => 'None', final int count => '$count' },
    );
  }

  static Set<String> _ids(FileContext file) => <String>{for (final Object? each in asList(file.at(variantsPath))) ?asString(asMap(each)['id'])};

  Widget _form(FileContext file, int index, JsonMap variant) {
    final String path = indexPath(variantsPath, index);
    final JsonMap presentation = asMap(variant['presentation']);
    return WorkProperties(depth: 1, children: <Widget>[
      SettingRow(
        file,
        childPath(path, 'id'),
        control: (String id) => NameField(
          id: id,
          name: asString(variant['id']) ?? '',
          label: 'Name',
          refuses: (String to) => to.isEmpty ? 'Needs a name' : (_ids(file.latest).contains(to) ? '"$to" is taken' : null),
          onRename: (String to) => file.latest.edit(childPath(path, 'id'), to, step: 'rename variant'),
        ),
      ),
      GuiTextRow(file, childPath(path, 'when'), mode: GuiTextMode.expression),
      NumberRow(file, childPath(path, 'priority'), whole: true, placeholder: '0'),
      SettingRow(
        file,
        childPath(path, 'presentation'),
        own: true,
        named: false,
        control: (String id) => StyledBox(semantics: const BoxSemantics(role: BoxRole.group, label: 'Replaces'), styles: const <BoxStyle>[
          _boxes
        ], children: <Widget>[
          for (final (String field, String label) in _fields) Checkbox(size: ComponentSize.sm, value: presentation.containsKey(field), label: label, onChanged: (bool on) => _replace(file, path, field, on)),
        ]),
      ),
    ]);
  }

  /// Starts the field of the variant with that of the base window, or drops
  /// it again.
  void _replace(FileContext file, String path, String field, bool on) {
    final FileContext now = file.latest;
    final String place = childPath(childPath(path, 'presentation'), field);
    final Object? before = now.at(place);
    now.edit(place, on ? variantFieldStart(asMap(now.document.json), field) : null, step: on ? 'replace the $field' : 'take the $field of the base window');
    if (!on && before is! String) file.editor.toasts.undoable('Removed the $field of ${variantName(now.at(path), 0)}');
  }
}

/// A letter of the mask on the row of its key.
class _Letter extends StatelessWidget {
  const _Letter(this.letter);

  final String letter;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, justify: BoxAlign.center, minWidth: Length.px(18), height: Length.px(18), corners: BoxCorners.all(Length.px(3)), shrink: 0, weight: 600);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox.text(letter, tag: BoxTag.span, styles: <BoxStyle>[_box, monoOf(c), BoxStyle(border: BoxLines.all(BoxLine(1, c.border)))]);
  }
}
