import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/gui/chest_window.dart';
import 'package:animus_editor/parts/gui/hud_view.dart';
import 'package:animus_editor/parts/gui/trading_window.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> open(String at, {double width = 1440, double height = 900, Map<String, Object?> more = const <String, Object?>{}}) async =>
      page = await TestPage.open(at: at, files: townFiles(more), advanced: true, width: width, height: height);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> slot(int number, {String window = 'chest-window'}) async {
    page.driver.byId('$window-${number - 1}').tap();
    await page.settle();
  }

  JsonMap window(List<Object?> actions) => <String, Object?>{
    'schemaVersion': 1,
    'revision': 1,
    'title': 'Desk',
    'resolution': '9x1',
    'slots': <String, Object?>{
      '0': <String, Object?>{
        'type': 'button',
        'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:bell', 'name': 'Ring'},
        'actions': actions,
      },
    },
  };

  group('a chest GUI that is played', () {
    test('should run what a press does and pick no slot', () async {
      await open('/inventory/town%3Aboard');
      await tap('Play');
      page.driver.field('Paint').mustBeGone();
      page.driver.button('Add key').mustBeGone();
      await slot(32);
      page.driver.text('Hello, Steve.').mustExist();
      expect(page.json(DocumentKind.inventory, 'town:board'), isA<JsonMap>().having((JsonMap json) => json['revision'], 'revision', 3));
      page.driver.mustBeSound();
    });

    test('should open the shop that a press opens, and begin anew with Again', () async {
      await open('/inventory/town%3Aboard');
      await tap('Play');
      await slot(1);
      page.driver.role('group', RegExp('Market')).mustExist();
      await tap('Again');
      page.driver.role('group', RegExp('Town board')).mustExist();
    });

    test('should show the title over the game once the window is closed', () async {
      await open(
        '/inventory/town%3Adesk',
        more: <String, Object?>{
          'gui/inventories/town/desk.json': window(<Object?>[
            <String, Object?>{'type': 'title', 'title': '&6Welcome'},
            <String, Object?>{'type': 'close'},
          ]),
        },
      );
      await tap('Play');
      await slot(1);
      expect(page.driver.widgets<ChestWindow>(), isEmpty);
      expect(page.driver.widgets<HudView>().single.events(), isNotEmpty);
      expect(page.driver.focused.name, 'Open again');
      page.driver.text('Welcome').mustExist();
      await tap('Open again');
      expect(page.driver.widgets<ChestWindow>(), hasLength(1));
    });

    test('should close with Escape', () async {
      await open('/inventory/town%3Aboard');
      await tap('Play');
      page.driver.byId('chest-window-4').press('Escape');
      await page.settle();
      expect(page.driver.focused.name, 'Open again');
    });

    test('should go back to editing when a setting is asked for', () async {
      await open('/inventory/town%3Aboard');
      await tap('Play');
      page.driver.run(() => page.editor.actions.openAt(DocumentKind.inventory, 'town:board', r'$.title'));
      await page.settle();
      page.driver.field('Paint').mustExist();
    });

    test('should be sound on a phone', () async {
      await open('/inventory/town%3Aboard', width: 390, height: 844);
      await tap('Play');
      page.driver.mustBeSound();
    });
  });

  group('a shop that is played', () {
    test('should take the money and give the goods', () async {
      await open('/shop/town%3Amarket');
      await tap('Play');
      page.driver.text(RegExp('^1,000 money')).mustExist();
      await slot(13, window: 'shop-window');
      await tap(RegExp('Confirm'));
      page.driver.text(RegExp('^749.5 money')).mustExist();
      page.driver.mustBeSound();
    });

    test('should refuse a player who has nothing', () async {
      await open('/shop/town%3Amarket');
      await tap('Show as');
      page.driver.role('menuitemcheckbox', 'Nothing to pay with').tap();
      await page.settle();
      await tap('Play');
      page.driver.text(RegExp('^0 money')).mustExist();
    });

    test('should trade on the trading screen and ask first', () async {
      await open('/shop/town%3Amarket');
      await tap('Play');
      page.driver.field('Shown as').choose('Trading screen');
      await page.settle();
      expect(page.driver.widgets<TradingWindow>(), hasLength(1));
      await tap(RegExp('^price 12 for 4 Bread'));
      await tap(RegExp('^Take 4 Bread'));
      await tap(RegExp('Confirm'));
      page.driver.text(RegExp('^98[0-9]+ money|^99[0-9]+ money')).mustExist();
    });
  });
}
