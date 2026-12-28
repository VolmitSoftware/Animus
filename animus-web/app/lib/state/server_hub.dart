import 'dart:async';

import '../logic/shared_schemas.dart';
import '../model/server_binding.dart';
import '../services/server/connection_status.dart';
import '../services/server/error_copy.dart';
import '../services/server/pairing.dart';
import '../services/server/server_connection.dart';
import '../services/server/server_pairing.dart';
import '../services/server/server_profiles.dart';
import '../services/server/transport.dart';

typedef HubListener = void Function();

/// A server that was forgotten here, for as long as that can be undone. Its
/// connection stays, so that the pairing can end even while the page closes.
class ForgottenServer {
  const ForgottenServer(this.profile, this.token, this._connection);

  final ServerProfile profile;

  /// Null when its pairing had ended before.
  final ServerToken? token;
  final ServerConnection? _connection;
}

/// Paired servers and their connections, kept apart from document state.
/// Opens each path through [open], which in the browser is fetch, WebSocket
/// and the relay socket.
///
/// The saved list is shared by every tab: each change re-reads it before
/// writing, and another tab's change reloads it here.
class ServerHub {
  ServerHub({
    required this.profiles,
    required this.open,
    required this.schemas,
    this.delay = realDelay,
    this.pageOrigin,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _servers = profiles.load();
    profiles.changes.listen((void _) => _reload());
    profiles.tokenChanges.listen((void _) => _tokensMoved());
  }

  /// How long a server that was online keeps that word while its dropped
  /// connection opens again: a break shorter than this changes nothing on
  /// the page. A failed round says Not reachable at once.
  static const Duration settle = Duration(seconds: 3);

  final ServerProfileStore profiles;

  /// Opens a path for a server fingerprint.
  final TransportOpener open;
  final SharedSchemas schemas;
  final Delay delay;

  /// Where the page came from, for pairing: an https page may be kept from a
  /// plain http server on the local network.
  final String? pageOrigin;
  final DateTime Function() _now;

  List<ServerProfile> _servers = const <ServerProfile>[];

  /// Set when the browser refused to store the last pairing or server list.
  bool storageRefused = false;
  final Map<String, ServerConnection> _connections = <String, ServerConnection>{};
  final List<HubListener> _listeners = <HubListener>[];

  /// The online status that a dropped connection keeps showing until [settle]
  /// has passed, by id.
  final Map<String, ConnectionStatus> _held = <String, ConnectionStatus>{};

  List<ServerProfile> get servers => _servers;

  void addListener(HubListener listener) => _listeners.add(listener);

  void removeListener(HubListener listener) => _listeners.remove(listener);

  void _changed() {
    for (final HubListener listener in List<HubListener>.of(_listeners)) {
      listener();
    }
  }

  ServerProfile? server(String id) {
    for (final ServerProfile profile in _servers) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  /// The workspace id of a server's live workspace.
  static String workspaceIdOf(String serverId) => '$_serverPrefix$serverId';

  /// Whether [workspaceId] is a server's live workspace, paired or not.
  static bool isServerWorkspace(String workspaceId) => workspaceId.startsWith(_serverPrefix);

  /// The paired server whose live workspace is [workspaceId], if any.
  ServerProfile? serverOfWorkspace(String workspaceId) =>
      isServerWorkspace(workspaceId) ? server(workspaceId.substring(_serverPrefix.length)) : null;

  static const String _serverPrefix = 'server-';

  ServerBinding bindingFor(ServerProfile profile) => ServerBinding(serverId: profile.id, fingerprint: profile.fingerprint);

  /// The connection for a saved server, made on first use.
  ServerConnection connection(String id) {
    final ServerConnection? existing = _connections[id];
    if (existing != null) return existing;
    final ServerProfile profile = server(id)!;
    return _connections[id] = _connect(profile, profiles.token(profile));
  }

  /// A connection that speaks for its server only while it is the one in use.
  ServerConnection _connect(ServerProfile profile, ServerToken? token) {
    final String id = profile.id;
    final ServerConnection connection = ServerConnection(
      profile: profile,
      token: token,
      open: (ConnectionPath path, String url) => open(path, url, profile.fingerprint),
      delay: delay,
      now: _now,
    );
    bool wasOnline = false;
    connection.statuses.listen((ConnectionStatus status) {
      final bool before = wasOnline;
      wasOnline = status.online;
      if (!identical(_connections[id], connection)) return;
      if (status.phase == ConnectionPhase.needsPairing) _ended(connection);
      if (status.online) {
        _probes.remove(id);
        final Object? name = status.hello?['serverName'];
        if (name is String) _rename(id, name);
      }
      _hold(id, status, before: before);
      _changed();
    });
    connection.tokenChanges.listen((ServerToken token) {
      if (identical(_connections[id], connection)) _keep(id, token);
    });
    return connection;
  }

  /// Keeps the word Online through the first round after a drop, at most for
  /// [settle].
  void _hold(String id, ConnectionStatus status, {required bool before}) {
    final bool firstRound = (status.phase == ConnectionPhase.connecting || status.phase == ConnectionPhase.reconnecting) && status.attempt == 0 && status.retryAt == null;
    if (!firstRound || !(before || _held.containsKey(id))) {
      _held.remove(id);
      return;
    }
    if (_held.containsKey(id)) return;
    final ConnectionStatus held = _held[id] = ConnectionStatus(ConnectionPhase.online, path: status.path, hello: status.hello);
    unawaited(delay(settle).then((void _) {
      if (!identical(_held[id], held)) return;
      _held.remove(id);
      _changed();
    }));
  }

  /// The server moved the end or the scopes of the token in use.
  void _keep(String id, ServerToken token) {
    final ServerProfile? saved = server(id);
    if (saved == null) return;
    // Another tab may have paired again meanwhile. Its token is the newer.
    final String? kept = profiles.token(saved)?.tokenId;
    if (kept == null || kept == token.tokenId) profiles.saveToken(saved, token);
    if (saved.scopes.length != token.scopes.length || !saved.scopes.every(token.has)) _store(saved.copyWith(scopes: token.scopes));
  }

  /// The server takes the token of [connection] no longer. A newer one that
  /// another tab has paired since carries on.
  void _ended(ServerConnection connection) {
    final ServerProfile? saved = server(connection.profile.id);
    if (saved == null) return;
    if (connection.endedToken case final String ended) profiles.forgetToken(saved, ended);
    if (profiles.token(saved) != null) scheduleMicrotask(() => _resume(connection));
  }

  void _resume(ServerConnection connection) {
    if (connection.token != null || !identical(_connections[connection.profile.id], connection)) return;
    final ServerToken? next = profiles.token(connection.profile);
    if (next == null) return;
    connection.token = next;
    unawaited(connection.connect());
  }

  /// Another tab paired a server again: a connection waiting for a token
  /// takes the new one.
  void _tokensMoved() {
    _connections.values.toList().forEach(_resume);
    _changed();
  }

  /// Reachability of saved servers without a live connection, by id.
  final Map<String, ConnectionStatus> _probes = <String, ConnectionStatus>{};

  /// Asks every saved server that has a token and no live connection for
  /// `GET /v1/hello` (no token sent, no event stream), so the start page
  /// shows Online, Not reachable or Checking without opening a workspace. A
  /// server whose hello carries a name takes it.
  void probeServers() {
    for (final ServerProfile profile in _servers) {
      final ServerConnection? live = _connections[profile.id];
      if (live != null && live.status.phase != ConnectionPhase.offline) continue;
      if (!hasToken(profile.id)) continue;
      if (_probes[profile.id]?.phase == ConnectionPhase.connecting) continue;
      _probes[profile.id] = const ConnectionStatus(ConnectionPhase.connecting, probed: true);
      unawaited(probeServer(profile, (ConnectionPath path, String url) => open(path, url, profile.fingerprint)).then(
        ((ConnectionPath, String?)? found) {
          _probes[profile.id] = found == null
              ? ConnectionStatus(ConnectionPhase.offline, probed: true, problem: transportCopy('no-answer'))
              : ConnectionStatus(ConnectionPhase.online, path: found.$1, probed: true);
          if (found?.$2 != null) _rename(profile.id, found!.$2!);
          _changed();
        },
      ));
    }
    _changed();
  }

  /// Gives a saved server the name it reports, keeping the one it has when
  /// the server sends none.
  void _rename(String id, String name) {
    final ServerProfile? profile = server(id);
    final String trimmed = name.trim();
    if (profile == null || trimmed.isEmpty || profile.name == trimmed) return;
    _store(profile.copyWith(name: trimmed));
  }

  /// The browser came back online or the tab became visible: a connection
  /// on the relay probes the direct path now, and one waiting to reconnect
  /// tries again now instead of waiting out its backoff.
  void wake() {
    for (final ServerConnection connection in _connections.values) {
      connection.probeNow();
      if (connection.status.phase == ConnectionPhase.reconnecting) connection.retryNow();
    }
  }

  /// Where a saved server stands: its live connection, for [settle] after a
  /// drop what it was before, or else the last reachability check.
  ConnectionStatus status(String id) {
    final ConnectionStatus? live = _connections[id]?.status;
    if (live != null && live.phase != ConnectionPhase.offline) return live.online ? live : _held[id] ?? live;
    if (!hasToken(id)) return const ConnectionStatus(ConnectionPhase.needsPairing);
    return _probes[id] ?? live ?? const ConnectionStatus(ConnectionPhase.connecting, probed: true);
  }

  /// Where the connection to a saved server stands, for a page that needs it:
  /// for [settle] after a drop what it was before, and never what a
  /// reachability check found.
  ConnectionStatus link(String id) {
    final ConnectionStatus now = connection(id).status;
    if (now.online) return now;
    return hasToken(id) ? _held[id] ?? now : const ConnectionStatus(ConnectionPhase.needsPairing);
  }

  /// The token this tab holds for [id], if any.
  ServerToken? token(String id) {
    final ServerProfile? profile = server(id);
    return profile == null ? null : _connections[id]?.token ?? profiles.token(profile);
  }

  bool hasToken(String id) => token(id) != null;

  /// Another tab saved or forgot a server.
  void _reload() {
    _servers = profiles.load();
    for (final String id in _connections.keys.toList()) {
      if (server(id) == null) unawaited(_take(id)!.dispose());
    }
    _changed();
  }

  void _store(ServerProfile profile) => _save(<ServerProfile>[
        for (final ServerProfile existing in profiles.load())
          if (existing.id != profile.id) existing,
        profile,
      ]);

  void _save(List<ServerProfile> servers) {
    _servers = servers..sort((ServerProfile a, ServerProfile b) => a.name.compareTo(b.name));
    if (!profiles.save(_servers)) storageRefused = true;
    _changed();
  }

  /// The connection of [id], which is no longer the one in use.
  ServerConnection? _take(String id) {
    _held.remove(id);
    _probes.remove(id);
    return _connections.remove(id);
  }

  /// Pairs with a code, saves the server and its token and connects. Returns
  /// the server id. The server alone judges whether the link still works: the
  /// clock here may be wrong.
  Future<String> pair(String code, {required bool remember, String? client}) async {
    final PairingPayload payload = decodePairingCode(extractPairingCode(code), schemas);
    final (ServerToken token, String? named) = await pairServer(
      payload,
      (ConnectionPath path, String url) => open(path, url, payload.fingerprint),
      client: client,
      pageOrigin: pageOrigin,
    );
    final ServerProfile? known = server(payload.serverId);
    final ServerProfile profile = ServerProfile(
      fingerprint: payload.fingerprint,
      serverKey: payload.serverKey,
      name: named ?? payload.serverName ?? known?.name ?? payload.label ?? 'Server ${payload.serverId.substring(0, 8)}',
      directUrl: payload.directUrl,
      relayUrl: payload.relayUrl,
      label: payload.label,
      client: client,
      remember: remember,
      scopes: token.scopes,
      folders: token.folders,
    );
    final ServerToken? replaced = this.token(profile.id);
    storageRefused = !profiles.saveToken(profile, token);
    _store(profile);
    // The open workspace of this server keeps its connection: it takes the new
    // token and addresses and connects again.
    final ServerConnection connection = this.connection(profile.id)
      ..updateProfile(profile)
      ..token = token;
    unawaited(connection.reconnect());
    if (replaced != null && replaced.tokenId != token.tokenId) unawaited(end(ForgottenServer(profile, replaced, _connect(profile, replaced))));
    return profile.id;
  }

  Future<void> connect(String id) async {
    final ServerConnection connection = this.connection(id);
    connection.token ??= profiles.token(connection.profile);
    await connection.connect();
  }

  Future<void> disconnect(String id) async => _connections[id]?.disconnect();

  /// Forgets a server in this browser: its token and its saved entry. Until
  /// [end] the pairing still stands on the server, and [restore] brings it
  /// back.
  ForgottenServer? forget(String id) {
    final ServerProfile? profile = server(id);
    if (profile == null) return null;
    final ServerToken? token = this.token(id);
    ServerConnection? connection = _take(id);
    if (token != null) {
      // Connected already, so that the last word leaves even with the page.
      connection ??= _connect(profile, token);
      unawaited(connection.connect());
    }
    profiles.forgetToken(profile);
    _save(<ServerProfile>[
      for (final ServerProfile existing in profiles.load())
        if (existing.id != id) existing,
    ]);
    return ForgottenServer(profile, token, connection);
  }

  /// Takes a [forget] back.
  void restore(ForgottenServer forgotten) {
    final ServerProfile profile = forgotten.profile;
    if (server(profile.id) != null) {
      // Paired again meanwhile: the new pairing stands.
      unawaited(end(forgotten));
      return;
    }
    if (forgotten._connection case final ServerConnection connection) _connections[profile.id] = connection;
    if (forgotten._connection?.token case final ServerToken token) profiles.saveToken(profile, token);
    _store(profile);
  }

  /// Ends the pairing of a forgotten server on the server too. One that does
  /// not answer now is asked again by [endLeft].
  Future<void> end(ForgottenServer forgotten) async {
    final ServerConnection? connection = forgotten._connection;
    if (forgotten.token case final ServerToken token when connection != null) {
      profiles.keepLeaving(forgotten.profile, token);
      unawaited(connection.connect());
      if (await connection.endPairing()) profiles.dropLeaving(token.tokenId);
    }
    await connection?.dispose();
  }

  /// Ends the pairings that were given up here while their server did not
  /// answer. One that nobody used for its whole life has ended by itself.
  Future<void> endLeft() async {
    for (final (ServerProfile profile, ServerToken token) in profiles.leaving()) {
      profiles.dropLeaving(token.tokenId);
      if (token.expiresAt.isAfter(_now().toUtc())) await end(ForgottenServer(profile, token, _connect(profile, token)));
    }
  }
}
