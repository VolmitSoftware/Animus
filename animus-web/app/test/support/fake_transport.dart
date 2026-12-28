import 'dart:async';
import 'dart:convert';

import 'package:animus_editor/services/server/pairing.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/server_proof.dart';
import 'package:animus_editor/services/server/transport.dart';

import '../../tool/fake_server/identity.dart';

/// Seed of a key that is not the paired server's.
final List<int> otherSeed = List<int>.generate(32, (int index) => index);

/// The token that [serverHandler] takes.
final ServerToken token = ServerToken(token: 'anm_tok.secret', tokenId: 'tok', scopes: const <String>['read'], expiresAt: DateTime.utc(2030));

/// A server paired with both paths.
const ServerProfile profile = ServerProfile(
  fingerprint: fakeFingerprint,
  serverKey: fakeServerKey,
  name: 'Town',
  directUrl: 'http://127.0.0.1:9797',
  relayUrl: 'ws://127.0.0.1:9797',
);

/// The same server with what a link and its pairing said.
ServerProfile pairedWith({List<String> scopes = const <String>['read'], List<String>? folders, String? label, String? client}) =>
    ServerProfile(fingerprint: fakeFingerprint, serverKey: fakeServerKey, name: 'Town', directUrl: profile.directUrl, relayUrl: profile.relayUrl, label: label, client: client, scopes: scopes, folders: folders);

/// The same server, paired with one of them.
const ServerProfile relayOnly = ServerProfile(fingerprint: fakeFingerprint, serverKey: fakeServerKey, name: 'Town', relayUrl: 'ws://127.0.0.1:9797');
const ServerProfile directOnly = ServerProfile(fingerprint: fakeFingerprint, serverKey: fakeServerKey, name: 'Town', directUrl: 'http://127.0.0.1:9797');

/// The handshake budget in these tests, apart from every backoff, probe
/// and overlap wait.
const Duration handshakeBudget = Duration(seconds: 7);

/// The pause after a loss when chance says 0.
final Duration shortestPause = returnPause.$1;

/// Waits held by the connection until a test releases them. Handshake
/// budgets are held apart in [budgets], so [pending] holds only the backoff,
/// probe and overlap waits.
class Waits {
  final List<(Duration, Completer<void>)> pending = <(Duration, Completer<void>)>[];
  final List<Completer<void>> budgets = <Completer<void>>[];

  Future<void> call(Duration duration) {
    final Completer<void> completer = Completer<void>();
    if (duration == handshakeBudget) {
      budgets.add(completer);
    } else {
      pending.add((duration, completer));
    }
    return completer.future;
  }

  /// Runs out every handshake budget started so far.
  void expireBudgets() {
    for (final Completer<void> budget in budgets) {
      if (!budget.isCompleted) budget.complete();
    }
    budgets.clear();
  }

  /// Releases the held waits of [duration]; returns how many.
  int release(Duration duration) {
    final List<(Duration, Completer<void>)> matching = <(Duration, Completer<void>)>[
      for (final (Duration, Completer<void>) wait in pending)
        if (wait.$1 == duration) wait,
    ];
    for (final (Duration, Completer<void>) wait in matching) {
      pending.remove(wait);
      if (!wait.$2.isCompleted) wait.$2.complete();
    }
    return matching.length;
  }

  List<Duration> get durations => <Duration>[for (final (Duration duration, Completer<void> _) in pending) duration];

  void releaseAll() {
    for (final (Duration _, Completer<void> completer) in pending) {
      if (!completer.isCompleted) completer.complete();
    }
    pending.clear();
  }
}

Future<void> settle() async {
  for (int index = 0; index < 20; index++) {
    await Future<void>.delayed(Duration.zero);
  }
}

typedef FakeHandler = FutureOr<ApiResponse> Function(ApiRequest request);

/// An in-memory path: answers with [handler], or fails while [down].
class FakeTransport implements ServerTransport {
  FakeTransport(this.path, this.network);

  @override
  final ConnectionPath path;
  final FakeNetwork network;
  final List<FakeSubscription> subscriptions = <FakeSubscription>[];
  bool closed = false;

  @override
  Future<ApiResponse> send(ApiRequest request) async {
    network.sent.add((path, request));
    if (closed || network.down.contains(path)) throw TransportFailure(path, 'unreachable');
    if (path == ConnectionPath.relay && !network.serverOnRelay) {
      return const ApiResponse(503, <String, Object?>{'error': <String, Object?>{'code': 'server-offline', 'message': 'away'}});
    }
    final Future<void> Function(ConnectionPath path, ApiRequest request)? gate = network.gate;
    if (gate != null) await gate(path, request);
    if (closed || network.down.contains(path)) throw TransportFailure(path, 'unreachable');
    final ApiResponse response = await (network.pathHandlers[path] ?? network.handler)(request);
    if (network.dropAfter != null && network.dropAfter!(request)) {
      // The server handled it, then the path died before the answer arrived.
      network.dropAfter = null;
      network.down.add(path);
      for (final FakeSubscription subscription in subscriptions) {
        await subscription.end();
      }
      throw TransportFailure(path, 'dropped');
    }
    return response;
  }

