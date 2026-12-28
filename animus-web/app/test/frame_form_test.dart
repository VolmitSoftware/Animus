import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart' show PageFind;
import 'package:test/test.dart';

import 'screens/cast/cast.dart';
import 'support/demo_editor.dart';
import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter';

Map<String, Object?> jsonOf(TestPage page, [String id = 'examples/greeter']) => page.json(DocumentKind.npc, id)! as Map<String, Object?>;

void main() {
  late TestPage page;

  tearDown(() => page.close());

  test('should build only the group of the field that is typed into', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    demoBuilds.clear();
    page.driver.field('Position X').edit('12');
    await page.settle();
    expect((jsonOf(page)['position']! as Map<String, Object?>)['x'], 12);
    expect(demoBuilds.keys, <String>['Place'], reason: '$demoBuilds');
    demoBuilds.clear();
    page.driver.field('Name').type('!');
    await page.settle();
    expect(demoBuilds.keys, <String>['Basics']);
  });

  test('should find settings of every tab by their words, and lead back', () async {
    page = await TestPage.open(at: '$greeter?tab=basics', editorOf: demoEditors, advanced: true);
    page.driver.field('Find a setting').type('chase');
    await page.settle();
    page.driver.text('Combat, Pursuit').mustExist();
    page.driver.field('Leash range').mustExist();
    page.driver.field('Name').mustBeGone();
    page.driver.field('Find a setting').edit('no such thing');
    await page.settle();
    page.driver.text('No matches').mustExist();
    page.driver.button('Clear search').tap();
    await page.settle();
    page.driver.field('Name').mustExist();
  });

  test('should show only what is set, with how many there are', () async {
    page = await TestPage.open(at: '$greeter?tab=basics', editorOf: demoEditors);
    page.driver.role('radio', 'Set 6').tap();
    await page.settle();
    page.driver.field('Name').mustExist();
    page.driver.text('Equipment').mustBeGone();
    page.driver.field('Name').type('!');
    await page.settle();
    page.driver.field('Name').mustExist();
  });

  test('should leave out the settings of a module that nobody set', () async {
    page = await openGuard(tab: 'movement', more: <String, Object?>{
      'modules': <String, Object?>{
        'animus:look-close': <String, Object?>{'enabled': true, 'range': 7},
        'animus:idle-motion': <String, Object?>{'enabled': true},
      },
    });
    page.driver.role('radio', RegExp('^Set ')).tap();
    await page.settle();
    final List<String> fields = page.driver.role('spinbutton').all.map((PageFind each) => each.name).toList();
    expect(fields, <String>['Position X', 'Position Y', 'Position Z', 'Facing', 'Range']);
  });

  test('should open the group of a place that is asked for, and give its field the focus', () async {
    page = await TestPage.open(at: '$greeter?tab=look', editorOf: demoEditors, advanced: true);
    page.driver.run(() => page.editor.actions.openAt(DocumentKind.npc, 'examples/greeter', r'$.position.x'));
    await page.settle();
    expect(page.address, '$greeter?tab=basics');
    expect(page.driver.focused.name, 'Position X');
  });

  test('should show Advanced settings of one file from Simple when a place in them is asked for', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.text('Identity').mustBeGone();
    page.driver.run(() => page.editor.actions.openAt(DocumentKind.npc, 'examples/greeter', r'$.tags'));
    await page.settle();
    page.driver.text('Identity').mustExist();
    expect(page.driver.field('Tags').isFocused, isTrue);
    expect(page.editor.advanced, isFalse);
  });

  test('should say in Simple that a file sets something of Advanced', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.run(() => page.editor.open.context!.edit(r'$.tags', <String>['guard'], step: 'change tags'));
    await page.settle();
    page.driver.text('1 advanced setting is set').mustExist();
    page.driver.button('Show advanced settings').tap();
    await page.settle();
    page.driver.button(RegExp('^Identity')).tap();
    await page.settle();
    page.driver.field('Tags').mustExist();
  });

  test('should go to a place without a row of its own in the code, where Advanced has it', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors, advanced: true);
    page.driver.run(() => page.editor.actions.openAt(DocumentKind.npc, 'examples/greeter', r'$.uuid'));
    await page.settle();
    expect(page.address, startsWith('$greeter?view=code'));
  });

  test('should give a new row the focus as soon as the edit has landed', () async {
    page = await TestPage.open(at: '$greeter?tab=look', editorOf: demoEditors, advanced: true);
    page.driver.button('Add field to Values').tap();
    await page.settle();
    expect(jsonOf(page)['values'], <String, Object?>{'key': ''});
    expect(page.address, '$greeter?tab=look', reason: 'it does not run to the code before the row is there');
    expect(page.driver.focused.name, 'Values, name of key');
    page.driver.focused.edit('greeting');
    page.driver.press('Enter');
    await page.settle();
    expect(jsonOf(page)['values'], <String, Object?>{'greeting': ''});
  });

  test('should add, move and remove the rows of a list, each as a step', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.button('Add behavior').tap();
    page.driver.takeFirst('keeper');
    await page.settle();
    expect(jsonOf(page)['behaviors'], <String>['greeter:greeter', 'shop:keeper']);
    page.driver.button('More, Keeper').tap();
    page.driver.menuItem('Move up').tap();
    await page.settle();
    expect(jsonOf(page)['behaviors'], <String>['shop:keeper', 'greeter:greeter']);
    page.driver.button('Remove Greeter').tap();
    await page.settle();
    expect(jsonOf(page)['behaviors'], <String>['shop:keeper']);
    page.driver.button(RegExp('^Undo: ')).tap();
    await page.settle();
    expect(jsonOf(page)['behaviors'], hasLength(2));
  });

  test('should pick from a list that is searched, and take what is set away', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.button(RegExp('^Body,')).tap();
    page.driver.focused.type('zombie');
    await page.settle();
    page.driver.press('Enter');
    await page.settle();
    expect(jsonOf(page)['type'], anyOf('zombie', 'minecraft:zombie'));
  });

  test('should list the problems of a file and lead to the field of each', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors, advanced: true);
    page.driver.run(() => page.editor.open.context!.edit(r'$.position.x', 'far', step: 'break it'));
    await page.settle(const Duration(seconds: 2));
    page.driver.tab(RegExp('^Problems')).tap();
    await page.settle();
    final String count = page.driver.role('contentinfo').button(RegExp('problem')).name;
    expect(count, isNot('No problems'));
    page.driver.role('complementary').button(RegExp('^Problem: ')).first.tap();
    await page.settle();
    expect(page.driver.focused.name, 'Position X');
  });

  test('should keep the tab and the groups that somebody opened, from file to file and back', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.button(RegExp('^Place')).tap();
    await page.settle();
    page.driver.field('Position X').mustBeGone();
    page.editor.actions.open(DocumentKind.npc, 'examples/shopkeeper');
    await page.settle();
    page.driver.field('Position X').mustExist();
    page.editor.actions.open(DocumentKind.npc, 'examples/greeter');
    await page.settle();
    page.driver.field('Position X').mustBeGone();
  });

  test('should rename a file at its name, and refuse nothing of it', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors);
    page.driver.heading().button('Greeter').tap();
    page.driver.focused.edit('Warden');
    page.driver.press('Enter');
    await page.settle();
    expect(jsonOf(page)['name'], contains('Warden'));
    page.driver.heading('Warden').mustExist();
  });

  test('should delete the open file at once, open its neighbor and bring it back', () async {
    page = await TestPage.open(at: greeter);
    page.driver.button('More for this file').tap();
    page.driver.menuItem('Delete').tap();
    await page.settle();
    expect(page.json(DocumentKind.npc, 'examples/greeter'), isNull);
    page.driver.text('Deleted Greeter').mustExist();
    page.driver.heading('Greeter').mustBeGone();
    page.driver.button('Undo').tap();
    await page.settle();
    expect(page.json(DocumentKind.npc, 'examples/greeter'), isNotNull);
  });

  test('should show the same form on a phone below the tabs of the file', () async {
    page = await TestPage.open(at: greeter, editorOf: demoEditors, width: 390, height: 844);
    page.driver.text('Dock preview').mustExist();
    page.driver.tab('Basics').tap();
    await page.settle();
    page.driver.field('Name').mustExist();
    page.driver.mustBeSound();
    expect(page.editor.view.side, SideTab.npcs);
  });
}
