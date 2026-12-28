import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/host/page_pictures.dart';
import 'package:animus_editor/mcp/surface.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../../../mcp_link/tool/build.dart';
import '../support/fake_transport.dart' show profile, token;
import '../support/live_page.dart';
import '../support/page.dart';
import '../support/test_link.dart';
import '../support/test_pictures.dart';

const String _mark = 'Agent access (MCP)';

/// Every call that only reads, with each kind that it can be asked for.
List<(String, Json)> get _reads => <(String, Json)>[
      for (final McpTool tool in animusSurface.tools)
        if (!tool.edits && tool.arguments.values.every((Arg each) => !each.needed)) (tool.name, const <String, Object?>{}),
      for (final String kind in catalogKinds) ('catalog', <String, Object?>{'kind': kind}),
      for (final String tool in <String>['read', 'references', 'validate', 'render']) (tool, const <String, Object?>{'path': 'npcs/town/guard.json'}),
      ('search', const <String, Object?>{'query': 'town'}),
      ('schema', const <String, Object?>{'kind': 'npc'}),
    ];

void main() {
  test('should be off after the start', () async {
    final TestPage page = await TestPage.open();
    expect(page.editor.mcp.link.access, Access.off);
    expect(page.host.link.sockets, isEmpty);
    expect(page.host.link.key, isNull);
    await page.close();
  });

  test('should show no key, token or address in an answer, and send nothing', () async {
    final LivePage live = await LivePage.open();
    final TestPage page = live.page;
    page.host.pictures.onPage = PagePicture(TestPictures.png, 640, 360);
    await page.allow(Access.edit);
    final int applied = live.server.applied;
    final List<String> secrets = <String>[token.token, token.token.split('.').last, profile.fingerprint, profile.serverKey, '127.0.0.1', page.host.link.key!];
    final List<Json> answers = <Json>[for (final (String tool, Json arguments) in _reads) await page.call(tool, arguments)];
    answers.add(await page.change('npcs/town/guard.json', 'replace', '/name', value: 'Night guard'));
    answers.add(await page.call('project'));
    for (final Json each in answers) {
      final String text = jsonEncode(each);
      for (final String secret in secrets) {
        expect(text, isNot(contains(secret)));
      }
    }
    expect((answers.last['server']! as Json)['waitsForApply'], 1);
    expect(live.server.applied, applied);
    expect((live.server.documents['npc:town/guard']!['source']! as Json)['name'], 'Guard');
    await live.close();
  });

  test('should end with another workspace and forget the steps', () async {
    final TestPage page = await TestPage.open();
    await page.allow(Access.edit);
    final Json changed = await page.change('npcs/examples/greeter.json', 'replace', '/name', value: 'Host');
    final TestSocket socket = page.host.link.sockets.last;
    page.driver.run(() => unawaited(page.editor.store.createWorkspace('Other')));
    await page.settle();
    expect(page.editor.mcp.link.access, Access.off);
    expect(socket.closed, isTrue);

    await page.allow(Access.edit);
    expect(await page.refusal('undo', <String, Object?>{'revision': changed['revision']}), 'Stale revision. Read the project again.');
    expect(await page.refusal('undo', <String, Object?>{'revision': await page.revision()}), 'No matching edit for this revision.');
    await page.close();
  });

  test('should stay through edits and news of the server', () async {
    final LivePage live = await LivePage.open();
    await live.page.allow(Access.read);
    live.server.put(DocumentKind.npc, 'town/smith', npcJson('smith', 'Smith'));
    live.page.driver.run(() => live.network.lastStream.emit(<String, Object?>{
          'type': 'catalog',
          'documents': <Object?>[live.server.version(live.server.documents['npc:town/smith']!)],
        }));
    await live.page.settle();
    expect(live.page.editor.store.libraryEntry(DocumentKind.npc, 'town/smith'), isNotNull);
    expect(live.page.editor.mcp.link.access, Access.read);
    await live.close();
  });

  test('should have no mark without a workspace', () async {
    final TestPage page = await TestPage.open(address: '/');
    expect(page.driver.button(_mark).exists, isFalse);
    await page.close();
  });

  for (final double width in <double>[1600, 390]) {
    test('should open the panel at $width', () async {
      final TestPage page = await TestPage.open(width: width);
      page.driver.button(_mark).tap();
      await page.settle();
      expect(page.driver.text('Edit draft').exists, isTrue);
      page.driver.text('Read only').tap();
      await page.settle();
      expect(page.editor.mcp.link.access, Access.read);
      expect(page.driver.text('Waiting for animus-mcp.mjs').exists, isTrue);
      await page.close();
    });
  }

  test('should save the program with the key and copy the command', () async {
    final TestPage page = await TestPage.open();
    page.host.files.files['animus-mcp.mjs'] = programOf(animusSurface);
    page.driver.button(_mark).tap();
    await page.settle();
    page.driver.button('Download animus-mcp.mjs').tap();
    await page.settle();
    expect(page.driver.desk.saved.single.name, 'animus-mcp.mjs');
    final String program = utf8.decode(await page.driver.desk.saved.single.bytes());
    expect(program, allOf(contains(page.host.link.key!), contains('https://animus.test')));
    page.driver.button('Copy command').tap();
    await page.settle();
    expect(page.driver.window.clipboard, 'node ~/Downloads/animus-mcp.mjs');
    await page.close();
  });

  test('should say when the program does not load', () async {
    final TestPage page = await TestPage.open();
    page.driver.button(_mark).tap();
    await page.settle();
    page.driver.button('Download animus-mcp.mjs').tap();
    await page.settle();
    expect(page.driver.desk.saved, isEmpty);
    expect(page.driver.text('animus-mcp.mjs did not download').exists, isTrue);
    await page.close();
  });
}
