import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:animus_editor/host/app_files.dart';
import 'package:animus_editor/host/editor_host.dart';
import 'package:animus_editor/host/page_pictures.dart';
import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/logic/page/pair_text.dart' as pair_text;
import 'package:animus_editor/services/server/server_profiles.dart' show KeyValueStore;
import 'package:animus_editor/services/server/transport.dart' show TransportOpener;
import 'package:animus_editor/services/skin_textures.dart' show SkinTextureRefused;
import 'package:animus_editor/services/terrain/terrain_client.dart' show TerrainCache;
import 'package:animus_editor/state/workspace_coordination.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui/arcane_ui.dart' show RouteHistory;
import 'package:mcp_link/mcp_link.dart' show LinkHost;
import 'package:mcp_link/web.dart';
import 'package:web/web.dart' as web;

import 'app_files.dart';
import 'browser_pictures.dart';
import 'browser_storage.dart';
import 'browser_transports.dart';
import 'image_decoding.dart' as image_decoding;
import 'indexed_db_workspace_records.dart';
import 'page_history.dart';
import 'page_state.dart';
import 'stage/stage_canvas.dart';
import 'tabs.dart';
import 'terrain_cache.dart';

/// The page around the editor in a browser.
final class BrowserHost implements EditorHost {
  BrowserHost._(this.records) {
    web.window.addEventListener('beforeunload', ((web.Event event) => _leaving(event)).toJS);
  }

  /// Opens the storage of this browser first; without it [records] is null.
  static Future<BrowserHost> open() async => BrowserHost._(await IndexedDbWorkspaceRecords.open());

  @override
  final WorkspaceRecords? records;

  @override
  final AppFiles files = const BrowserFiles();

  @override
  final RouteHistory history = const PageHistory();

  @override
  final KeyValueStore settings = BrowserKeyValueStore.local();

  @override
  final KeyValueStore visit = BrowserKeyValueStore.session();

  @override
  final WorkspaceEvents events = BrowserWorkspaceEvents.open();

  @override
  final WorkspaceLocks locks = BrowserWorkspaceLocks.open();

  @override
  final TerrainCache terrain = IndexedDbTerrainCache();

  @override
  final PageState page = BrowserPageState();

  @override
  final LinkHost link = BrowserLink('animus');

  final StageCanvas stages = StageCanvas();

  @override
  late final PagePictures pictures = BrowserPictures(stages);

  bool Function() _hasPendingWork = () => false;
  Future<bool>? _kept;

  @override
  Uri get origin => Uri.parse(BrowserFiles.fromDisk ? web.window.location.href : web.window.location.origin).removeFragment();

  @override
  String get browserName => pair_text.browserName(web.window.navigator.userAgent);

  @override
  TransportOpener get transports => openBrowserTransport;

  @override
  Future<Pixels?> decodeImage(Uint8List bytes) => image_decoding.decodeImage(bytes);

  @override
  Future<Uint8List> encodeImage(Pixels picture) => image_decoding.encodeImage(picture);

  @override
  Future<Uint8List> fetchSkin(Uri address) async {
    final web.Response response = await web.window.fetch(address.toString().toJS).toDart;
    if (!response.ok) throw SkinTextureRefused(response.status);
    return (await response.arrayBuffer().toDart).toDart.asUint8List();
  }

  @override
  Future<bool> keepData() => _kept ??= _persist();

  static Future<bool> _persist() async {
    try {
      return (await web.window.navigator.storage.persist().toDart).toDart;
    } on Object {
      return false;
    }
  }

  @override
  void showTitle(String title) {
    if (web.document.title != title) web.document.title = title;
  }

  @override
  void guardLeaving(bool Function() hasPendingWork) => _hasPendingWork = hasPendingWork;

  void _leaving(web.Event event) {
    if (!_hasPendingWork()) return;
    event.preventDefault();
    // Older browsers ask only when returnValue is set.
    (event as JSObject)['returnValue'] = ''.toJS;
  }
}
