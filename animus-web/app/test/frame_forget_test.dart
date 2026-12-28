import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/server_hub.dart';
import 'package:test/test.dart';

import 'support/demo_editor.dart';
import 'support/fake_transport.dart' hide settle;
import 'support/live_page.dart';
import 'support/page.dart';

const String guard = '/npc/town%2Fguard';

void main() {
  late LivePage live;
  TestPage page() => live.page;

  tearDown(() => live.close());

  List<(ConnectionPath, ApiRequest)> ended() => live.network.sentTo('/v1/token').where(((ConnectionPath, ApiRequest) each) => each.$2.method == 'DELETE').toList();

  Future<void> forget({bool changed = false}) async {
    live = await LivePage.open(at: guard, editorOf: demoEditors);
    if (changed) {
      page().driver.field('Name').edit('Watchman');
      await page().settle();
    }
    page().driver.button(RegExp('^Town, workspaces')).tap();
    await page().settle();
    page().driver.menuItem('Forget server').tap();
    await page().settle();
  }

  test('should forget a server at once and offer the way back', () async {
    await forget();
    page().driver.dialog().mustBeGone();
    expect(page().editor.hub.servers, isEmpty);
    expect(page().host.history.location.toString(), '/');
    page().driver.text('Forgot Town').mustExist();
    page().driver.button('Undo').mustExist();
    expect(ended(), isEmpty, reason: 'the pairing stands until the way back is gone');
    page().driver.mustBeSound();
  });

  test('should bring back the server, its changes and the open file', () async {
    await forget(changed: true);
    page().driver.text('Forgot Town and 1 change').mustExist();
    page().driver.button('Undo').tap();
    await page().settle(const Duration(seconds: 1));
    expect(page().editor.hub.servers.single.id, profile.id);
    expect(page().address, guard);
    page().driver.field('Name').mustExist();
    expect(page().driver.field('Name').value, 'Watchman');
    page().driver.role('contentinfo').button(RegExp('Online')).mustExist();
    await page().settle(const Duration(seconds: 12));
    expect(ended(), isEmpty);
  });

  test('should end the pairing on the server when the time for Undo is over', () async {
    await forget();
    await page().settle(const Duration(seconds: 10));
    page().driver.text('Forgot Town').mustBeGone();
    expect(ended(), hasLength(1));
    expect(ended().single.$2.headers['Authorization'], 'Bearer ${token.token}');
  });

  test('should end it when the answer is put away or another one takes its place', () async {
    await forget();
    page().driver.button('Dismiss alert').tap();
    await page().settle();
    expect(ended(), hasLength(1));
    await live.close();

    await forget();
    page().driver.run(() => page().editor.toasts.say('Copied Harbor'));
    await page().settle();
    expect(ended(), hasLength(1));
  });

  test('should end it while the page closes', () async {
    await forget();
    page().driver.run(() {
      page().host.page.leave();
      expect(ended(), hasLength(1), reason: 'nothing is sent once the page is gone');
      expect(ended().single.$2.keepalive, isTrue);
    });
    await page().settle();
  });

  test('should end at the next start what could not be ended', () async {
    await forget();
    live.network.down.addAll(ConnectionPath.values);
    page().driver.run(page().host.page.leave);
    await page().settle();
    final ServerHub next = ServerHub(profiles: page().editor.hub.profiles, open: page().editor.hub.open, schemas: page().editor.hub.schemas);
    final int before = ended().length;
    live.network.down.clear();
    await next.endLeft();
    expect(ended().length, before + 1);
    expect(page().editor.hub.profiles.leaving(), isEmpty);
  });
}
