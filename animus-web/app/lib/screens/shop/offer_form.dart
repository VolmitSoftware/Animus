import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/shop_board.dart';
import '../../logic/gui/shop_entries.dart';
import '../../logic/gui/shop_words.dart';
import '../../logic/plural.dart';
import '../../logic/suggest/field_profiles.dart';
import '../../logic/words.dart';
import '../../model/animus_document.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/time_row.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/items/item_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../parts/text/guide_field.dart';
import 'item_details.dart';
import 'offer_goods.dart';
import 'shop_work.dart';

/// How a shop compares the items it takes.
const List<Pick<String>> itemMatches = <Pick<String>>[Pick<String>('strict', 'Exact'), Pick<String>('legacy', 'Loose')];

/// What a kind drops that it has no use for, in the words of the form.
const Map<String, String> _dropped = <String, String>{
  'needs': 'what it takes',
  'gives': 'what it gives',
  'price': 'the price',
  'levels': 'the levels',
  'commands': 'the commands',
  'stock': 'the stock',
  'limit': 'the limits',
  'book': 'the book',
  'sellPartial': 'selling a part',
};

/// The settings of one offer.
class OfferForm extends StatelessWidget {
  const OfferForm(this.file, this.offer, this.row, {this.notes = const <Diagnostic>[], super.key});

  final FileContext file;
  final BoardOffer offer;

  /// Its row in the list, which keeps its groups open when it moves.
  final String row;

  /// What the window of the shop does not show of it.
  final List<Diagnostic> notes;

  JsonMap get _shop => asMap(file.document.json);
  String _at(String keys) => below(offer.ref.path, keys);

  @override
  Widget build(BuildContext context) {
    final String type = offer.type;
    final bool chests = isContainerShop(_shop), advanced = file.advanced;
    final bool money = type == 'buy' || type == 'sell' || type == 'command' || type == 'trade' && !chests;
    // The trade of a book shop names its book in place of what it gives, which
    // stays on screen for as long as the file has it.
    final bool copies = type == 'trade' && (isBookShop(_shop) || offer.entry.containsKey('book'));
    final List<Widget> rows = <Widget>[
      _kind(chests),
      if (type == 'trade') ...<Widget>[
        ...goodsRows(file, _at('needs'), label: 'Takes', noun: 'takes', blank: 'minecraft:emerald'),
        if (copies) TextRow(file, _at('book'), label: 'Book title'),
        if (!copies || offer.entry.containsKey('gives')) ...goodsRows(file, _at('gives'), label: 'Gives', noun: 'gives', blank: 'minecraft:bread', optional: copies, icon: _at('item.id')),
        if (!chests && (advanced || _iconDiffers)) _icon(),
      ] else
        _item(type),
      if (money) ..._price(type),
      if (type == 'command') _commands(),
      _display(type),
      if (advanced) ...<Widget>[
        if (type != 'static') _rules(type, chests),
        _details(type),
        _placement(),
      ],
    ];
    return StyledBox(children: <Widget>[
      if (!file.finding)
        for (final Diagnostic note in notes) GuiNotice(noteWords(note), tone: WorkTone.neutral),
      WorkProperties(depth: 1, children: shownRows(file, rows)),
    ]);
  }

  Widget _kind(bool chests) {
    final List<String> kinds = <String>[
      for (final String kind in shopOfferKinds)
        if (!chests || kind == 'trade' || kind == 'static' || kind == offer.type) kind,
    ];
    return ChoiceRow<String>(
      file,
      _at('type'),
      label: 'Kind',
      tip: chests ? 'A chest shop trades items for items, so it has trades and decorations only.' : null,
      keepsStandard: true,
      beside: false,
      options: <Pick<String>>[for (final String kind in kinds) Pick<String>(kind, offerKindTags[kind]!)],
      onChanged: _changeKind,
    );
  }

  void _changeKind(String kind) {
    if (kind == offer.type) return;
    final JsonMap before = asMap(file.latest.at(offer.ref.path));
    final JsonMap after = withShopEntryType(before, kind, container: isContainerShop(_shop), bookShop: isBookShop(_shop));
    final List<String> gone = <String>[
      for (final MapEntry<String, String> each in _dropped.entries)
        if (before.containsKey(each.key) && !after.containsKey(each.key)) each.value,
    ];
    editShop(file, (JsonMap shop) => setOfferKind(shop, offer.ref, kind), step: 'change the kind of an offer', opens: row);
    if (gone.isNotEmpty) file.editor.toasts.undoable('Dropped ${namesLine(gone)}');
  }

