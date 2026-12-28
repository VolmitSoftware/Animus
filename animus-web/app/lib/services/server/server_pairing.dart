/// Talking to a server without a connection: the reachability check of a
/// saved server, and pairing with a link.
library;

import 'dart:async';

import 'error_copy.dart';
import 'local_network.dart';
import 'pairing.dart';
import 'path_race.dart';
import 'server_profiles.dart';
import 'transport.dart';

/// Pairing did not produce a token: [code] is the server's `error-code`, or
/// the [PairingFailure.code] of a failure no server answered with.
class PairingRefused implements Exception {
  const PairingRefused(this.code, this.copy, {this.retryAfter});

  /// Refused for [failure], in its words.
  PairingRefused.because(PairingFailure failure) : this(failure.code, pairingFailureCopy(failure));

  /// Refused by [answer] of the server.
  PairingRefused.by(ApiResponse answer) : this(answer.errorCode ?? codeForStatus(answer.status), answer.problem, retryAfter: answer.retryAfter);

  final String code;
  final ErrorCopy copy;

  /// The wait that a `rate-limited` answer named (the pairing limit).
  final Duration? retryAfter;

  /// The case [code] falls under, which the pairing page words apart.
  PairingFailure get failure => PairingFailure.of(code);

  String get message => copy.text;

  @override
  String toString() => message;
}

/// Asks every path of [profile] for `GET /v1/hello` without a token and
/// returns the first that answers as the pinned server, with the server's
/// name; null when none does within [timeout]. Opens no event stream.
Future<(ConnectionPath, String?)?> probeServer(ServerProfile profile, TransportFactory open, {Duration timeout = const Duration(seconds: 10)}) async {
  final PathRace race = PathRace();
  (ConnectionPath, String?)? found;

  Future<void> ask(ConnectionPath path, String url) async {
    ServerTransport? transport;
    try {
      final Future<void> budget = Future<void>.delayed(timeout);
      transport = await race.open(open(path, url), path, budget);
      if (transport case final RelayLink relay when !relay.serverOnline) return;
      final (ApiResponse hello, bool proven) = await race.within(greetServer(transport, profile.fingerprint), path, budget, silent: 'timeout');
      if (!proven || race.isOver) return;
      final Object? name = (hello.body! as Map<String, Object?>)['serverName'];
      found = (path, name is String ? name : null);
      race.win();
    } on Object {
      // A path that fails says nothing about the other.
    } finally {
      await transport?.close();
    }
  }

  await Future.any(<Future<void>>[
    race.over,
    Future.wait(<Future<void>>[
      if (profile.directUrl case final String url) ask(ConnectionPath.direct, url),
      if (profile.relayUrl case final String url) ask(ConnectionPath.relay, url),
    ]),
  ]);
  return found;
}

