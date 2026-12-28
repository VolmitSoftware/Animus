// Where the client's ContainerScreen, HopperScreen and DispenserScreen put
// what a chest window shows, in pixels of the game.
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/mc/gui/screen/chest_screen.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:test/test.dart';

import '../support/screen_font.dart';

Map<String, Object?> _item(String id, {String? name, int? count, Object? lore}) => <String, Object?>{
  'type': 'decoration',
  'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:$id', 'name': ?name, 'count': ?count, 'lore': ?lore},
};

ChestLayout _layout(Map<String, Object?> slots, {String resolution = '9x3', String title = 'Bank'}) =>
    layoutChest(<String, Object?>{'resolution': resolution, 'title': title, 'slots': slots});

List<T> _all<T extends ScreenMark>(ScreenSheet sheet) => sheet.marks.whereType<T>().toList();

WordsMark _words(ScreenSheet sheet, String text) => _all<WordsMark>(sheet).firstWhere((WordsMark mark) => mark.text == text);

void main() {
  test('should draw the two parts of the chest texture and both titles without a shadow', () {
    final ScreenSheet sheet = testSheet();
    chestScreen(sheet, _layout(<String, Object?>{}));
    expect(sheet.marks.take(2), <ScreenMark>[
      const SpriteMark('container/generic_54', 0, 0, height: 71),
      const SpriteMark('container/generic_54', 0, 71, top: 126),
    ]);
    final WordsMark title = _words(sheet, 'Bank'), inventory = _words(sheet, 'Inventory');
    expect(<Object>[title.x, title.y, title.shadow, title.runs.single.color], <Object>[8, 6, false, 0x404040]);
    expect(<Object>[inventory.x, inventory.y, inventory.shadow], <Object>[8, 168 - 94, false]);
  });

  test('should put an item and its number where the client puts them', () {
    final ScreenSheet sheet = testSheet();
    chestScreen(sheet, _layout(<String, Object?>{'10': _item('bread', count: 12)}));
    final ItemMark item = _all<ItemMark>(sheet).single;
    expect(<Object>[item.item, item.x, item.y], <Object>[const ScreenItem('bread'), 26, 36]);
    final WordsMark count = _words(sheet, '12');
    expect(<Object>[count.x, count.y, count.shadow], <Object>[26 + 17 - 12, 45, true]);
    expect(sheet.spots, hasLength(27));
    expect(sheet.spots[10].label, 'Slot 11, Bread, 12');
    expect(<int>[sheet.spots[10].x, sheet.spots[10].y, sheet.spots[10].width], <int>[25, 35, 18]);
  });

  test('should use the texture and the places of a hopper and a dispenser', () {
    final ScreenSheet hopper = testSheet(), dispenser = testSheet();
    chestScreen(hopper, _layout(<String, Object?>{'4': _item('bread')}, resolution: '5x1'));
    chestScreen(dispenser, _layout(<String, Object?>{'8': _item('bread')}, resolution: '3x3'));
    expect(
      <Object>[(hopper.marks.first as SpriteMark).sprite, _all<ItemMark>(hopper).single.x, _all<ItemMark>(hopper).single.y],
      <Object>['container/hopper', 44 + 72, 20],
    );
    expect(
      <Object>[(dispenser.marks.first as SpriteMark).sprite, _all<ItemMark>(dispenser).single.x, _all<ItemMark>(dispenser).single.y],
      <Object>['container/dispenser', 62 + 36, 17 + 36],
    );
    expect(_words(dispenser, 'Bank').x, (176 - 24) ~/ 2);
    expect(<int>[WindowShape.of(5, 1).height, WindowShape.of(3, 3).height, WindowShape.of(9, 6).height], <int>[133, 166, 222]);
    expect(<(int, int)>[WindowShape.of(5, 1).own(0), WindowShape.of(3, 3).own(27)], <(int, int)>[(8, 50), (8, 141)]);
  });

  test('should light the slot under the pointer and write its words beside it, over everything', () {
    final ScreenSheet sheet = testSheet(pointer: (30, 40));
    chestScreen(
      sheet,
      _layout(<String, Object?>{
        '10': _item('bread', name: '&aFresh', lore: <String>['Warm', '&7Soft']),
      }),
    );
    final int item = sheet.marks.indexWhere((ScreenMark mark) => mark is ItemMark);
    expect(sheet.marks[item - 1], const SpriteMark('container/slot_highlight_back', 22, 32, width: 24, height: 24));
    expect(sheet.marks[item + 1], const SpriteMark('container/slot_highlight_front', 22, 32, width: 24, height: 24));
    final List<ScreenMark> last = sheet.marks.sublist(sheet.marks.length - 5);
    expect((last[0] as SpriteMark).sprite, 'tooltip/background');
    expect(<Object?>[last[1].x, last[1].y, (last[1] as SpriteMark).height], <Object?>[30, 16, 30 + 24]);
    expect(<(int, int)>[for (final ScreenMark mark in last.skip(2)) (mark.x, mark.y)], <(int, int)>[(42, 28), (42, 40), (42, 50)]);
    final WordsMark name = last[2] as WordsMark, own = last[3] as WordsMark, gray = last[4] as WordsMark;
    expect(
      <Object>[name.runs.single.color, name.runs.single.italic, own.runs.single.color, own.runs.single.italic, gray.runs.single.color],
      <Object>[0x55FF55, false, 0xAA00AA, true, 0xAAAAAA],
    );
  });

  test('should turn the words to the left at the right edge and keep them above the lower one', () {
    final ScreenSheet sheet = ScreenSheet(testFont(), left: -10, top: -10, right: 180, bottom: 60, pointer: (150, 55));
    chestScreen(sheet, _layout(<String, Object?>{'25': _item('bread', name: 'A long name for a loaf')}));
    final SpriteMark plate = _all<SpriteMark>(sheet).firstWhere((SpriteMark mark) => mark.sprite == 'tooltip/background');
    final int width = plate.width! - 24;
    expect(plate.x + 12, 150 - 12 - width);
    expect(plate.y + 12, lessThanOrEqualTo(60 - 8 - 3));
  });

  test('should light a slot without its words while the window is painted', () {
    final ScreenSheet sheet = testSheet(pointer: (30, 40));
    chestScreen(sheet, _layout(<String, Object?>{'10': _item('bread')}), tells: false);
    expect(sheet.tip, isNull);
    expect(_all<SpriteMark>(sheet).map((SpriteMark mark) => mark.sprite), contains('container/slot_highlight_front'));
  });

  test('should draw what the viewer does not see faintly, and leave it out while it is played', () {
    final ChestLayout layout = _layout(<String, Object?>{
      '0': <String, Object?>{..._item('bread'), 'show': 'false'},
    });
    final ScreenSheet edited = testSheet(), played = testSheet(pointer: (10, 20));
    chestScreen(edited, layout);
    chestScreen(played, layout, reveals: false);
    expect(_all<ItemMark>(edited).single.alpha, .45);
    expect(_all<ItemMark>(played), isEmpty);
    expect(_all<SpriteMark>(played).map((SpriteMark mark) => mark.sprite), isNot(contains('tooltip/background')));
  });

  test('should show what the player carries, with its words', () {
    final ScreenSheet sheet = testSheet(pointer: (10, 144));
    chestScreen(
      sheet,
      _layout(<String, Object?>{}),
      carried: <WindowItem?>[for (int at = 0; at < 27; at++) null, const WindowItem('minecraft:cake', count: 3)],
    );
    expect((_all<ItemMark>(sheet).single.x, _all<ItemMark>(sheet).single.y), (8, 143));
    expect(_words(sheet, 'Cake').y, isNonNegative);
  });

  test('should find the slot under a place, and the one beside another', () {
    final WindowShape shape = WindowShape.of(9, 3);
    expect(
      <int?>[shape.slotAt(7, 17), shape.slotAt(24.9, 34.9), shape.slotAt(25, 35), shape.slotAt(6.9, 20), shape.slotAt(20, 72)],
      <int?>[0, 0, 10, null, null],
    );
    final ScreenSheet sheet = testSheet();
    chestScreen(sheet, _layout(<String, Object?>{}));
    Object beside(int from, int across, int down, {bool last = false}) => spotBeside(sheet.spots, sheet.spots[from], across, down, last: last).id;
    expect(
      <Object>[beside(10, 1, 0), beside(10, 0, 1), beside(10, -1, 0, last: true), beside(10, 1, 0, last: true), beside(8, 1, 0), beside(2, 0, -1)],
      <Object>[11, 19, 9, 17, 8, 2],
    );
  });

  test('should say whose head it is', () {
    final ScreenSheet sheet = testSheet();
    chestScreen(
      sheet,
      _layout(<String, Object?>{
        '0': <String, Object?>{
          'type': 'decoration',
          'icon': <String, Object?>{'type': 'playerHead', 'player': 'Notch'},
        },
      }),
    );
    expect(_all<ItemMark>(sheet).single.item, const ScreenItem('player_head', head: 'Notch'));
  });

  test('should shimmer for an enchantment, for what always shimmers and not when told not to', () {
    expect(ScreenItem.of('minecraft:diamond_sword', components: '[enchantments={sharpness:1}]').glint, isTrue);
    expect(ScreenItem.of('minecraft:nether_star').glint, isTrue);
    expect(ScreenItem.of('minecraft:nether_star', components: '[enchantment_glint_override=false]').glint, isFalse);
    expect(ScreenItem.of('minecraft:leather_boots', components: '[dyed_color=255]').dye, 255);
  });
}
