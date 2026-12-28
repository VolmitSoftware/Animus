import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/shop_board.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/items/item_picker.dart';

/// How many different items one side of a trade can have.
const int maxGoods = 27;

/// An item of a shop with how many of it.
class CountedItem extends StatelessWidget {
  const CountedItem({required this.id, required this.label, required this.item, required this.onItem, required this.count, required this.onCount, required this.max, super.key});

  final String id, label, item;
  final ValueChanged<String> onItem;
  final int count, max;
  final ValueChanged<int> onCount;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _pick = BoxStyle(display: BoxDisplay.grid, grow: 1, shrink: 1, basis: Length.px(150), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _pick
        ], children: <Widget>[
          // The file says itself when no item has the id.
          ItemPicker(id: id, value: item, label: label, required: true, checked: false, onChanged: onItem),
        ]),
        NumberField(
          label: '$label, amount',
          value: count.toDouble(),
          min: 1,
          max: max.toDouble(),
          whole: true,
          required: true,
          width: 92,
          onChanged: (double? next) {
            if (next != null) onCount(next.toInt());
          },
        ),
      ]);
}

/// One side of a trade: a row for each item, and the way to add one.
///
/// [optional] lets the last item go, as in a trade that gives a book. The first
/// item takes the one at [icon] along while the two are the same.
List<Widget> goodsRows(FileContext file, String path, {required String label, required String noun, required String blank, bool optional = false, String? icon}) {
  final List<Object?> goods = asList(file.at(path));
  final String step = noun == 'takes' ? 'what the shop takes' : 'what the shop gives';

  void write(List<Object?> next, String said) => file.latest.edit(path, next.isEmpty ? null : next, step: said);

  Widget row(int index) {
    final String place = indexPath(path, index), item = below(place, 'item.id');
    final String name = goods.length == 1 ? label : '$label ${index + 1}';
    final bool leaves = goods.length > 1 || optional;
    void move(int by) => write(moveItem(asList(file.latest.at(path)), index, index + by), 'move an item');
    return SettingRow(
      file,
      place,
      label: name,
      docs: Docs.shopEntries,
      tip: index > 0 ? null : (noun == 'takes' ? 'What the player hands over. The trading screen shows the first two.' : 'What the player gets. The trading screen shows the first.'),
      tools: <Widget>[
        if (goods.length > 1)
          ArcaneDropdownMenu(
            trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), tooltip: 'More for $name', size: ButtonSize.iconSm),
            menuLabel: name,
            alignment: DropdownAlignment.right,
            items: <ArcaneMenuItem>[
              MenuItemAction(label: 'Move up', disabled: index == 0, onSelect: () => move(-1)),
              MenuItemAction(label: 'Move down', disabled: index == goods.length - 1, onSelect: () => move(1)),
            ],
          ),
        if (leaves)
          IconButton(
            icon: ArcaneIcon.x(size: IconSize.sm),
            tooltip: 'Remove ${itemWords(asString(file.at(item)) ?? '')} from $label',
            size: ButtonSize.iconSm,
            onPressed: () => write(<Object?>[...asList(file.latest.at(path))]..removeAt(index), 'remove an item'),
          ),
      ],
      control: (String id) => CountedItem(
        id: id,
        label: name,
        item: asString(file.at(item)) ?? '',
        // The icon stays with the first item for as long as it shows that.
        onItem: (String next) => file.latest.editAll(<String, Object?>{
          item: next,
          if (icon != null && index == 0 && file.latest.at(icon) == file.latest.at(item)) icon: next,
        }, step: 'change $step'),
        count: asInt(file.at(below(place, 'amount'))) ?? 1,
        max: 2304,
        onCount: (int next) => file.latest.edit(below(place, 'amount'), next, step: 'change $step', coalesce: place),
      ),
    );
  }

  return <Widget>[
    // Without an item there is no row that could say what is wrong.
    if (goods.isEmpty)
      SettingRow(file, path, label: label, named: false, control: (String _) => _AddItem(file, path, label: label, blank: blank, onAdd: write))
    else ...<Widget>[
      for (int index = 0; index < goods.length; index++) row(index),
      GroupActs(<Widget>[_AddItem(file, path, label: label, blank: blank, onAdd: write)]),
    ],
  ];
}

class _AddItem extends StatelessWidget {
  const _AddItem(this.file, this.path, {required this.label, required this.blank, required this.onAdd});

  final FileContext file;
  final String path, label, blank;
  final void Function(List<Object?> next, String step) onAdd;

  @override
  Widget build(BuildContext context) {
    final bool full = asList(file.at(path)).length >= maxGoods;
    return Button(
      label: 'Add item',
      icon: ArcaneIcon.plus(size: IconSize.sm),
      variant: ButtonVariant.outline,
      size: ButtonSize.sm,
      disabled: full,
      semanticLabel: 'Add item to $label',
      tooltip: full ? 'At most $maxGoods items' : null,
      onPressed: () {
        final List<Object?> now = asList(file.latest.at(path));
        file.expect(indexPath(path, now.length));
        onAdd(<Object?>[
          ...now,
          <String, Object?>{
            'item': <String, Object?>{'id': blank},
            'amount': 1,
          },
        ], 'add an item');
      },
    );
  }
}