/// Exchanges a pairing link's secret for a token over the first path that
/// answers as the pinned server, and returns the server's name when it sends
/// one. A path that fails or refuses then leaves the exchange to the other.
///
/// Each path has [pathTimeout] to open and answer hello. The secret goes out
/// only after that, over one path at a time, and is never cut, so an
/// abandoned path cannot use up the link.
///
/// When no path pairs, the refusal names the first of: the server refusing
/// the secret; a path that answered without pairing (another server, or an
/// error such as `origin-not-allowed`); the browser blocking the direct
/// path from the https page at [pageOrigin], ahead of a relay that is also
/// down because the user can lift it; the relay not answering; the server
/// missing from the relay when the link has no direct address that stayed
/// silent too; and last, no answer at all.
Future<(ServerToken, String?)> pairServer(
  PairingPayload payload,
  TransportFactory open, {
  String? client,
  String? pageOrigin,
  Duration pathTimeout = const Duration(seconds: 8),
}) async {
  final PathRace race = PathRace();
  final Map<ConnectionPath, PairingRefused> refusals = <ConnectionPath, PairingRefused>{}, answers = <ConnectionPath, PairingRefused>{};
  final Map<ConnectionPath, String> silent = <ConnectionPath, String>{};
  (ServerToken, String?)? paired;

  Future<void> exchange(ServerTransport transport, Map<String, Object?> hello) async {
    final ConnectionPath path = transport.path;
    final ApiResponse response = await transport.send(ApiRequest('POST', '/v1/pair', body: <String, Object?>{
      'tokenId': payload.tokenId,
      'secret': payload.secret,
      if (client != null && client.isNotEmpty) 'client': client.length > 128 ? client.substring(0, 128) : client,
    }));
    if (!response.ok) {
      refusals[path] = PairingRefused.by(response);
      return;
    }
    final Object? answer = response.body;
    final ServerToken? token = answer is Map<String, Object?> && answer['fingerprint'] == payload.fingerprint ? ServerToken.fromJson(answer) : null;
    if (token == null) {
      answers[path] = PairingRefused.because(PairingFailure.wrongServer);
      return;
    }
    final Object? named = (answer! as Map<String, Object?>)['serverName'] ?? hello['serverName'];
    paired = (token, named is String && named.trim().isNotEmpty ? named.trim() : null);
    race.win();
  }

  Future<void> reach(ConnectionPath path, String url) async {
    ServerTransport? transport;
    bool heard = false;
    try {
      final Future<void> budget = Future<void>.delayed(pathTimeout);
      final ServerTransport opened = transport = await race.open(open(path, url), path, budget);
      if (opened case final RelayLink relay when !relay.serverOnline) {
        silent[path] = 'server-offline';
        return;
      }
      final (ApiResponse hello, bool proven) = await race.within(greetServer(opened, payload.fingerprint), path, budget, silent: 'timeout');
      heard = true;
      final Object? body = hello.body;
      if (!hello.ok && hello.errorCode == null) {
        // The error page of a proxy with no server behind it.
        silent[path] = 'no-answer';
      } else if (!hello.ok || body is! Map<String, Object?>) {
        answers[path] = PairingRefused.by(hello);
      } else if (!proven) {
        answers[path] = PairingRefused.because(PairingFailure.wrongServer);
      } else {
        await race.turn(() async {
          await exchange(opened, body);
          return null;
        });
      }
    } on TransportFailure catch (failure) {
      if (!heard || path == ConnectionPath.relay) silent[path] = failure.code;
    } on Object {
      // A malformed answer or a bug counts as no answer.
    } finally {
      await transport?.close();
    }
  }

  await Future.any(<Future<void>>[
    race.over,
    Future.wait(<Future<void>>[
      if (payload.directUrl case final String url) reach(ConnectionPath.direct, url),
      if (payload.relayUrl case final String url) reach(ConnectionPath.relay, url),
    ]),
  ]);
  if (paired case final (ServerToken, String?) done) return done;
  throw refusals[ConnectionPath.direct] ??
      refusals[ConnectionPath.relay] ??
      answers[ConnectionPath.direct] ??
      answers[ConnectionPath.relay] ??
      PairingRefused.because(_noPairing(silent, payload.directUrl, pageOrigin));
}

/// What keeps both paths from the server, by the failure code of each.
PairingFailure _noPairing(Map<ConnectionPath, String> silent, String? directUrl, String? pageOrigin) {
  final String? direct = silent[ConnectionPath.direct], relay = silent[ConnectionPath.relay];
  final bool unopened = direct == 'unreachable' || direct == 'timeout', directSilent = unopened || direct == 'no-answer';
  if (unopened && browserMayBlock(pageOrigin, directUrl!)) return PairingFailure.localNetworkBlocked;
  if (relay == 'relay-unreachable') return PairingFailure.relayUnreachable;
  // The server missing from the relay while its own address is silent too is
  // the server, not the relay. A timeout there is the server's silence.
  final bool relayFault = relay == 'server-offline' || relay == 'server-left' || (relay != 'timeout' && relayErrorCopy.containsKey(relay));
  return relayFault && !directSilent ? PairingFailure.relayUnavailable : PairingFailure.unreachable;
}
