import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/host/app_files.dart';
import 'package:animus_editor/host/editor_host.dart';
import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:animus_editor/services/skin_textures.dart' show SkinTextureRefused;
import 'package:animus_editor/state/workspace_coordination.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:arcane_ui/arcane_ui.dart' show MemoryHistory;
import 'package:image/image.dart' as image;

import 'memory_terrain_cache.dart';
import 'test_link.dart';
import 'test_pictures.dart';

/// The folder of the page with its names, skins and models of the game.
const String siteFolder = '../web/web';

/// The files of the page from a map: text, JSON values or bytes by path.
class MemoryFiles extends AppFiles {
  MemoryFiles([Map<String, Object> files = const <String, Object>{}, this.folder]) : files = <String, Object>{...files};

  final Map<String, Object> files;

  /// Where files that the map does not have are read from, such as
  /// [siteFolder] for those of the page itself.
  final String? folder;

  /// True while nothing arrives, as without a connection.
  bool offline = false;

  /// Every path that was asked for, in order.
  final List<String> asked = <String>[];

  @override
  Future<Uint8List> read(String path) async {
    asked.add(path);
    if (offline) throw AppFileFailure(path, missing: false);
    final File? stored = folder == null ? null : File('$folder/$path');
    return switch (files[path]) {
      null when stored != null && stored.existsSync() => stored.readAsBytesSync(),
      null => throw AppFileFailure(path, missing: true),
      final Uint8List bytes => bytes,
      final String text => utf8.encode(text),
      final Object value => utf8.encode(jsonEncode(value)),
    };
  }
}

class MemoryPageState implements PageState {
  bool _dark = true, _hidden = false, _focused = true, _online = true, _reducedMotion = false;
  final StreamController<void> _changes = StreamController<void>.broadcast(sync: true);
  final StreamController<void> _wakes = StreamController<void>.broadcast(sync: true);
  final StreamController<void> _leaves = StreamController<void>.broadcast(sync: true);

  /// Changes what the window reports; only values that are given move.
  void report({bool? dark, bool? hidden, bool? focused, bool? online, bool? reducedMotion}) {
    final bool woke = (hidden == false && _hidden) || (online == true && !_online);
    _dark = dark ?? _dark;
    _hidden = hidden ?? _hidden;
    _focused = focused ?? _focused;
    _online = online ?? _online;
    _reducedMotion = reducedMotion ?? _reducedMotion;
    _changes.add(null);
    if (woke) _wakes.add(null);
  }

  /// The person closes the page.
  void leave() => _leaves.add(null);

  @override
  bool get dark => _dark;

  @override
  bool get hidden => _hidden;

  @override
  bool get focused => _focused;

  @override
  bool get reducedMotion => _reducedMotion;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<void> get wakes => _wakes.stream;

  @override
  Stream<void> get leaves => _leaves.stream;
}

/// The page around the editor without a browser. Files are picked, dropped
/// and saved through the `PageDriver`.
class MemoryHost implements EditorHost {
  MemoryHost({
    String address = '/',
    Map<String, Object> files = const <String, Object>{},
    String? folder,
    WorkspaceRecords? records,
    bool storage = true,
    WorkspaceEvents? events,
    WorkspaceLocks? locks,
    TransportOpener? transports,
    Uri? origin,
  })  : records = storage ? records ?? MemoryWorkspaceRecords() : null,
        files = MemoryFiles(files, folder),
        history = MemoryHistory(Uri.parse(address)),
        events = events ?? const SilentWorkspaceEvents(),
        locks = locks ?? const UnsharedWorkspaceLocks(),
        transports = transports ?? _unreachable,
        origin = origin ?? Uri.parse('https://animus.example');

  static Future<ServerTransport> _unreachable(ConnectionPath path, String url, String fingerprint) async => throw TransportFailure(path, 'unreachable');

  @override
  final MemoryFiles files;

  @override
  final MemoryHistory history;

  @override
  final Uri origin;

  @override
  String browserName = 'Chrome on macOS';

  @override
  final MemoryKeyValueStore settings = MemoryKeyValueStore();

  @override
  final MemoryKeyValueStore visit = MemoryKeyValueStore();

  /// Null with `storage: false`, as in a private window.
  @override
  final WorkspaceRecords? records;

  @override
  final WorkspaceEvents events;

  @override
  final WorkspaceLocks locks;

  @override
  final TransportOpener transports;

  @override
  final MemoryTerrainCache terrain = MemoryTerrainCache();

  @override
  final MemoryPageState page = MemoryPageState();

  @override
  final TestLink link = TestLink();

  @override
  final TestPictures pictures = TestPictures();

  /// Pictures of other sites by address; an address without one answers 404.
  final Map<Uri, Uint8List> skins = <Uri, Uint8List>{};

  /// Every title shown.
  final List<String> titles = <String>[];
  int keepAsked = 0;

  bool Function() _pending = () => false;

  /// Whether closing the page would ask.
  bool get asksBeforeLeaving => _pending();

  @override
  Future<Pixels?> decodeImage(Uint8List bytes) async {
    final image.Image? decoded = image.decodeImage(bytes)?.convert(numChannels: 4);
    return decoded == null ? null : Pixels(decoded.width, decoded.height, decoded.getBytes(order: image.ChannelOrder.rgba));
  }

  @override
  Future<Uint8List> encodeImage(Pixels picture) async => image.encodePng(image.Image.fromBytes(
        width: picture.width,
        height: picture.height,
        bytes: Uint8List.fromList(picture.rgba).buffer,
        numChannels: 4,
      ));

  @override
  Future<Uint8List> fetchSkin(Uri address) async => skins[address] ?? (throw const SkinTextureRefused(404));

  @override
  Future<bool> keepData() async {
    keepAsked++;
    return true;
  }

  @override
  void showTitle(String title) => titles.add(title);

  @override
  void guardLeaving(bool Function() hasPendingWork) => _pending = hasPendingWork;
}
