/// The terrain source of the open workspace: a [TerrainClient] over the
/// paired server's connection while it is online and offers `terrain`,
/// else none and the stage and route grid draw without terrain.
library;

import 'dart:async';

import '../../logic/terrain/terrain_access.dart';
import '../server/server_connection.dart';
import 'terrain_client.dart';
import 'terrain_worlds.dart';

abstract final class TerrainLink {
  static ServerConnection? _connection;
  static String? _server;
  static TerrainClient? _client;
  static TerrainCache? _cache;
  static bool _listening = false;
  static StreamSubscription<Object?>? _statuses;
  static final List<void Function()> _listeners = <void Function()>[];

  /// Whether this tab waits while another holds the connection.
  static bool Function() _elsewhere = () => false;

  /// Follows [connection] as the open workspace's server and keeps its
  /// answers in [cache].
  static void attach(String server, ServerConnection connection, {required TerrainCache cache, bool Function()? elsewhere}) {
    _elsewhere = elsewhere ?? () => false;
    if (!_listening) {
      _listening = true;
      TerrainWorlds.listen((Set<String>? names) => _client?.worlds = names);
    }
    if (identical(_connection, connection)) return;
    detach();
    _connection = connection;
    _server = server;
    _cache = cache;
    _statuses = connection.statuses.listen((Object? _) => _notify());
    _notify();
  }

  static void detach() {
    unawaited(_statuses?.cancel());
    _statuses = null;
    _connection = null;
    _server = null;
    _cache = null;
    _client = null;
    TerrainWorlds.clear();
    _notify();
  }

  /// The client while the server is online and reads terrain, else null.
  static TerrainClient? get client {
    final ServerConnection? connection = _connection;
    if (connection == null || _absence(connection) != null) return null;
    return _client ??= TerrainClient(server: _server!, send: connection.requestRetrying, cache: _cache!)..worlds = TerrainWorlds.names;
  }

  /// Why there is no terrain, for the stage and grid notes; empty when it
  /// is there or when no server is paired (the views stay as they were).
  static String get absence {
    final ServerConnection? connection = _connection;
    return connection == null ? '' : _absence(connection) ?? '';
  }

  static String? _absence(ServerConnection connection) =>
      terrainAbsence(online: connection.status.online, capabilities: connection.capabilities, scopes: connection.token?.scopes ?? const <String>[], elsewhere: _elsewhere());

  static void addListener(void Function() listener) => _listeners.add(listener);

  static void removeListener(void Function() listener) => _listeners.remove(listener);

  static void _notify() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}
