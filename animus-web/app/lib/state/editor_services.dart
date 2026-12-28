import 'dart:async';

import '../host/editor_host.dart';
import '../logic/shared_schemas.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart';
import '../services/model_pack.dart';
import '../services/server/page_activity.dart';
import '../services/server/server_connection.dart';
import '../services/server/server_profiles.dart';
import '../services/skin_images.dart';
import '../services/terrain/terrain_link.dart';
import 'editor_store.dart';
import 'live_session.dart';
import 'server_hub.dart';
import 'session_owner.dart';
import 'workspace_repository.dart';
import 'workspace_route.dart';

/// The stores of one open page, joined with each other and with [host]: the
/// workspace, the paired servers, and the live session, which follows the open
/// workspace. [show] opens what an address names.
final class EditorServices {
  EditorServices(this.host) {
    store.addListener(_storeChanged);
    hub.addListener(_storeChanged);
    _page = host.page.changes.listen((void _) => PageActivity.hidden = host.page.hidden);
    _wakes = host.page.wakes.listen((void _) => hub.wake());
    PageActivity.hidden = host.page.hidden;
    host.guardLeaving(() => store.hasPendingWork);
    unawaited(hub.endLeft());
  }

  final EditorHost host;

  late final EditorStore store = EditorStore(
    repository: host.records == null ? MemoryWorkspaceRepository() : WorkspaceRepository(host.records!),
    schemas: SharedSchemas.embedded,
    events: host.events,
    locks: host.locks,
    persistent: host.records != null,
    onWorkspaceCreated: () => unawaited(_keepData()),
  );

  /// False once the browser refused to keep the data of this page when its
  /// space runs out.
  bool keptForGood = true;

  Future<void> _keepData() async {
    final bool kept = await host.keepData();
    if (kept == keptForGood) return;
    keptForGood = kept;
    _changed();
  }

  late final ServerHub hub = ServerHub(
    profiles: ServerProfileStore(local: host.settings, session: host.visit),
    open: host.transports,
    schemas: SharedSchemas.embedded,
    pageOrigin: host.origin.toString(),
  );

  late final SkinImages skins = SkinImages(host);
  late final ModelPack models = ModelPack(host.files, host.decodeImage);

  late final StreamSubscription<void> _page;
  late final StreamSubscription<void> _wakes;
  final List<void Function()> _listeners = <void Function()>[];
  final StreamController<LiveNotice> _notices = StreamController<LiveNotice>.broadcast(sync: true);
  final StreamController<void> _gone = StreamController<void>.broadcast(sync: true);
  LiveSession? _session;
  EditorRoute _route = const HomeRoute();

  /// Live editing of the open workspace, when it belongs to a paired server.
  LiveSession? get session => _session;

  /// What the sessions report, across changes of the workspace.
  Stream<LiveNotice> get notices => _notices.stream;

  /// Another tab deleted the open workspace: its address leads nowhere now.
  Stream<void> get workspaceGone => _gone.stream;

  /// [listener] runs when the store, the servers or the session change.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void _storeChanged() {
    if (store.takeWorkspaceGone()) _gone.add(null);
    _followWorkspace();
    _changed();
  }

  /// Keeps one live session for the open workspace while its server is paired.
  void _followWorkspace() {
    final ServerBinding? binding = store.workspace?.server;
    final String? serverId = binding != null && hub.server(binding.serverId) != null ? binding.serverId : null;
    if (_session?.serverId == serverId) return;
    final LiveSession? previous = _session;
    // Cleared before it ends: ending notifies listeners, which land here again.
    _session = null;
    unawaited(previous?.dispose());
    if (serverId == null) {
      TerrainLink.detach();
      return;
    }
    final ServerConnection connection = hub.connection(serverId);
    final LiveSession session = LiveSession(store: store, connection: connection, serverId: serverId, owner: StoreOwner(store));
    TerrainLink.attach(serverId, connection, cache: host.terrain, elsewhere: () => session.waiting);
    session.addListener(_changed);
    session.notices.listen(_notices.add);
    // Set before start: starting notifies listeners, which land here again.
    _session = session;
    session.start();
    _loadRouted();
  }

  /// A server document opened by its address is read when it is not here yet.
  void _loadRouted() {
    if (_route case DocumentRoute(:final DocumentKind kind, :final String documentId)) {
      unawaited(_session?.ensureLoaded(<DocumentRef>[DocumentRef(kind, documentId)]));
    }
  }

  /// Opens the workspace that [route] names and loads its file, or closes the
  /// open one when it names none.
  Future<void> show(EditorRoute route) async {
    _route = route;
    final String? workspaceId = route.workspaceIdOrNull;
    if (workspaceId == null) {
      await store.closeWorkspace();
      await store.refreshWorkspaces();
      return;
    }
    // A paired server's workspace is made the first time its address opens.
    final ServerProfile? server = hub.serverOfWorkspace(workspaceId);
    if (server != null && store.workspace?.id != workspaceId) {
      await store.openServerWorkspace(workspaceId, server.name, hub.bindingFor(server));
    } else {
      await store.openWorkspace(workspaceId);
    }
    _loadRouted();
  }

  Future<void> dispose() async {
    store.removeListener(_storeChanged);
    hub.removeListener(_storeChanged);
    await _page.cancel();
    await _wakes.cancel();
    TerrainLink.detach();
    await _session?.dispose();
    _session = null;
    await _notices.close();
    await _gone.close();
  }
}
