import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_validation.dart' show shopModes;
import '../../logic/gui/shop_board.dart';
import '../../logic/gui/shop_checks.dart';
import '../../logic/gui/shop_entries.dart';
import '../../logic/gui/shop_layout.dart' show layoutHasList;
import '../../logic/gui/shop_words.dart';
import '../../logic/inspect/named_ids.dart' show shopWindowWords;
import '../../logic/plural.dart';
import '../../logic/suggest/person_names.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/vector_field.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/pick/file_picker.dart';
import '../../parts/pick/name_picker.dart';
import '../../parts/pick/person_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import 'offer_form.dart' show itemMatches;
import 'offers_tab.dart' show ChestShopLine;
import 'shop_openers.dart';
import 'shop_work.dart';

/// Which window a shop opens in.
final List<Pick<String>> shopStyles = <Pick<String>>[for (final MapEntry<String, String> each in shopWindowWords.entries) Pick<String>(each.key, each.value)];

/// The reason that the shop gets here. Players do not see it.
const String closedHere = 'Closed from the web editor';

/// The settings of the whole shop.
class ShopSettings extends StatelessWidget {
  const ShopSettings(this.file, {super.key});

  final FileContext file;

  JsonMap get _shop => asMap(file.document.json);

  @override
  Widget build(BuildContext context) {
    final bool chests = isContainerShop(_shop), advanced = file.advanced;
    return StyledBox(children: <Widget>[
      if (chests && !file.finding) ChestShopLine(file),
      openGroup(file, 'Shop', const <String>[r'$.title', r'$.kind', r'$.owner', r'$.closed'], () => <Widget>[
            GuiTextRow(file, r'$.title', placeholder: '&6Bakery'),
            if (chests || _shop.containsKey('kind')) _kind(),
            _owner(),
            if (advanced && _shop.containsKey('owner')) TextRow(file.tidy(r'$.owner'), r'$.owner.name'),
            ..._status(),
          ]),
      if (!file.finding) ShopOpeners(file),
      if (advanced) ...<Widget>[_window(), _rules(), _pages()],
      if (advanced || chests) _chests(),
    ]);
  }

  Widget _kind() => SettingRow(
        file,
        r'$.kind',
        control: (String id) => ChoiceField<String>(
          id: id,
          label: 'Kind',
          value: asString(_shop['kind']) ?? '',
          options: <Pick<String>>[const Pick<String>.unset(''), for (final String kind in shopKinds) Pick<String>(kind, shopKindLabels[kind]!)],
          onChanged: (String kind) => file.latest.edit(r'$', withShopKind(asMap(file.latest.document.json), kind.isEmpty ? null : kind), step: 'change the kind of the shop'),
        ),
      );

  Widget _owner() {
    final JsonMap owner = asMap(_shop['owner']);
    final String? uuid = asString(owner['uuid']);
    return SettingRow(
      file,
      r'$.owner',
      control: (String id) => PersonPicker(
        id: id,
        kind: PersonKind.player,
        label: 'Owner',
        value: uuid,
        knownName: asString(owner['name']),
        onChanged: (String? picked) {
          // The name goes along for the messages of the shop. A UUID that was
          // typed has none.
          final String? name = picked == null ? null : personNames(file.editor.names.sources, PersonKind.player)[picked] ?? (picked == uuid ? asString(owner['name']) : null);
          file.latest.edit(r'$.owner', picked == null ? null : <String, Object?>{'uuid': picked, 'name': ?name}, step: 'change the owner');
        },
      ),
    );
  }

  /// Any text here closes the shop, also an empty one.
  List<Widget> _status() {
    final bool closed = _shop.containsKey('closed');
    Widget choice(String? id) => ChoiceField<bool>(
          id: id,
          label: 'Status',
          value: closed,
          options: const <Pick<bool>>[Pick<bool>(false, 'Open'), Pick<bool>(true, 'Closed')],
          onChanged: (bool close) {
            if (close != closed) file.latest.edit(r'$.closed', close ? closedHere : null, step: close ? 'close the shop' : 'open the shop');
          },
        );
    if (!closed) return <Widget>[SettingRow(file, r'$.closed', control: choice)];
    return <Widget>[
      SettingPart(places: const <String>[r'$.closed'], child: WorkProperty(label: 'Status', control: choice(null))),
      TextRow(file, r'$.closed', label: 'Reason', required: true, tip: 'For the owner. It goes when the shop opens.'),
    ];
  }

  // ---- the window -----------------------------------------------------------

