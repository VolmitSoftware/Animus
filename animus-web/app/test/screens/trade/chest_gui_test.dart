import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String board = '/inventory/town%3Aboard';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json([String id = 'town:board']) => page.json(DocumentKind.inventory, id)! as JsonMap;
  Future<void> open({String at = board, double width = 1440, double height = 900}) async => page = await TestPage.open(at: at, files: townFiles(), advanced: true, width: width, height: height);
  Future<void> tap(String button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> choose(String field, String option) async {
    page.driver.field(field).choose(option);
    await page.settle();
  }

  Future<void> slot(int number) async {
    page.driver.byId('chest-window-${number - 1}').tap();
    await page.settle();
  }

  Future<void> dock(String tab) async {
    page.driver.tab(tab).tap();
    await page.settle();
  }

  test('should open what a pressed slot shows, and change every slot with its letter', () async {
    await open();
    await slot(30);
    page.driver.text('Slot 30').mustExist();
    page.driver.text('Key P').mustExist();
    page.driver.role('textbox', 'Name').edit('&aBack');
    await page.settle();
    expect(asMap(asMap(asMap(json()['keys'])['P'])['icon'])['name'], '&aBack');
    page.driver.button('Slot 30, Back. Page 1 of 1').mustExist();
    page.driver.mustBeSound();
  });

  test('should paint slots with a letter as one step, until Escape puts it away', () async {
    await open();
    await choose('Paint', 'Paint P');
    page.driver.byId('chest-window-0').press('Enter');
    page.driver.byId('chest-window-1').press('Enter');
    await page.settle();
    expect(asList(json()['mask']).first, 'PP#######');
    page.driver.press('Escape');
    await page.settle();
    expect(page.driver.field('Paint').value, 'Pick slots');
    page.driver.button(RegExp('^Undo')).tap();
    await page.settle();
    expect(asList(json()['mask']).first, 'P########');
  });

  test('should put a letter away with Escape on the letter itself', () async {
    await open();
    page.driver.button('Paint empty slots').focus();
    await tap('Paint empty slots');
    page.driver.press('Escape');
    await page.settle();
    expect(page.driver.field('Paint').value, 'Pick slots');
  });

  test('should empty a slot with Delete, its own item first', () async {
    await open();
    expect(asMap(json()['slots']).keys, <String>['0']);
    page.driver.byId('chest-window-0').press('Delete');
    await page.settle();
    expect(json().containsKey('slots'), isFalse);
    expect(asList(json()['mask']).first, '#########');
    page.driver.byId('chest-window-0').press('Delete');
    await page.settle();
    expect(asList(json()['mask']).first, ' ########');
  });

  test('should take a letter to paint with from the row under the window', () async {
    await open();
    await tap('Paint empty slots');
    page.driver.byId('chest-window-8').press(' ');
    await page.settle();
    expect(asList(json()['mask']).first, '######## ');
    await tap('Paint empty slots');
    expect(page.driver.field('Paint').value, 'Pick slots');
  });

  test('should give a slot what its letter draws for itself, and take it back', () async {
    await open();
    await slot(2);
    await tap('Use own slot');
    expect(asMap(json()['slots'])['1'], asMap(json()['keys'])['#']);
    page.driver.text('Own slot').mustExist();
    page.driver.role('textbox', 'Name').edit('&eHere');
    await page.settle();
    expect(asMap(asMap(asMap(json()['keys'])['#'])['icon'])['name'], ' ', reason: 'the letter keeps its own');
    await tap('Use the mask');
    expect(asMap(json()['slots']).keys, <String>['0']);
  });

  test('should drop the slots with the last one of them', () async {
    await open();
    await slot(1);
    await tap('Use the mask');
    expect(json().containsKey('slots'), isFalse);
  });

  test('should give the picked slot another letter', () async {
    await open();
    await slot(1);
    await tap('Use the mask');
    await choose('Key', 'P: Previous');
    expect(asList(json()['mask']).first, 'P########');
    await choose('Key', 'Empty');
    expect(asList(json()['mask']).first, ' ########');
  });

  test('should add a key, name its letter and change the mask with it', () async {
    await open();
    await tap('Add key');
    expect(asMap(json()['keys'])['A'], <String, Object?>{
      'type': 'decoration',
      'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:stone'},
    });
    expect(page.driver.focused.name, 'Letter');
    expect(page.driver.focused.value, 'A');
    await tap('Paint A, Stone');
    page.driver.byId('chest-window-3').press('Enter');
    await page.settle();
    page.driver.field('Letter').first.edit('P');
    page.driver.press('Enter');
    await page.settle();
    page.driver.text('"P" is taken').mustExist();
    page.driver.field('Letter').first.edit('Z');
    page.driver.press('Enter');
    await page.settle();
    expect(asMap(json()['keys']).containsKey('Z'), isTrue);
    expect(asList(json()['mask']).first, '###Z#####');
  });

  test('should add the key of a letter that has none', () async {
    await open();
    await dock('Window');
    page.driver.field('Mask').edit('Q########\n#LLLLLLL#\n#LLLLLLL#\n##P#T#N##');
    await page.settle();
    await tap('Add a key for Q');
    expect(asMap(json()['keys']).containsKey('Q'), isTrue);
    expect(page.driver.focused.value, 'Q');
  });

  test('should fit the mask to another size of the window', () async {
    await open();
    await dock('Window');
    await choose('Size', '9x2');
    page.driver.text(RegExp('mask has 4 rows')).mustExist();
    await tap('Fit to the window');
    expect(json()['mask'], <String>['#########', '#LLLLLLL#']);
    expect(json()['resolution'], '9x2');
  });

  test('should remove slots that lie outside of a smaller window', () async {
    await open();
    await slot(36);
    await tap('Use own slot');
    await dock('Window');
    await choose('Size', '9x2');
    page.driver.text('Slot 36 lies outside of the window').mustExist();
    await tap('Remove it');
    expect(asMap(json()['slots']).keys, <String>['0']);
    page.driver.text('Slot 36 lies outside of the window').mustBeGone();
  });

  test('should write only what the shown variant draws in place of the base window', () async {
    await open();
    await choose('Shown', 'night');
    page.driver.role('group', 'Chest window, night: Town board at night').mustExist();
    await dock('Window');
    page.driver.text('Editing').mustExist();
    page.driver.field('Title').edit('&1Closed');
    await choose('Paint', 'Paint empty');
    page.driver.byId('chest-window-0').press('Enter');
    await page.settle();
    final JsonMap night = asMap(asMap(asList(json()['variants']).single)['presentation']);
    expect(night['title'], '&1Closed');
    expect(asList(night['mask']).first, ' ########');
    expect(json()['title'], startsWith('&8Town board'));
    expect(asList(json()['mask']).first, '#########');
  });

  test('should show a new variant from its menu, and say what it replaces', () async {
    await open();
    await dock('Window');
    await tap('Add variant');
    expect(asMap(asList(json()['variants']).last)['id'], 'variant2');
    page.driver.field('Mask').first.mustExist();
    page.driver.role('checkbox', 'Keys').tap();
    await page.settle();
    expect(asMap(asMap(asMap(asList(json()['variants']).last)['presentation'])['keys']).keys, asMap(json()['keys']).keys);
    page.driver.role('checkbox', 'Keys').tap();
    await page.settle();
    expect(asMap(asMap(asList(json()['variants']).last)['presentation']).containsKey('keys'), isFalse);
    page.driver.text(RegExp('Removed the keys of variant2')).mustExist();
  });

  test('should fill the slots of a letter from a list, and remove it again', () async {
    await open(at: '/inventory/shop%3Acounter');
    await dock('Window');
    page.driver.button(RegExp('^List')).tap();
    await page.settle();
    await tap('Add list');
    expect(asMap(json('shop:counter')['list'])['source'], "['a', 'b', 'c']");
    page.driver.text(RegExp('does not appear in the mask|is not in the mask')).mustExist();
    await tap('Remove list');
    expect(json('shop:counter').containsKey('list'), isFalse);
    page.driver.text('Removed the list').mustExist();
  });

  test('should lead a problem to its place in the dock', () async {
    await open();
    page.driver.run(() => page.editor.actions.openAt(DocumentKind.inventory, 'town:board', r'$.keys.T.trueIcon.name'));
    await page.settle();
    expect(page.driver.focused.name, 'Name');
    expect(page.driver.focused.value, '&aSneaking');
    page.driver.run(() => page.editor.actions.openAt(DocumentKind.inventory, 'town:board', r'$.slots["0"].icon.player'));
    await page.settle();
    page.driver.text('Slot 1').mustExist();
    expect(page.driver.focused.name, 'Player');
  });

  test('should lead there on a phone too, where the dock stands among the tabs', () async {
    await open(width: 390, height: 844);
    page.driver.mustBeSound();
    for (final (String place, String tab, String field) in <(String, String, String)>[(r'$.title', 'Window', 'Title'), (r'$.slots["0"].icon.player', 'Slot', 'Player'), (r'$.keys.P.icon.name', 'Window', 'Name')]) {
      page.driver.run(() => page.editor.actions.openAt(DocumentKind.inventory, 'town:board', place));
      await page.settle();
      expect(page.driver.focused.name, field, reason: place);
      expect(page.driver.role('tab', tab).exists, isTrue);
    }
  });

  test('should offer to take out a preset that the server cannot read', () async {
    page = await TestPage.open(
      at: '/inventory/town%3Aframed',
      files: townFiles(<String, Object?>{
        'gui/inventories/town/framed.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'preset': 'shop-frame', 'title': 'Framed'},
      }),
      advanced: true,
    );
    page.driver.text(RegExp('Uses the preset shop-frame')).mustExist();
    await tap('Remove preset');
    expect(json('town:framed').containsKey('preset'), isFalse);
    page.driver.text(RegExp('Uses the preset shop-frame')).mustBeGone();
  });
}
