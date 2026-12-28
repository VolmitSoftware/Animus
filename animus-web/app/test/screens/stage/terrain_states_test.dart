import 'package:animus_editor/logic/gui/gui_json.dart' show asMap;
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/fake_transport.dart';
import '../../support/memory_host.dart';
import '../../support/page.dart';
import '../../support/small_pack.dart';
import '../../support/terrain_server.dart';
import 'stage_page.dart';

const String _walker = 'Preview of Walker';

void main() {
  late DrawnStages drawn;
  late TerrainServer server;

  setUp(() => drawn = DrawnStages());

  tearDown(() => server.detach());

  /// Opens the walker, and then its server is there.
  Future<TestPage> open({double width = 1440, bool advanced = false, List<String> scopes = const <String>['read', 'terrain'], void Function(TerrainServer server)? before}) async {
    final Map<String, Object> pack = await smallPack();
    final TestPage page = await TestPage.open(
      files: townOf('terrain_view'),
      at: '/npc/town%2Fwalker',
      width: width,
      advanced: advanced,
      slots: drawn.slots,
      hostOf: (String address, WorkspaceRecords records) => MemoryHost(address: address, records: records, folder: siteFolder, files: pack),
    );
    if (width < 760) {
      page.driver.tab('Preview').tap();
      await page.settle();
    }
    server = await TerrainServer.attach(scopes: scopes, before: before);
    await page.settle();
    return page;
  }

  bool grass() => drawn.stage(_walker).land == null;

  for (final (String name, double width, bool advanced) in pages) {
    test('The ground of the server takes the place of the grass, at $name', () async {
      final TestPage page = await open(width: width, advanced: advanced);
      await page.driver.until(() => !grass());
      await page.openMenu('More for the view');
      page.driver.mustBeSound();
      await page.pick('Terrain');
      expect(grass(), isTrue);
      await page.close();
    });
  }

  test('A wider distance asks for more ground', () async {
    final TestPage page = await open();
    await page.driver.until(() => !grass());
    await page.settle();
    final int asked = server.asked('/v1/terrain/blocks');
    await page.openMenu('More for the view');
    await page.pick('Radius');
    await page.pick('24 blocks');
    await page.driver.until(() => server.asked('/v1/terrain/blocks') > asked);
    page.driver.text('Terrain did not load').mustBeGone();
    await page.close();
  });

  test('Ground that the server has not loaded says what helps', () async {
    final TestPage page = await open(before: (TerrainServer server) {
      final FakeHandler known = server.network.handler;
      server.network.handler = (ApiRequest request) async {
        final ApiResponse answer = await known(request);
        return request.path.startsWith('/v1/terrain/blocks') ? ApiResponse(200, <String, Object?>{...asMap(answer.body), 'status': 'unloaded'}) : answer;
      };
    });
    await page.driver.until(() => page.driver.text('Stand near this NPC in game to load its terrain.').exists);
    expect(grass(), isTrue, reason: 'nothing of the server is under the figure');
    page.driver.mustBeSound();
    await page.close();
  });

  test('The figure stands where the server has the NPC now', () async {
    final TestPage page = await open(before: (TerrainServer server) => server.position = <String, Object?>{'active': true, 'world': 'world', 'x': 4.5, 'y': 66, 'z': 0.5});
    // The server is asked only while somebody can see the figure.
    page.driver.place('npc-preview', const BoxArea(5000, 100, 340, 600));
    await page.settle(const Duration(seconds: 4));
    expect(server.asked('/v1/terrain/position'), 0);
    page.driver.place('npc-preview', const BoxArea(1100, 100, 340, 600));
    await page.settle();
    expect(server.asked('/v1/terrain/position'), 1);
    expect(page.driver.role('note').name, contains('Now at 4, 66, 0 in world.'));
    await page.close();
  });

  test('A pairing without terrain names what is missing', () async {
    final TestPage page = await open(scopes: const <String>['read']);
    page.driver.text('Terrain needs a new pairing').mustExist();
    page.driver.mustBeSound();
    await page.close();
  });
}