  Widget _window() => Watch<(bool?,)>(
        read: (Editor editor) => (_listed(editor),),
        also: file,
        builder: (BuildContext context, Editor editor, (bool?,) now) {
          final String? layout = asString(_shop['layout']);
          final String? note = layout == null || _loading(editor, layout) ? null : shopStyleNotes(_shop, 'chest', hasList: (String _) => now.$1).where((Diagnostic each) => each.path == r'$.layout').map(noteWords).firstOrNull;
          return partGroup(
            file,
            'Window',
            const <String>[r'$.style', r'$.layout', r'$.modes', r'$.defaultMode'],
            () => <Widget>[
              SettingRow(
                file,
                r'$.style',
                control: (String id) => ChoiceField<String>(
                  id: id,
                  label: 'Opens as',
                  beside: false,
                  value: asString(_shop['style']) ?? '',
                  options: <Pick<String>>[const Pick<String>.unset('', 'Default'), ...shopStyles],
                  onChanged: (String next) => file.latest.edit(r'$.style', next.isEmpty ? null : next, step: 'change the window'),
                ),
              ),
              FileRow(file, r'$.layout', kind: DocumentKind.inventory, placeholder: "The shop's own pages", warning: note),
              ModesRow(file),
              _firstMode(),
            ],
            depth: 0,
            also: note,
          );
        },
      );

  /// Whether the chest GUI that the shop names has a list for the offers. Null
  /// while the workspace has none of that name.
  bool? _listed(Editor editor) {
    final String? layout = asString(_shop['layout']);
    final Object? gui = layout == null ? null : editor.store.document(DocumentKind.inventory, layout)?.json;
    return gui == null ? null : layoutHasList(asMap(gui));
  }

  /// A file of the server that was not read yet.
  static bool _loading(Editor editor, String layout) => editor.store.libraryEntry(DocumentKind.inventory, layout)?.loaded == false;

  Widget _firstMode() {
    final List<String> on = enabledShopModes(_shop);
    return SettingRow(
      file,
      r'$.defaultMode',
      control: (String id) => ChoiceField<String>(
        id: id,
        label: 'First mode',
        beside: false,
        value: asString(_shop['defaultMode']) ?? '',
        options: <Pick<String>>[const Pick<String>.unset('', 'First of the list'), for (final String mode in on) Pick<String>(mode, shopModeLabels[mode]!)],
        onChanged: (String next) => file.latest.edit(r'$.defaultMode', next.isEmpty ? null : next, step: 'change the first mode'),
      ),
    );
  }

  Widget _rules() => partGroup(
        file,
        'Rules',
        const <String>[r'$.permission', r'$.confirm', r'$.closeAfterPurchase', r'$.log', r'$.match'],
        () => <Widget>[
          TextRow(file, r'$.permission', code: true, placeholder: 'None'),
          SwitchRow(file, r'$.confirm'),
          SwitchRow(file, r'$.closeAfterPurchase'),
          SwitchRow(file, r'$.log'),
          ChoiceRow<String>(file, r'$.match', standard: 'strict', options: itemMatches),
        ],
        depth: 0,
      );

  // ---- pages and chests -----------------------------------------------------

  Widget _pages() => partGroup(
        file,
        'Pages',
        const <String>[r'$.pages'],
        () => <Widget>[
          OrderedRows(
            file,
            r'$.pages',
            label: 'Pages',
            noun: 'page',
            min: 1,
            max: 64,
            // A copy would have the ids of its offers twice.
            duplicates: false,
            removed: (Object? value) => switch (_offersOn(asMap(value))) { 0 => null, final int count => 'Removed ${asString(asMap(value)['name']) ?? 'the page'} with ${countOf(count, 'offer')}' },
            blank: () => <String, Object?>{'name': 'Page ${asList(file.latest.at(r'$.pages')).length + 1}', 'rows': 3},
            item: (int index, Object? value) => OrderedItem(
              shopPageName(_shop, index),
              marks: <Widget>[
                if (_offersOn(asMap(value)) case final int count when count > 0) RowFact(countOf(count, 'offer')),
                RowFact(countOf(asInt(asMap(value)['rows']) ?? 3, 'row')),
              ],
              body: () => _page(index, asMap(value)),
            ),
          ),
        ],
        depth: 0,
        startsOpen: asList(_shop['pages']).length > 1,
        summary: () => '${asList(file.at(r'$.pages')).length}',
      );

  static int _offersOn(JsonMap page) => <int>[for (final String mode in shopModes) asMap(page[mode]).length].fold(0, (int sum, int each) => sum + each);