  @override
  Future<EventSubscription> subscribe(String token) async {
    if (closed || network.down.contains(path)) throw TransportFailure(path, 'unreachable');
    if (network.refuseStreamWith != null) throw network.refuseStreamWith!;
    final String? closes = network.closeBeforeOpen[path];
    final FakeSubscription subscription = FakeSubscription(first: closes == null && !network.withholdOpen ? network.openFrame : null, refusal: closes);
    subscriptions.add(subscription);
    network.streams.add((path, subscription));
    return subscription;
  }

  @override
  Future<void> close() async {
    closed = true;
    for (final FakeSubscription subscription in subscriptions) {
      await subscription.cancel();
    }
  }
}

/// The relay path: it stays open while the server is away from the relay.
class FakeRelayTransport extends FakeTransport implements RelayLink {
  FakeRelayTransport(FakeNetwork network) : super(ConnectionPath.relay, network);

  @override
  bool get serverOnline => network.serverOnRelay && !closed;

  @override
  bool get isClosed => closed;

  @override
  Future<void> get serverBack => network._back.future;
}

/// One event stream. Once listened to it sends [first] (the `open` frame), or
/// closes with [refusal] before it.
class FakeSubscription implements EventSubscription {
  FakeSubscription({Map<String, Object?>? first, String? refusal}) {
    controller = StreamController<Map<String, Object?>>.broadcast(
      sync: true,
      onListen: () {
        if (_started) return;
        _started = true;
        scheduleMicrotask(() {
          if (refusal != null) {
            unawaited(end(refusal));
          } else if (first != null && isOpen) {
            emit(first);
          }
        });
      },
    );
  }

  late final StreamController<Map<String, Object?>> controller;
  bool _started = false;
  String? reason;

  bool get isOpen => !controller.isClosed;

  @override
  Stream<Map<String, Object?>> get events => controller.stream;

  @override
  String? get closeReason => reason;

  void emit(Map<String, Object?> event) => controller.add(event);

  /// The server ended the stream, with [why] as its close reason.
  Future<void> end([String? why]) async {
    reason = why;
    if (!controller.isClosed) await controller.close();
  }

  @override
  Future<void> cancel() async {
    if (!controller.isClosed) await controller.close();
  }
}

/// Both paths of one fake server.
class FakeNetwork {
  FakeNetwork(this.handler);

  FakeHandler handler;

  /// Answers on one path instead of [handler].
  final Map<ConnectionPath, FakeHandler> pathHandlers = <ConnectionPath, FakeHandler>{};

  /// Awaited before a request is answered, to hold it in flight.
  Future<void> Function(ConnectionPath path, ApiRequest request)? gate;
  final Set<ConnectionPath> down = <ConnectionPath>{};

  /// Paths that neither open nor fail: a dead address behind a firewall.
  final Set<ConnectionPath> silent = <ConnectionPath>{};
  final List<(ConnectionPath, ApiRequest)> sent = <(ConnectionPath, ApiRequest)>[];
  final List<(ConnectionPath, FakeSubscription)> streams = <(ConnectionPath, FakeSubscription)>[];
  final List<ConnectionPath> opened = <ConnectionPath>[];
  final List<FakeTransport> transports = <FakeTransport>[];

  /// Streams open but never send their `open` frame.
  bool withholdOpen = false;

  /// Streams on a path close with this reason before their `open` frame.
  final Map<ConnectionPath, String> closeBeforeOpen = <ConnectionPath, String>{};

  /// What the `open` frame says about the token; without [openScopes] it says
  /// nothing of them.
  DateTime openExpiresAt = DateTime.utc(2030, 1, 8);
  List<String>? openScopes;

  Map<String, Object?> get openFrame => <String, Object?>{'type': 'open', 'tokenId': 'tok', 'expiresAt': openExpiresAt.toIso8601String(), 'scopes': ?openScopes};

  /// Refuses every event stream with this answer (status, code and hint).
  StreamRefused? refuseStreamWith;

  /// When it matches a request, the path drops after the server handled it.
  bool Function(ApiRequest request)? dropAfter;

  /// The server is connected to the relay.
  bool serverOnRelay = true;
  Completer<void> _back = Completer<void>();

  /// The server restarts: the direct path stops answering and the relay
  /// streams end with `server-left`, while the relay sockets stay open.
  Future<void> serverLeaves() async {
    serverOnRelay = false;
    down.add(ConnectionPath.direct);
    if (_back.isCompleted) _back = Completer<void>();
    for (final FakeTransport transport in transports.toList()) {
      for (final FakeSubscription subscription in transport.subscriptions.toList()) {
        await subscription.end(transport.path == ConnectionPath.relay ? 'server-left' : null);
      }
    }
  }