  /// Whether the menu shows another item than the first that a trade gives.
  bool get _iconDiffers {
    final Object? given = asMap(asMap(asList(offer.entry['gives']).firstOrNull)['item'])['id'];
    return given != null && asMap(offer.entry['item'])['id'] != given;
  }

  /// What the menu shows of a trade.
  Widget _icon() {
    final String path = _at('item'), name = below(path, 'id');
    return SettingRow(
      file,
      path,
      label: 'Icon',
      docs: Docs.shopEntries,
      control: (String id) => ItemPicker(
        id: id,
        value: asString(file.at(name)) ?? '',
        label: 'Icon',
        required: true,
        checked: false,
        onChanged: (String next) => file.latest.edit(name, next, step: 'change the icon'),
      ),
    );
  }

  Widget _item(String type) {
    final String path = _at('item');
    final String label = switch (type) { 'sell' => 'Takes', 'static' => 'Shows', _ => 'Gives' };
    return SettingRow(
      file,
      path,
      label: label,
      tip: type == 'command' ? 'The icon that players click. A command offer sells only its commands.' : null,
      docs: Docs.shopEntries,
      control: (String id) => CountedItem(
        id: id,
        label: label,
        item: asString(file.at(below(path, 'id'))) ?? '',
        onItem: (String next) => file.latest.edit(below(path, 'id'), next, step: 'change the item'),
        count: asInt(file.at(below(path, 'count'))) ?? 1,
        max: 99,
        onCount: (int next) => file.latest.edit(below(path, 'count'), next == 1 ? null : next, step: 'change the amount', coalesce: '$path.count'),
      ),
    );
  }

  Widget _time(FileContext file, String key, String label, {String? tip}) => TimeRow(
        file,
        _at(key),
        label: label,
        tip: tip,
        value: file.at(_at(key)),
        seconds: true,
        max: 315360000,
        placeholder: 'Never',
        onChanged: (int? next) => file.edit(_at(key), next, step: changeStep(label), coalesce: _at(key)),
      );

  List<Widget> _price(String type) {
    final FileContext sale = file.tidy(_at('discount'));
    return <Widget>[
      NumberRow(
        file,
        _at('price'),
        label: switch (type) { 'trade' => 'Also costs', 'sell' => 'Pays', _ => 'Price' },
        tip: type == 'trade' ? 'Money on top of the items.' : 'For all of the items together. 0 is free.',
        min: 0,
        placeholder: type == 'trade' ? 'None' : '0',
      ),
      if (file.advanced) ...<Widget>[
        if (type != 'sell') NumberRow(file, _at('levels'), whole: true, min: 0, placeholder: 'None'),
        SettingRow(
          file,
          _at('discount.price'),
          label: 'Sale price',
          beside: <String>[_at('discount')],
          control: (String id) => NumberField(
            id: id,
            value: asDouble(file.at(_at('discount.price'))),
            min: 0,
            placeholder: 'None',
            // A sale is nothing without its price.
            onChanged: (double? next) => next == null
                ? file.latest.edit(_at('discount'), null, step: 'end the sale', coalesce: _at('discount.price'))
                : file.latest.edit(_at('discount.price'), jsonNumber(next), step: 'change the sale price', coalesce: _at('discount.price')),
          ),
        ),
        if (asMap(offer.entry['discount']).isNotEmpty) ...<Widget>[
          TextRow(sale, _at('discount.start'), label: 'Sale starts', placeholder: '2026-12-20T00:00:00Z'),
          TextRow(sale, _at('discount.end'), label: 'Sale ends', placeholder: '2026-12-27T00:00:00Z'),
        ],
      ],
    ];
  }