  Widget _page(int index, JsonMap page) {
    final String path = indexPath(r'$.pages', index);
    final int rows = asInt(page['rows']) ?? 3;
    final List<String> outside = shopEntriesOutside(page, rows);
    return WorkProperties(depth: 1, children: <Widget>[
      TextRow(file, childPath(path, 'name'), placeholder: 'Page ${index + 1}'),
      ChoiceRow<int>(
        file,
        childPath(path, 'rows'),
        standard: 3,
        keepsStandard: true,
        options: <Pick<int>>[for (int each = 1; each <= 6; each++) Pick<int>(each, countOf(each, 'row'))],
        warning: outside.isEmpty ? null : '${countOf(outside.length, 'offer')} below the last row: ${outside.join(', ')}',
      ),
      TextRow(file, childPath(path, 'permission'), code: true, placeholder: 'None'),
    ]);
  }

  static const Map<String, Object?> _newChest = <String, Object?>{'world': 'world', 'x': 0, 'y': 64, 'z': 0};

  Widget _chests() {
    final int count = asList(_shop['containers']).length;
    return partGroup(
      file,
      'Chests',
      const <String>[r'$.containers'],
      () => <Widget>[
        if (count == 0)
          GroupActs(<Widget>[
            GuiAct('Add chest', () {
              final FileContext now = file.latest;
              now.expect(r'$.containers[0]');
              file.state.open[file.state.lists.next(r'$.containers')] = true;
              // The first chest makes it a chest shop, which has trades only.
              now.edit(r'$', withChests(asMap(now.document.json), <Object?>[<String, Object?>{..._newChest}]), step: 'add chest');
            }, adds: true),
          ])
        else
          OrderedRows(
            file,
            r'$.containers',
            label: 'Chests',
            noun: 'chest',
            max: 8,
            duplicates: false,
            blank: () => <String, Object?>{..._newChest},
            item: (int index, Object? value) {
              final String path = indexPath(r'$.containers', index);
              final JsonMap chest = asMap(value);
              return OrderedItem(
                'Chest ${index + 1}',
                marks: <Widget>[RowFact(<String>[asString(chest['world']) ?? '', <String>[for (final String axis in const <String>['x', 'y', 'z']) '${chest[axis] ?? 0}'].join(', ')].where((String each) => each.isNotEmpty).join('  '))],
                body: () => WorkProperties(depth: 1, children: <Widget>[
                  SettingRow(
                    file,
                    childPath(path, 'world'),
                    label: 'World',
                    control: (String id) => WorldPicker(id: id, label: 'World', value: asString(chest['world']), onChanged: (String? world) => file.latest.edit(childPath(path, 'world'), world, step: 'change the world of a chest')),
                  ),
                  VectorRow(file, path, label: 'Position', whole: true),
                ]),
              );
            },
          ),
      ],
      depth: 0,
      startsOpen: count > 0,
      also: count,
      summary: () => count == 0 ? 'None' : '$count',
    );
  }
}

/// The modes that players switch between, in their order. Those that are off
/// stand after them.
class ModesRow extends StatelessWidget implements SettingPlace {
  const ModesRow(this.file, {super.key});

  final FileContext file;

  static const String _path = r'$.modes';

  @override
  Iterable<String> get places => const <String>[_path];

  @override
  Widget build(BuildContext context) {
    final List<String> on = enabledShopModes(asMap(file.document.json));
    final List<String> rows = <String>[...on, for (final String mode in shopModes) if (!on.contains(mode)) mode];
    void write(List<String> next) => file.latest.edit(_path, next, step: 'change the modes');
    return SettingRow(
      file,
      _path,
      named: false,
      wide: file.phone,
      control: (String id) => WorkOrder(
        label: 'Modes',
        canMove: (int from, int to) => from < on.length && to < on.length,
        onMove: (int from, int to) => write(<String>[for (final Object? each in moveItem(on, from, to)) each! as String]),
        items: <WorkOrderItem>[
          for (final String mode in rows)
            WorkOrderItem(WorkRow(
              id: '$id-$mode',
              name: shopModeLabels[mode]!,
              keepsTools: true,
              tools: <Widget>[
                OnOff(
                  value: on.contains(mode),
                  label: '${shopModeLabels[mode]} mode',
                  // One mode has to stay.
                  onChanged: on.length == 1 && on.contains(mode) ? null : (bool next) => write(next ? <String>[...on, mode] : (<String>[...on]..remove(mode))),
                ),
              ],
            )),
        ],
      ),
    );
  }
}