  /// The server is back on both paths.
  void serverReturns() {
    serverOnRelay = true;
    down.remove(ConnectionPath.direct);
    if (!_back.isCompleted) _back.complete();
  }

  Future<ServerTransport> open(ConnectionPath path, String url) async {
    opened.add(path);
    if (silent.contains(path)) return Completer<ServerTransport>().future;
    if (down.contains(path)) throw TransportFailure(path, path == ConnectionPath.relay ? 'relay-unreachable' : 'unreachable');
    final FakeTransport transport = path == ConnectionPath.relay ? FakeRelayTransport(this) : FakeTransport(path, this);
    transports.add(transport);
    return transport;
  }

  FakeSubscription get lastStream => streams.last.$2;

  /// The last stream opened on [path].
  FakeSubscription streamOn(ConnectionPath path) => streams.lastWhere(((ConnectionPath, FakeSubscription) stream) => stream.$1 == path).$2;

  /// The last transport opened on [path].
  FakeTransport transportOn(ConnectionPath path) => transports.lastWhere((FakeTransport transport) => transport.path == path);

  /// The requests sent to [route], in order.
  List<(ConnectionPath, ApiRequest)> sentTo(String route) => <(ConnectionPath, ApiRequest)>[
        for (final (ConnectionPath, ApiRequest) request in sent)
          if (request.$2.path == route) request,
      ];
}

/// Answers hello and capabilities like the fixtures; [rest] answers the rest.
/// A challenged hello is signed by the key of [seed] over [prefix], unless
/// [prove] is false.
FakeHandler serverHandler({
  String fingerprint = fakeFingerprint,
  List<int>? seed,
  String prefix = editorProofPrefix,
  bool prove = true,
  ApiResponse Function(ApiRequest request)? rest,
}) {
  return (ApiRequest request) async {
    if (request.path == '/v1/hello') {
      final String? challenge = headerValue(request.headers, challengeHeader);
      return ApiResponse(
        200,
        <String, Object?>{
          'protocol': 1,
          'fingerprint': fingerprint,
          'animus': '1.0.0',
          'platform': 'paper',
          'minecraft': '26.4.1',
        },
        headers: prove && challenge != null ? await proofHeaders(seed ?? fakeSeed, challenge, prefix: prefix) : const <String, String>{},
      );
    }
    if (request.path == '/v1/capabilities') {
      if (request.headers['Authorization'] != 'Bearer anm_tok.secret') {
        return const ApiResponse(401, <String, Object?>{'error': <String, Object?>{'code': 'token-revoked', 'message': 'revoked'}});
      }
      return const ApiResponse(200, <String, Object?>{'features': <String, Object?>{}});
    }
    if (request.method == 'DELETE' && request.path == '/v1/token') return const ApiResponse(204, null);
    if (rest != null) return rest(request);
    return const ApiResponse(404, <String, Object?>{'error': <String, Object?>{'code': 'not-found', 'message': 'no'}});
  };
}

/// [inner] with one bit of the hello proof flipped, so the signature fails.
FakeHandler tamperedProof(FakeHandler inner) => (ApiRequest request) async {
      final ApiResponse response = await inner(request);
      final String? proof = response.headers[proofHeader];
      if (proof == null) return response;
      final List<int> bytes = base64Url.decode(base64Url.normalize(proof))..[0] ^= 1;
      return ApiResponse(response.status, response.body, headers: <String, String>{...response.headers, proofHeader: base64UrlNoPadding(bytes)});
    };

/// The answer to `POST /v1/pair`, as the server sends it.
ApiResponse pairAnswer({String token = 'anm_tok.secret', String tokenId = 'tok', List<String> scopes = const <String>['read'], List<String>? folders, String? serverName}) =>
    ApiResponse(200, <String, Object?>{
      'token': token,
      'tokenId': tokenId,
      'scopes': scopes,
      'folders': ?folders,
      'expiresAt': '2030-01-01T00:00:00Z',
      'lifetimeSeconds': 604800,
      'fingerprint': fakeFingerprint,
      'counter': 0,
      'serverName': ?serverName,
    });

/// A pairing code's payload for the fake server's key.
PairingPayload fakePayload({String? directUrl, String? relayUrl, List<String>? folders}) => PairingPayload(
      fingerprint: fakeFingerprint,
      serverKey: fakeServerKey,
      tokenId: 'tok_0001AbCd',
      secret: 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
      expiresAt: DateTime.utc(2030),
      scopes: const <String>['read', 'validate'],
      folders: folders,
      directUrl: directUrl,
      relayUrl: relayUrl,
    );