  Widget _commands() {
    final String path = _at('commands');
    return SettingPart(
      places: <String>[path],
      child: WorkProperty(
        label: 'Commands',
        wide: true,
        tip: 'Run after the purchase. {player}, {uuid}, {amount} and {price} fill in.',
        tipHref: Docs.shopEntries.url,
        control: OrderedRows(
          file,
          path,
          label: 'Commands',
          noun: 'command',
          min: 1,
          max: 16,
          blank: () => <String, Object?>{'command': '', 'as': 'console'},
          item: (int index, Object? value) {
            final String command = asString(asMap(value)['command']) ?? '', place = indexPath(path, index);
            return OrderedItem(
              command.isEmpty ? 'Command ${index + 1}' : command,
              marks: <Widget>[RowFact(asMap(value)['as'] == 'player' ? 'Player' : 'Console')],
              body: () => WorkProperties(depth: 1, children: <Widget>[
                SettingRow(
                  file,
                  childPath(place, 'command'),
                  label: 'Command',
                  wide: true,
                  control: (String id) => GuideField(
                    id: id,
                    label: 'Command ${index + 1}',
                    value: command,
                    code: true,
                    profile: shopCommandProfile,
                    placeholder: 'give {player} diamond 1',
                    onChanged: (String next) => file.latest.edit(childPath(place, 'command'), next, step: 'change a command', coalesce: '$place.command'),
                  ),
                ),
                ChoiceRow<String>(file, childPath(place, 'as'), label: 'Run by', standard: 'console', keepsStandard: true, options: const <Pick<String>>[Pick<String>('console', 'Console'), Pick<String>('player', 'Player')]),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _display(String type) {
    final String path = _at('display');
    final FileContext tidy = file.tidy(path);
    return partGroup(
      tidy,
      'Name and lore',
      <String>[path],
      of: row,
      () => <Widget>[
        GuiTextRow(tidy, below(path, 'name'), label: 'Name', item: true),
        GuiLinesRow(tidy, below(path, 'lore'), label: 'Lore'),
        if (file.advanced && type != 'static') ...<Widget>[
          SwitchRow(tidy, below(path, 'showPrice'), label: 'Price line', standard: true),
          SwitchRow(tidy, below(path, 'showLimit'), label: 'Limit line', standard: true),
        ],
      ],
      also: type,
      summary: () => _said(asMap(offer.entry['display']).length),
    );
  }

  static String _said(int set) => set == 0 ? 'Not set' : 'Set $set';

  Widget _rules(String type, bool chests) {
    final FileContext stock = file.tidy(_at('stock')), limit = file.tidy(_at('limit'));
    final JsonMap limits = asMap(offer.entry['limit']);
    final String unit = type == 'buy' || type == 'sell' ? 'items' : 'purchases';
    final bool keepsStock = shopEntryKeeps(type, 'stock', container: chests) || offer.entry.containsKey('stock');
    const List<String> keys = <String>['stock', 'limit', 'permission', 'allowStack', 'sellPartial', 'dropWhenFull', 'closeAfterPurchase', 'broadcast', 'match'];
    return partGroup(
      file,
      'Rules',
      <String>[for (final String key in keys) _at(key)],
      of: row,
      () => <Widget>[
        if (keepsStock) ...<Widget>[
          NumberRow(stock, _at('stock.maximum'), label: 'Stock', whole: true, min: 0, placeholder: 'No limit', tip: 'For everyone together. It stays when the server restarts.'),
          if (asMap(offer.entry['stock']).isNotEmpty) _time(stock, 'stock.restockSeconds', 'Restock'),
        ],
        NumberRow(limit, _at('limit.perPlayer'), label: 'Per player', whole: true, min: 0, placeholder: 'No limit', tip: 'How many $unit each player may take.'),
        NumberRow(limit, _at('limit.global'), label: 'All players', whole: true, min: 0, placeholder: 'No limit', tip: 'How many $unit all players together may take.'),
        if (limits.isNotEmpty) _time(limit, 'limit.resetSeconds', 'Limits reset', tip: 'Counted from the first purchase.'),
        TextRow(file, _at('permission'), label: 'Permission', code: true, placeholder: 'None'),
        if (type == 'buy') SwitchRow(file, _at('allowStack'), label: 'Shift buys a stack'),
        if (type == 'sell') SwitchRow(file, _at('sellPartial'), label: 'Sell a part'),
        if (type != 'sell') SwitchRow(file, _at('dropWhenFull'), label: 'Drop when full'),
        SwitchRow(file, _at('closeAfterPurchase'), label: 'Close after'),
        SettingRow(
          file,
          _at('broadcast'),
          label: 'Broadcast',
          control: (String id) => GuideField(
            id: id,
            label: 'Broadcast',
            value: asString(file.at(_at('broadcast'))) ?? '',
            profile: shopBroadcastProfile,
            placeholder: '&6{player} bought {item}',
            onChanged: (String next) => file.latest.edit(_at('broadcast'), next.trim().isEmpty ? null : next, step: 'change the broadcast', coalesce: _at('broadcast')),
          ),
        ),
        _match(),
      ],
      also: (type, chests),
    );
  }

  Widget _match() => SettingRow(
        file,
        _at('match'),
        label: 'Item matching',
        control: (String id) => ChoiceField<String>(
          id: id,
          label: 'Item matching',
          value: asString(file.at(_at('match'))) ?? '',
          options: const <Pick<String>>[Pick<String>.unset('', 'As the shop'), ...itemMatches],
          onChanged: (String next) => file.latest.edit(_at('match'), next.isEmpty ? null : next, step: 'change item matching'),
        ),
      );

  /// The items of the offer with the names of their rows.
  List<(String, String)> _items(String type) => <(String, String)>[
        if (type == 'trade')
          for (final (String key, String label) in const <(String, String)>[('needs', 'Takes'), ('gives', 'Gives')])
            for (final (int at, Object? each) in asList(offer.entry[key]).indexed) (below(indexPath(_at(key), at), 'item'), '$label ${itemWords(asString(asMap(asMap(each)['item'])['id']) ?? '')}')
        else
          (_at('item'), itemWords(asString(asMap(offer.entry['item'])['id']) ?? '')),
      ];

  Widget _details(String type) {
    final List<(String, String)> items = _items(type);
    int set() => items.where(((String, String) each) => (asString(file.at(below(each.$1, 'components'))) ?? '').isNotEmpty).length;
    return partGroup(
      file,
      'Item details',
      <String>[for (final (String path, String _) in items) below(path, 'components')],
      of: row,
      () => <Widget>[
        if (items.length == 1)
          ...itemDetailRows(file, items.single.$1, items.single.$2)
        else
          for (final (int at, (String path, String name)) in items.indexed)
            partGroup(
              file,
              capital(name),
              <String>[below(path, 'components')],
              of: '$row $at',
              () => itemDetailRows(file, path, name),
              depth: 2,
            ),
      ],
      also: items.map(((String, String) each) => each.$2).join('\n'),
      summary: () => _said(set()),
    );
  }

  Widget _placement() {
    final int pages = asList(_shop['pages']).length, slots = shopPageRows(_shop, offer.ref.page) * 9;
    return partGroup(
      file,
      'Placement',
      <String>[_at('id')],
      of: row,
      () => <Widget>[
        SettingRow(
          file,
          _at('id'),
          label: 'Id',
          control: (String id) => NameField(
            id: id,
            name: offer.id,
            label: 'Id',
            refuses: (String to) => to.isEmpty ? 'Needs an id' : (shopEntryIds(asMap(file.latest.document.json)).contains(to) ? '"$to" is taken' : null),
            onRename: (String to) => file.latest.edit(_at('id'), to, step: 'change the id of an offer'),
          ),
        ),
        if (pages > 1)
          SettingPart(
            places: const <String>[],
            child: WorkProperty(
              label: 'Page',
              control: ChoiceField<int>(
                label: 'Page',
                beside: false,
                value: offer.ref.page,
                options: <Pick<int>>[for (int at = 0; at < pages; at++) Pick<int>(at, shopPageName(_shop, at))],
                onChanged: (int to) => editShop(file, (JsonMap shop) => moveOfferToPage(shop, offer.ref, to), step: 'move offer to another page', opens: row),
              ),
            ),
          ),
        SettingPart(
          places: const <String>[],
          child: WorkProperty(
            label: 'Slot',
            tip: 'Its place in the chest window, counted from the top left. An offer that is there already takes the old place.',
            control: NameField(
              name: '${offer.ref.slot + 1}',
              label: 'Slot',
              refuses: (String to) => switch (int.tryParse(to)) { final int slot when slot >= 1 && slot <= slots => null, _ => 'Use 1 to $slots' },
              onRename: (String to) => editShop(file, (JsonMap shop) => moveOfferToSlot(shop, offer.ref, int.parse(to) - 1), step: 'move offer', opens: row),
            ),
          ),
        ),
      ],
      also: (offer.ref.key, pages, slots, JsonPart(<Object?>[for (int at = 0; at < pages; at++) shopPageName(_shop, at)])),
      summary: () => 'Slot ${offer.ref.slot + 1}',
    );
  }
}
