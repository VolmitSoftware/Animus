import 'package:animus_editor/logic/page/reminders.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:test/test.dart';

import 'support/demo_editor.dart';
import 'support/live_page.dart';
import 'support/page.dart';

const String guard = '/npc/town%2Fguard';

void main() {
  late LivePage live;
  TestPage page() => live.page;

  tearDown(() => live.close());

  Future<void> rename(String name) async {
    page().driver.field('Name').edit(name);
    await page().settle();
  }

  test('should show the files of the server and that it is online', () async {
    live = await LivePage.open(at: guard);
    page().driver.heading('Guard').mustExist();
    page().driver.role('contentinfo').button(RegExp('Online')).mustExist();
    expect(page().driver.role('banner').button('Apply').isDisabled, isTrue, reason: 'nothing waits, and the bar keeps its place');
    page().driver.mustBeSound();
  });

  test('should offer Apply with the first change, count it at the Server tab and write it', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await rename('Watchman');
    page().driver.tab(RegExp('^Server')).mustExist();
    expect(page().driver.tab(RegExp('^Server')).name, contains('1'));
    page().driver.role('banner').button(RegExp('^Apply')).tap();
    await page().settle();
    expect((live.server.documents['npc:town/guard']!['source']! as Map<String, Object?>)['name'], 'Watchman');
    expect(page().driver.role('banner').button('Apply').isDisabled, isTrue);
    page().driver.role('contentinfo').text(RegExp('Applied')).mustExist();
  });

  test('should apply with the key that saves', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await rename('Watchman');
    page().driver.role('banner').button(RegExp('^Apply')).focus();
    page().driver.press('Mod+s');
    await page().settle();
    expect(page().driver.focused.exists, isTrue, reason: 'the button that had the focus rests now');
    expect((live.server.documents['npc:town/guard']!['source']! as Map<String, Object?>)['name'], 'Watchman');
  });

  test('should say a while after the server went away that it is not reachable, and hold Apply', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await rename('Watchman');
    live.network.down.addAll(ConnectionPath.values);
    await live.network.serverLeaves();
    await page().settle();
    page().driver.text(RegExp('is not reachable')).mustBeGone();
    await page().settle(offlineGrace + const Duration(seconds: 1));
    page().driver.text(RegExp('^Town is not reachable')).mustExist();
    page().driver.button('Try now').mustExist();
    expect(page().editor.actions.applyRests, isNotNull);
    page().driver.press('Mod+s');
    await page().settle();
    page().driver.text('Not connected. The change waits here').mustExist();
    live.network.down.clear();
    live.network.serverReturns();
    page().driver.button('Try now').tap();
    await page().settle(const Duration(seconds: 2));
    page().driver.text(RegExp('is not reachable')).mustBeGone();
    page().driver.mustBeSound();
  });

  test('should say after Disconnect that the server is disconnected, and connect from there', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await page().editor.hub.disconnect(page().editor.session!.connection.profile.id);
    await page().settle(offlineGrace + const Duration(seconds: 1));
    page().driver.text('Town is disconnected.').mustExist();
    page().driver.text(RegExp('is not reachable')).mustBeGone();
    page().driver.button('Connect').tap();
    await page().settle(const Duration(seconds: 2));
    page().driver.text('Town is disconnected.').mustBeGone();
    expect(page().editor.session!.connection.status.online, isTrue);
  });

  test('should name a file that changed here and on the server, and lead to both versions', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await rename('Watchman');
    live.server.put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Sentinel'));
    page().driver.press('Mod+s');
    await page().settle();
    page().driver.text('Not applied. Watchman changed on the server too').mustExist();
    expect((live.server.documents['npc:town/guard']!['source']! as Map<String, Object?>)['name'], 'Sentinel');
    page().driver.button('Compare').first.tap();
    await page().settle();
    expect(page().editor.comparing, 'npc:town/guard');
    page().driver.text(RegExp('changed on the server too')).mustBeGone();
    await page().back();
    page().driver.heading('Watchman').mustExist();
    page().driver.text(RegExp('changed on the server too')).mustExist();
  });

  test('should keep Compare over a reload and lead back from it', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    await rename('Watchman');
    await page().go('/sync?compare=npc%3Atown%2Fguard');
    page().driver.heading('Compare Watchman').mustExist();
    page().driver.role('main').button(RegExp('^Back')).tap();
    await page().settle();
    page().driver.heading('Watchman').mustExist();
    expect(page().address, guard);
  });

  test('should ask to pair again when the server took the pairing back', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    live.network.handler = (ApiRequest request) => const ApiResponse(401, <String, Object?>{'error': <String, Object?>{'code': 'token-revoked', 'message': 'revoked'}});
    await rename('Watchman');
    page().driver.press('Mod+s');
    await page().settle(const Duration(seconds: 2));
    page().driver.text(RegExp('^The pairing with Town ended')).mustExist();
    page().driver.button('Pair again').tap();
    await page().settle();
    expect(page().host.history.location.toString(), startsWith('/pair'));
  });

  test('should light the row of a file and the value in it that somebody else has just changed, once', () async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    page().editor.actions.showList(DocumentKind.hologram);
    await page().settle();
    void hear(DocumentKind kind, String id, Map<String, Object?> source) {
      live.server.put(kind, id, source);
      live.network.lastStream.emit(<String, Object?>{
        'type': 'catalog',
        'documents': <Object?>[live.server.version(live.server.documents['${kind.wireName}:$id']!)],
      });
    }

    const List<String> rows = <String>['hologram:town:sign-row', r'at-$.name', r'at-$.type'];
    List<String> lit() => <String>[for (final String id in rows) if (page().driver.byId(id).isAnimated) id];

    expect(lit(), isEmpty);
    hear(DocumentKind.hologram, 'town:sign', <String, Object?>{'schemaVersion': 1, 'id': 'town:sign', 'lines': <Object?>[<String, Object?>{'text': 'Closed'}]});
    await page().settle();
    expect(lit(), <String>['hologram:town:sign-row']);
    await page().settle(const Duration(seconds: 1));
    expect(lit(), isEmpty);
    hear(DocumentKind.npc, 'town/guard', npcJson('guard', 'Sentinel', x: 2.5));
    await page().settle();
    expect(lit(), <String>[r'at-$.name'], reason: 'the other values are as they were');
    await page().settle(const Duration(seconds: 1));
    await rename('Watchman');
    expect(lit(), isEmpty, reason: 'typed here');
    page().driver.mustBeSound();
  });
}
