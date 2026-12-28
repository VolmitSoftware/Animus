import 'package:animus_editor/frame/editor_scope.dart';
import 'package:animus_editor/frame/editor_view.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:test/test.dart';

import 'support/page.dart';

const String greeter = '/npc/examples%2Fgreeter', keeper = '/npc/examples%2Fshopkeeper', bakery = '/shop/shop%3Abakery';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  final Map<String, (Place, String)> addresses = <String, (Place, String)>{
    '': (Place.overview, 'Overview'),
    greeter: (Place.file, 'Position'),
    '$greeter?tab=look': (Place.file, 'Equipment'),
    bakery: (Place.file, 'Offers'),
    '/npcs': (Place.file, 'NPCs'),
    '/list/shop': (Place.file, 'Bakery'),
    '/recordings': (Place.file, 'Recordings'),
    '/sync': (Place.file, 'Server'),
    '/import': (Place.import, 'Import'),
  };
  for (final MapEntry<String, (Place, String)> each in addresses.entries) {
    test('should open ${each.key.isEmpty ? 'the workspace' : each.key} at its place', () async {
      page = await TestPage.open(at: each.key);
      expect(page.editor.place, each.value.$1);
      expect(page.driver.screen, contains(each.value.$2));
      expect(page.address, each.key, reason: 'the address stays as it was given');
      page.driver.mustBeSound();
    });
  }

  test('should open Start, pairing, Import and an unknown page without a workspace', () async {
    page = await TestPage.open(address: '/');
    expect(page.editor.place, Place.start);
    page.driver.run(() => page.host.history.open(Uri.parse('/citizens')));
    await page.settle();
    expect(page.editor.place, Place.import);
    page.driver.run(() => page.host.history.open(Uri.parse('/pair')));
    await page.settle();
    expect(page.editor.place, Place.pair);
    page.driver.run(() => page.host.history.open(Uri.parse('/nowhere?at=all')));
    await page.settle();
    expect(page.editor.place, Place.missing);
    page.driver.text('This page does not exist').mustExist();
    page.driver.text('#/nowhere?at=all').mustExist();
    page.driver.button('All workspaces').tap();
    await page.settle();
    expect(page.editor.place, Place.start);
    expect(page.address, '/');
  });

  test('should say so when this browser has no such workspace, and when its server is not paired', () async {
    page = await TestPage.open(address: '/workspace/ws-gone/npcs');
    expect(page.editor.absence, Absence.gone);
    page.driver.mustBeSound();
    page.driver.run(() => page.host.history.open(Uri.parse('/workspace/server-abc/npcs')));
    await page.settle();
    expect(page.editor.absence, Absence.unpaired);
    page.driver.tab('NPCs').mustBeGone();
  });

  test('should leave a file with Back, and not make a step for a tab', () async {
    page = await TestPage.open(at: greeter);
    page.editor.actions.open(DocumentKind.npc, 'examples/shopkeeper');
    await page.settle();
    expect(page.address, keeper);
    page.driver.tab('Look').tap();
    await page.settle();
    expect(page.address, '$keeper?tab=look');
    page.driver.tab('Combat').tap();
    await page.settle();
    await page.back();
    expect(page.address, startsWith(greeter), reason: 'one step back, whatever tabs were opened');
    page.driver.heading('Greeter').mustExist();
  });

  test('should mark no file in the lists while the Overview stands in the middle', () async {
    page = await TestPage.open(at: greeter);
    expect(page.editor.marked?.documentId, 'examples/greeter');
    await page.go('');
    page.driver.heading('Overview').mustExist();
    expect(page.editor.marked, isNull);
    await page.go('/list/shop');
    expect(page.editor.marked?.documentId, 'examples/greeter');
  });

  test('should keep the tab from file to file of one kind', () async {
    page = await TestPage.open(at: '$greeter?tab=look');
    page.editor.actions.open(DocumentKind.npc, 'examples/shopkeeper');
    await page.settle();
    expect(page.driver.tab('Look').isSelected, isTrue);
    expect(page.driver.heading().first.words, contains('Baker'));
  });

  test('should offer the file before with a button that says its name', () async {
    page = await TestPage.open(at: greeter);
    page.driver.button(RegExp('^Back to')).mustBeGone();
    page.editor.actions.open(DocumentKind.shop, 'shop:bakery');
    await page.settle();
    page.driver.button('Back to Greeter').tap();
    await page.settle();
    expect(page.address, startsWith(greeter));
    page.driver.button(RegExp('^Back to')).mustBeGone();
  });

  test('should keep the open file in sight at the address of a list', () async {
    page = await TestPage.open(at: greeter);
    await page.go('/list/shop');
    page.driver.heading('Greeter').mustExist();
    expect(page.driver.tab('Library').isSelected, isTrue);
    page.driver.link(RegExp('^Bakery')).mustExist();
  });

  test('should show the list as the page on a phone', () async {
    page = await TestPage.open(at: '/list/shop', width: 390, height: 844);
    expect(page.editor.listFills, isTrue);
    page.driver.heading('Greeter').mustBeGone();
    page.driver.link(RegExp('^Bakery')).tap();
    await page.settle();
    expect(page.address, bakery);
    expect(page.editor.listFills, isFalse);
    await page.back();
    expect(page.editor.listFills, isTrue);
  });

  test('should answer old links to the preview with the dock', () async {
    page = await TestPage.open(at: '$greeter?view=preview');
    expect(page.driver.tab('Preview').isSelected, isTrue);
    expect(page.editor.view.dockOpen, isTrue);
    page.driver.tab('Basics').mustExist();
    expect(page.driver.tab('Basics').isSelected, isTrue);
  });

  test('should open the New dialog at its address and go back when it closes', () async {
    page = await TestPage.open(at: greeter);
    await page.go('/new/shop?folder=town&name=Baker');
    page.driver.dialog().mustExist();
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog().mustBeGone();
    expect(page.address, startsWith(greeter));
  });

  test('should name the page in the title of the browser tab', () async {
    page = await TestPage.open(at: greeter);
    expect(page.host.titles.last, contains('Greeter'));
    await page.go('/list/shop');
    expect(page.host.titles.last, isNot(contains('Greeter')));
    page.editor.go(const HomeRoute());
    await page.settle();
    expect(page.host.titles.last, isNot(contains('Town')));
  });

  test('should land on the file that was open last, or on the first NPC', () async {
    page = await TestPage.open(at: bakery);
    page.driver.run(() => page.editor.go(const HomeRoute()));
    await page.settle();
    page.driver.run(() => page.editor.land(page.workspaceId));
    await page.settle();
    expect(page.address, bakery);
    expect(page.editor.view.side, SideTab.npcs);
  });
}
