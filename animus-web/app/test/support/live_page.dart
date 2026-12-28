import 'package:animus_editor/frame/file/editors.dart';
import 'package:animus_editor/frame/file/file_editor.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';

import '../live_session_test.dart' show MiniServer;
import 'fake_transport.dart';
import 'memory_host.dart';
import 'page.dart';

/// The whole editor paired with a small server in memory: change
/// [server] to answer something else, [network] to take a path away.
final class LivePage {
  LivePage._(this.page, this.server, this.network);

  final TestPage page;
  final MiniServer server;
  final FakeNetwork network;

  /// Opens the workspace of the server at [at]. [fill] puts its files there;
  /// without it there are two NPCs, Guard and Baker, and a hologram. The
  /// server says that it has [features].
  static Future<LivePage> open({
    String at = '',
    void Function(MiniServer server)? fill,
    ServerProfile withProfile = profile,
    ServerToken? withToken,
    double width = 1440,
    double height = 900,
    bool advanced = false,
    FileEditor Function(DocumentKind kind) editorOf = editors,
    SlotRegistry<Widget>? slots,
    Map<String, Object?>? features,
  }) async {
    final MiniServer server = MiniServer();
    (fill ?? _town)(server);
    final FakeHandler answers = serverHandler(rest: (ApiRequest request) => server.handle(request));
    final FakeNetwork network = FakeNetwork(features == null ? answers : (ApiRequest request) => request.path == '/v1/capabilities' ? ApiResponse(200, <String, Object?>{'features': features}) : answers(request));
    final TestPage page = await TestPage.open(
      at: at,
      workspace: 'server-${profile.id}',
      width: width,
      height: height,
      advanced: advanced,
      editorOf: editorOf,
      slots: slots,
      hostOf: (String address, WorkspaceRecords records) {
        final MemoryHost host = MemoryHost(
          address: address,
          records: records,
          folder: siteFolder,
          transports: (ConnectionPath path, String url, String fingerprint) => network.open(path, url),
        );
        ServerProfileStore(local: host.settings, session: host.visit)
          ..save(<ServerProfile>[withProfile])
          ..saveToken(withProfile, withToken ?? token);
        return host;
      },
    );
    await page.driver.until(() => page.editor.session?.catalogLoaded ?? false);
    await page.settle();
    return LivePage._(page, server, network);
  }

  static void _town(MiniServer server) => server
    ..put(DocumentKind.npc, 'town/guard', npcJson('guard', 'Guard', x: 2.5))
    ..put(DocumentKind.npc, 'town/baker', npcJson('baker', 'Baker', x: 6.5))
    ..put(DocumentKind.hologram, 'town:sign', <String, Object?>{'schemaVersion': 1, 'id': 'town:sign', 'lines': <Object?>[<String, Object?>{'text': 'Welcome'}]});

  Future<void> close() => page.close();
}

/// A sound NPC of the group `town`, as a server stores it.
Map<String, Object?> npcJson(String id, String name, {double x = 0.5}) => <String, Object?>{
      'schemaVersion': 2,
      'uuid': '00000000-0000-4000-8000-${id.hashCode.toRadixString(16).padLeft(12, '0')}',
      'id': id,
      'group': 'town',
      'name': name,
      'type': 'minecraft:player',
      'spawned': true,
      'position': <String, Object?>{'world': 'world', 'x': x, 'y': 64, 'z': 0.5, 'yaw': 0, 'pitch': 0},
    };
