import 'dart:async';

import '../../services/server/connection_status.dart';
import '../../services/server/error_copy.dart';
import '../../services/server/server_connection.dart';
import '../../services/server/server_imports.dart';
import '../../services/server/server_profiles.dart';
import '../../services/server/transport.dart';
import '../../state/server_hub.dart';

/// An import that a paired server converts, installs and takes back. The
/// server runs the same steps as `/animus import citizens`.
final class ServerImport {
  ServerImport(this._hub, this._changed);

  final ServerHub _hub;
  final void Function() _changed;
  String? _serverId;

  /// What happens to an NPC that an earlier import installed: `reject`,
  /// `replace` or `duplicate`. Simple always refuses.
  String mode = 'reject';

  /// What a second copy is called.
  String label = '';
  ImportReview? review;
  String? failure;

  /// The server was asked and has no import yet.
  bool nothing = false;

  /// What runs, such as "Converting", and how many files went up.
  String? busy;
  (int, int)? sent;

  ServerProfile? get server {
    final List<ServerProfile> servers = _hub.servers;
    return servers.where((ServerProfile each) => each.id == _serverId).firstOrNull ?? servers.where((ServerProfile each) => _imports(each.id)).firstOrNull ?? servers.firstOrNull;
  }

  ServerConnection? get connection => switch (server) {
        final ServerProfile server => _hub.connection(server.id),
        null => null,
      };

  bool get online => connection?.status.online ?? false;

  bool _imports(String id) => _hub.connection(id).token?.scopes.contains('import') ?? false;

  /// The pairing lets this browser import.
  bool get allowed => switch (server) {
        final ServerProfile server => _imports(server.id),
        null => false,
      };

  /// Whether any paired server lets this browser import.
  bool get anyAllowed => _hub.servers.any((ServerProfile each) => _imports(each.id));

  ConnectionPath? get path => connection?.status.path;

  void choose(String id) {
    _serverId = id;
    review = null;
    failure = null;
    nothing = false;
    connect();
    _changed();
  }

  /// Opens the connection, unless it is there or on its way.
  void connect() {
    final ServerProfile? server = this.server;
    if (server == null || !_hub.hasToken(server.id)) return;
    if (_hub.connection(server.id).status.phase == ConnectionPhase.offline) unawaited(_hub.connect(server.id));
  }

  Future<bool> _run(String what, Future<ImportReview> Function(ServerImports imports) step) async {
    final ServerConnection? connection = this.connection;
    if (connection == null || busy != null) return false;
    busy = what;
    failure = null;
    nothing = false;
    _changed();
    try {
      review = await step(ServerImports(send: connection.request, path: () => connection.status.path));
      return true;
    } on ImportRefused catch (refused) {
      failure = importRefusalText(refused);
    } on NotConnected catch (offline) {
      failure = offline.status.message ?? 'Not connected. Wait for the server, then try again.';
    } on TransportFailure catch (lost) {
      failure = lost.message;
    } on Object {
      failure = transportCopy('dropped').text;
    } finally {
      busy = null;
      sent = null;
      _changed();
    }
    return false;
  }

  /// Sends [uploads], none when the server has the saves already, and lets
  /// the server convert.
  Future<bool> convert(List<ImportUpload> uploads, Map<String, String> worlds, {required bool advanced}) => _run('Converting', (ServerImports imports) async {
        for (final (int at, ImportUpload upload) in uploads.indexed) {
          sent = (at + 1, uploads.length);
          _changed();
          await imports.upload(upload);
        }
        sent = null;
        _changed();
        final String collision = advanced ? mode : 'reject';
        return imports.stage(mode: collision, label: collision == 'duplicate' ? label.trim() : null, worlds: worlds);
      });

  /// Reads what the last import of the server was.
  Future<bool> check() async {
    if (!await _run('Checking', (ServerImports imports) => imports.status())) return false;
    nothing = review?.state == 'none';
    _changed();
    return !nothing;
  }

  Future<bool> install() async => switch (review?.importId) {
        final String id => await _run('Installing', (ServerImports imports) => imports.apply(id)),
        null => false,
      };

  Future<bool> undo() async => switch (review?.importId) {
        final String id => await _run('Undoing', (ServerImports imports) => imports.rollback(id)),
        null => false,
      };
}
