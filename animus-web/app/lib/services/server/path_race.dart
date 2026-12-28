/// The direct path and the relay asked at the same time: the first that
/// proves the server goes on.
library;

import 'dart:async';

import 'server_proof.dart';
import 'transport.dart';

/// Paths that set out together. Each proves the server on its own; then they
/// go on one after the other until one has won.
class PathRace {
  final Completer<void> _over = Completer<void>();
  Future<void> _before = Future<void>.value();
  bool _won = false;

  bool get won => _won;
  bool get isOver => _over.isCompleted;
  Future<void> get over => _over.future;

  /// One path made it: the others close.
  void win() {
    _won = true;
    end();
  }

  void end() {
    if (!isOver) _over.complete();
  }

  /// Runs [step] after the paths that proved the server earlier. Returns null
  /// without running it when the race is over by then.
  Future<T?> turn<T extends Object>(Future<T?> Function() step) async {
    final Future<void> before = _before;
    final Completer<void> done = Completer<void>();
    _before = done.future;
    await before;
    try {
      return isOver ? null : await step();
    } finally {
      done.complete();
    }
  }

  /// [work] unless [budget] runs out ([silent]) or the race ends first. What
  /// comes after that goes to [late].
  Future<T> within<T>(Future<T> work, ConnectionPath path, Future<void> budget, {required String silent, void Function(T value)? late}) {
    bool left = false;
    if (late != null) {
      unawaited(work.then((T value) {
        if (left) late(value);
      }, onError: (Object _) {}));
    }
    Never leave(String code) {
      left = true;
      throw TransportFailure(path, code);
    }

    return Future.any(<Future<T>>[
      work,
      budget.then((void _) => leave(silent)),
      over.then((void _) => leave('closed')),
    ]);
  }

  /// Opens [path], then waits for the server behind it. A relay socket that
  /// never opened is the relay's fault, a silent hello the server's.
  Future<ServerTransport> open(Future<ServerTransport> opening, ConnectionPath path, Future<void> budget) => within(
        opening,
        path,
        budget,
        silent: path == ConnectionPath.relay ? 'relay-unreachable' : 'timeout',
        late: (ServerTransport transport) => unawaited(transport.close()),
      );
}

/// Whether a `hello-response` offers editor protocol 1.
bool speaksProtocol(Map<String, Object?> hello) {
  final Object? protocols = hello['protocols'];
  return hello['protocol'] == 1 || (protocols is List<Object?> && protocols.contains(1));
}

/// Sends `GET /v1/hello` and says whether the answer proves the server
/// pinned by [fingerprint]. A relay, or anything else on the network path,
/// can echo any fingerprint, so on both paths the server must sign a fresh
/// challenge.
Future<(ApiResponse, bool)> greetServer(ServerTransport transport, String fingerprint) async {
  final String challenge = newChallenge();
  final ApiResponse hello = await transport.send(ApiRequest('GET', '/v1/hello', headers: <String, String>{challengeHeader: challenge}));
  final Object? body = hello.body;
  return (
    hello,
    hello.ok && body is Map<String, Object?> && body['fingerprint'] == fingerprint && await verifyServerProof(hello.headers, challenge: challenge, fingerprint: fingerprint),
  );
}
