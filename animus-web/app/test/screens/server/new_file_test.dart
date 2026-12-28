import 'package:animus_editor/frame/editor_view.dart' show NewFile;
import 'package:animus_editor/logic/gui/shop_templates.dart';
import 'package:animus_editor/logic/offline/new_documents.dart';
import 'package:animus_editor/logic/page/new_file_kinds.dart' show simpleNewKinds;
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart' show StoreLibrary;
import 'package:animus_editor/state/library.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/live_page.dart';
import '../../support/page.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> open({String at = '', bool advanced = false, double width = 1440}) async => page = await TestPage.open(at: at, advanced: advanced, width: width);

  Future<void> tap(PageFind control) async {
    control.tap();
    await page.settle();
  }

  Set<String> ids(DocumentKind kind) => <String>{for (final LibraryEntry each in page.editor.store.library(kind)) each.id};

  Future<void> choose(String field, Pattern option) async {
    await tap(page.driver.byId(field));
    final PageFind plain = page.driver.option(option);
    await tap(plain.exists ? plain : page.driver.dialog().last.button(option).first);
  }

  test('should list the kinds of the mode with a line each', () async {
    await open(at: '/new');
    page.driver.dialog('New file').mustExist();
    for (final String kind in <String>['NPC', 'Conversation', 'Behavior', 'Shop', 'Route', 'Hologram', 'Recording']) {
      page.driver.dialog().button(RegExp('^$kind')).mustExist();
    }
    page.driver.dialog().button(RegExp('^Quest')).mustBeGone();
    page.driver.mustBeSound();
    await tap(page.driver.dialog().button(RegExp('^Shop')));
    page.driver.dialog('New shop').mustExist();
    expect(page.driver.focused.name, 'Title');
    await tap(page.driver.button('All kinds'));
    page.driver.dialog('New file').mustExist();
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog().mustBeGone();
  });

  test('should make a file of every kind that is open afterwards, as the form of its kind can read it', () async {
    await open(advanced: true);
    for (final DocumentKind kind in creatableKinds) {
      if (kind == DocumentKind.skin) continue;
      final Set<String> before = ids(kind);
      await page.go('/new/${kind.wireName}');
      page.driver.dialog().mustExist();
      page.driver.mustBeSound();
      if (page.driver.byId('new-name').exists) page.driver.byId('new-name').edit('Harbor ${kind.wireName}');
      if (kind == DocumentKind.animation) await choose('new-rig', RegExp('.'));
      await page.settle();
      await tap(page.driver.byId('new-create'));
      expect(page.driver.dialog().exists, isFalse, reason: '$kind: ${page.driver.dialog().exists ? page.driver.screen : ''}');
      final String made = ids(kind).difference(before).single;
      expect(page.editor.file?.documentId, made, reason: '$kind opens');
      expect(page.editor.store.document(kind, made)?.valid, isTrue, reason: '$kind is sound');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('should offer Simple only what Simple lists', () async {
    await open();
    for (final DocumentKind kind in simpleNewKinds) {
      await page.go('/new/${kind.wireName}');
      page.driver.byId('new-name').mustExist();
      page.driver.field('Id').mustBeGone();
      page.driver.press('Escape');
      await page.settle();
    }
  });

  test('should make an NPC with the body and the folder that were chosen, on Enter', () async {
    await open(at: '/npc/examples%2Fgreeter', advanced: true);
    page.editor.actions.newFile(const NewFile(kind: DocumentKind.npc));
    await page.settle();
    page.driver.field('Name').edit('Dockhand');
    expect(page.driver.field('Id').value, 'examples/dockhand');
    await tap(page.driver.byId('new-body'));
    page.driver
      ..type('villager')
      ..press('Enter');
    await page.settle();
    page.driver.field('Name').press('Enter');
    await page.settle();
    final Map<String, Object?> npc = page.json(DocumentKind.npc, 'examples/dockhand')! as Map<String, Object?>;
    expect(npc['name'], 'Dockhand');
    expect(npc['type'], 'minecraft:villager');
    page.driver.heading('Dockhand').mustExist();
  });

  test('should name the giver of a quest by the id of the NPC, not by its file', () async {
    await open(at: '/new/quest', advanced: true);
    page.driver.field('Title').edit('Welcome');
    await choose('new-npc', RegExp('^Greeter'));
    await tap(page.driver.button('Create quest'));
    final String made = ids(DocumentKind.quest).single;
    expect((page.json(DocumentKind.quest, made)! as Map<String, Object?>)['givers'], <String>['greeter']);
    expect(page.editor.store.document(DocumentKind.quest, made)?.valid, isTrue);
  });

  test('should refuse an id that is taken or not allowed under its field', () async {
    await open(at: '/new/npc', advanced: true);
    page.driver.field('Name').edit('Greeter');
    page.driver.field('Id').edit('examples/greeter');
    await tap(page.driver.button('Create NPC'));
    page.driver.dialog('New NPC').mustExist();
    page.driver.text(RegExp('taken|already|exists')).mustExist();
    page.driver.field('Id').edit('Not Allowed!');
    await page.settle();
    expect(page.driver.field('Id').description, isNotEmpty);
    page.driver.press('Escape');
    await page.settle();
    page.driver.dialog().mustBeGone();
  });

  test('should refuse in the dialog a name that the file would refuse', () async {
    await open(advanced: true);
    for (final DocumentKind kind in <DocumentKind>[DocumentKind.npc, DocumentKind.quest, DocumentKind.inventory]) {
      final Set<String> before = ids(kind);
      await page.go('/new/${kind.wireName}');
      page.driver.byId('new-name').edit('N' * 5000);
      page.driver.byId('new-id').edit(kind == DocumentKind.npc ? 'local/long' : 'local:long');
      await page.settle();
      await tap(page.driver.byId('new-create'));
      page.driver.dialog().mustExist();
      expect(page.driver.screen, contains(RegExp('[Aa]t most')), reason: '$kind');
      expect(ids(kind), before, reason: '$kind');
      page.driver.byId('new-name').edit('Short');
      await page.settle();
      await tap(page.driver.byId('new-create'));
      page.driver.dialog().mustBeGone();
    }
  });

  test('should duplicate a file under a new name with the name chosen', () async {
    await open(at: '/shop/shop%3Abakery');
    page.editor.actions.duplicate(page.editor.store.document(DocumentKind.shop, 'shop:bakery')!);
    await page.settle();
    page.driver.dialog('Duplicate Bakery').mustExist();
    page.driver.type('Fish stall');
    page.driver.press('Enter');
    await page.settle();
    final Map<String, Object?> copy = page.json(DocumentKind.shop, 'shop:fish-stall')! as Map<String, Object?>;
    expect(copy['title'], 'Fish stall');
    expect(copy['offers'], (page.json(DocumentKind.shop, 'shop:bakery')! as Map<String, Object?>)['offers']);
  });

  test('should come back to a behavior after its shop was made first', () async {
    await open(at: '/new/behavior');
    page.driver.field('Name').edit('Harbor trade');
    await choose('new-start-from', RegExp('^${BehaviorTemplate.shop.label}'));
    await tap(page.driver.button('Create behavior'));
    page.driver.dialog('New behavior').mustExist();
    await tap(page.driver.button('New shop'));
    page.driver.dialog('New shop').mustExist();
    page.driver.field('Title').edit('Fish stall');
    await tap(page.driver.button('Create shop'));
    page.driver.dialog('New behavior').mustExist();
    expect(page.driver.field('Name').value, 'Harbor trade');
    await tap(page.driver.button('Create behavior'));
    final String made = ids(DocumentKind.behavior).firstWhere((String id) => id.endsWith('harbor-trade'));
    expect('${page.json(DocumentKind.behavior, made)}', contains('fish-stall'));
  });

  test('should name the undo step without the color codes of a title', () async {
    await open(at: '/new/shop');
    page.driver.field('Title').edit('&3Fish stall');
    await tap(page.driver.button('Create shop'));
    page.driver.button('Undo: Create Fish stall').mustExist();
  });

  test('should ask a chest shop for its owner and its chest', () async {
    await open(at: '/new/shop');
    page.driver.field('Title').edit('Fish stall');
    await choose('new-start-from', RegExp('^${ShopTemplate.chest.label}'));
    for (final String id in <String>['new-owner', 'new-shop-kind', 'new-world', 'new-chest']) {
      page.driver.byId(id).mustExist();
    }
    await tap(page.driver.button('Create shop'));
    page.driver.dialog('New shop').mustExist();
    expect(page.driver.text(RegExp('owner', caseSensitive: false)).exists, isTrue);
    page.driver.mustBeSound();
  });

  test('should show the command of a recording, which is made in game', () async {
    await open(at: '/new');
    await tap(page.driver.dialog().button(RegExp('^Recording')));
    page.driver.field('Name').edit('Market loop');
    await page.settle();
    page.driver.text('/animus record start market-loop').mustExist();
    await tap(page.driver.dialog().button(RegExp('Copy')));
    expect(page.driver.window.clipboard, '/animus record start market-loop');
    page.driver.byId('new-create').mustBeGone();
  });

  test('should start a route where the paired player stands', () async {
    final LivePage live = await LivePage.open();
    page = live.page;
    live.server.adminPosition = <String, Object?>{'online': true, 'world': 'world', 'x': 12.7, 'y': 64.0, 'z': -8.2, 'yaw': 0, 'pitch': 0};
    await page.go('/new/route');
    expect(page.driver.byId('new-start').exists, isTrue);
    await tap(page.driver.button('Create route'));
    final String made = ids(DocumentKind.route).single;
    expect('${page.json(DocumentKind.route, made)}', contains('x: 12'));
  });

  test('should fit a phone', () async {
    await open(at: '/new', width: 390);
    page.driver.mustBeSound();
    await tap(page.driver.dialog().button(RegExp('^NPC')));
    page.driver.mustBeSound();
    page.driver.button('Create NPC').mustExist();
  });
}
