import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart' show RouteHistory;
import 'package:mcp_link/mcp_link.dart' show LinkHost;

import '../services/server/server_profiles.dart' show KeyValueStore;
import '../services/server/transport.dart' show TransportOpener;
import '../services/terrain/terrain_client.dart' show TerrainCache;
import '../state/workspace_coordination.dart';
import '../state/workspace_records.dart';
import 'app_files.dart';
import 'page_pictures.dart';
import 'pixels.dart';

/// What only the page around the editor can do.
abstract class EditorHost {
  AppFiles get files;

  /// The address of the page, behind the `#` in every build.
  RouteHistory get history;

  /// Where the page itself came from: `https://animus.volmitsoftware.com`, or
  /// a `file:` address for a page opened from disk.
  Uri get origin;

  /// "Chrome on macOS", the name offered when pairing.
  String get browserName;

  /// Kept between visits and shared by the tabs, under `animus.*` keys.
  KeyValueStore get settings;

  /// Kept until the tab closes.
  KeyValueStore get visit;

  /// Null when the browser keeps nothing for this page.
  WorkspaceRecords? get records;

  WorkspaceEvents get events;
  WorkspaceLocks get locks;

  /// Opens the direct and the relay path to a server.
  TransportOpener get transports;

  TerrainCache get terrain;
  PageState get page;

  /// The way to the program that an MCP client starts on this computer.
  LinkHost get link;
  PagePictures get pictures;

  /// Null when [bytes] are no picture.
  Future<Pixels?> decodeImage(Uint8List bytes);

  /// [picture] as a PNG.
  Future<Uint8List> encodeImage(Pixels picture);

  /// The picture of a skin at [address] of another site, or what that site
  /// knows of one. Throws `SkinTextureRefused` when it answers with an error.
  Future<Uint8List> fetchSkin(Uri address);

  /// Asks the browser to keep the storage of this page under pressure.
  Future<bool> keepData();

  void showTitle(String title);

  /// Closing or reloading the page asks first while [hasPendingWork].
  void guardLeaving(bool Function() hasPendingWork);
}

/// Values of the window that change while the page is open.
abstract class PageState {
  /// Whether the system asks for dark colors.
  bool get dark;

  bool get hidden;

  /// Whether the page is in front and takes the keys.
  bool get focused;
  bool get reducedMotion;

  Stream<void> get changes;

  /// Back from sleep, online again, or shown again.
  Stream<void> get wakes;

  /// The page closes now. Only what is sent before the listener returns still
  /// goes out.
  Stream<void> get leaves;
}
