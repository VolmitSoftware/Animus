import 'dart:async';
import 'dart:math' as math;

import 'connection_status.dart';
import 'error_copy.dart';
import 'event_overlap.dart';
import 'page_activity.dart';
import 'path_race.dart';
import 'request_pacer.dart';
import 'server_profiles.dart';
import 'transport.dart';

part 'connection_rounds.dart';
part 'connection_session.dart';

typedef Delay = Future<void> Function(Duration duration);

Future<void> realDelay(Duration duration) => Future<void>.delayed(duration);

/// Error codes after which the token is no use.
const Set<String> tokenErrorCodes = <String>{'unauthorized', 'token-expired', 'token-revoked'};

/// Wait before retry [attempt] (1-based) when the server has been gone for
/// [away]: 1 to 5 s through the first minute, so a restart is caught within
/// seconds, then doubling from 5 s to 30 s. While the page is [visible] the
/// late waits stay at 5 s, so a server back after a long outage shows within
/// seconds to someone looking.
Duration reconnectDelay(int attempt, {Duration away = Duration.zero, bool visible = false}) {
  const List<int> early = <int>[1, 1, 2, 2, 3, 3, 4, 5];
  if (away < const Duration(minutes: 1)) return Duration(seconds: early[math.min(attempt, early.length) - 1]);
  final int late = (away.inSeconds - 60) ~/ 30;
  return Duration(seconds: math.min(visible ? 5 : 30, 5 << math.min(late + 1, 3)));
}

/// The pause between a loss and the next try: at a random point in here, so
/// that the browsers of a server or a relay do not all return at once.
const (Duration, Duration) returnPause = (Duration(milliseconds: 200), Duration(seconds: 1));

/// The tab is in front, by [PageActivity].
bool pageVisible() => !PageActivity.hidden;

/// Every POST and DELETE that changes something counts up in it.
const String counterHeader = 'X-Animus-Counter';

/// How many times a `rate-limited` or `busy` answer is retried.
const int retryLimit = 5;

/// Authorized requests one connection keeps in flight. The server allows 8
/// per token (`[editor] concurrentRequestsPerToken`) and answers the ninth
/// `429`; the rest of the 8 stay free for the direct-path probe.
const int maxRequestsInFlight = 6;

/// Background requests (terrain) one connection keeps in flight, so two of
/// [maxRequestsInFlight] stay free for the rest.
const int maxBackgroundInFlight = 4;

/// Waits between direct-path probes while on the relay: the last one repeats.
const List<Duration> defaultProbeIntervals = <Duration>[Duration(seconds: 15), Duration(seconds: 30), Duration(seconds: 60)];

/// One server's connection. Tries every path of the profile at the same time
/// and keeps the first that proves the server, pins the fingerprint on every
/// `hello`, keeps the event stream open, and reconnects with backoff. While
/// online over the relay with a direct path paired, it probes the direct path
/// every [probeIntervals] and moves back to it without going offline.
class ServerConnection {
  ServerConnection({
    required this._profile,
    required this.open,
    this.token,
    this.delay = realDelay,
    this.handshakeTimeout = const Duration(seconds: 5),
    this.visible = pageVisible,
    this.probeIntervals = defaultProbeIntervals,
    this.overlap = const Duration(seconds: 2),
    double Function()? chance,
    DateTime Function()? now,
  })  : assert(probeIntervals.isNotEmpty),
        _chance = chance ?? math.Random().nextDouble,
        _now = now ?? DateTime.now;

  final TransportFactory open;
  final Delay delay;

  /// How long one path gets to open and answer hello, and again to accept the
  /// token and send the `open` frame, before it is closed.
  final Duration handshakeTimeout;

  /// Whether the page is in front, read before each reconnect wait.
  final bool Function() visible;

  /// Waits before each direct-path probe while on the relay; the last repeats.
  final List<Duration> probeIntervals;

  /// How long a recovered direct event stream runs beside the relay stream
  /// before the switch commits.
  final Duration overlap;

  /// Between 0 and 1: where in [returnPause] the first try falls.
  final double Function() _chance;
  final DateTime Function() _now;
  ServerToken? token;

  /// The id of the token the server took no longer.
  String? endedToken;

  ServerProfile _profile;
  ServerTransport? _transport;
  EventSubscription? _subscription;
  ConnectionStatus _status = const ConnectionStatus(ConnectionPhase.offline);
  Map<String, Object?>? _hello;
  Map<String, Object?>? _capabilities;
  bool _running = false;

  /// Bumped by every connect and disconnect: a loop or handshake started
  /// under an older value never goes online, opens a stream or speaks.
  int _generation = 0;
  Completer<void>? _lost;
  Completer<void>? _wake;

  /// The paths that are trying now.
  PathRace? _race;
  ConnectionPath? _lostPath;

  /// Set by [reconnect]: the session ended on purpose, so nothing waits.
  bool _onPurpose = false;
  int _counter = 0;

  /// The relay path kept open while the server is away from it, so the
  /// reconnect starts the moment the relay says it is back.
  ServerTransport? _parked;

  /// When the connection was last online; null before it ever was.
  DateTime? _lastOnline;

  /// Why the connection was last lost.
  ErrorCopy? _loss;

  /// Paces authorized requests to the server's per-token rate.
  final RequestPacer _pacer = RequestPacer();

  /// Keeps at most [maxRequestsInFlight] authorized requests in flight.
  final RequestSlots _slots = RequestSlots(maxRequestsInFlight);

  /// Keeps at most [maxBackgroundInFlight] of them background requests.
  final RequestSlots _backgroundSlots = RequestSlots(maxBackgroundInFlight);

  /// The server closed the stream it had just opened (4000 + status): a
  /// refusal, so the next attempt waits instead of going at once.
  bool _streamRefused = false;

  /// Set by [dispose]: nothing more is said on the streams.
  bool _silent = false;

  /// The server's wait from a refused event stream, used for the next retry.
  Duration? _refusedWait;

  /// Bumped whenever the online path changes or is lost; a probe that sees
  /// another value than it started with gives up.
  int _session = 0;
  Completer<void>? _probeWake;

  /// Ends a probe's overlap early.
  Completer<void>? _overlapEnds;
  EventOverlap? _overlap;

  /// Requests still waiting for an answer, per transport.
  final Map<ServerTransport, int> _inFlight = <ServerTransport, int>{};

  /// Transports replaced by a switch, closed once their requests answered.
  final Set<ServerTransport> _retired = <ServerTransport>{};

  final StreamController<ConnectionStatus> _statuses = StreamController<ConnectionStatus>.broadcast(sync: true);
  final StreamController<Map<String, Object?>> _events = StreamController<Map<String, Object?>>.broadcast(sync: true);
  final StreamController<ServerToken> _tokens = StreamController<ServerToken>.broadcast(sync: true);

  ServerProfile get profile => _profile;

  /// The saved server after pairing again: new addresses or name.
  void updateProfile(ServerProfile next) {
    if (next.fingerprint == _profile.fingerprint) _profile = next;
  }

  ConnectionStatus get status => _status;
  Stream<ConnectionStatus> get statuses => _statuses.stream;

  /// Server events while online.
  Stream<Map<String, Object?>> get events => _events.stream;

  /// The token after the server moved its expiry or scopes (`open` frame).
  Stream<ServerToken> get tokenChanges => _tokens.stream;

  Map<String, Object?>? get hello => _hello;
  Map<String, Object?>? get capabilities => _capabilities;

  void _emit(ConnectionStatus status) {
    _status = status;
    if (!_silent) _statuses.add(status);
  }

  /// Starts connecting; returns once the first attempt round ended.
  Future<void> connect() {
    if (_running) {
      retryNow();
      return Future<void>.value();
    }
    if (token == null) {
      _emit(ConnectionStatus(ConnectionPhase.needsPairing, problem: transportCopy('no-token')));
      return Future<void>.value();
    }
    _running = true;
    final int generation = ++_generation;
    final Completer<void> firstRound = Completer<void>();
    unawaited(_loop(generation, firstRound).catchError((Object error) {
      if (!firstRound.isCompleted) firstRound.complete();
      if (generation != _generation) return;
      // The loop itself failed: say so, and start it again after a wait.
      _running = false;
      final Duration wait = reconnectDelay(1);
      _emit(ConnectionStatus(ConnectionPhase.reconnecting, retryAt: _now().add(wait), problem: transportCopy('dropped'), hello: _hello));
      unawaited(delay(wait).then((void _) {
        if (!_running && token != null && _status.phase == ConnectionPhase.reconnecting) unawaited(connect());
      }));
    }));
    return firstRound.future;
  }

  /// Connects again with the current [token] and [profile], after pairing
  /// again: an online session ends and the next one opens at once, without
  /// going offline; a connection waiting to retry tries now, and a stopped one
  /// connects.
  Future<void> reconnect() {
    if (!_running) return connect();
    final ServerTransport? transport = _transport;
    final Completer<void>? lost = _lost;
    if (transport == null || lost == null || lost.isCompleted) {
      retryNow();
      return Future<void>.value();
    }
    _lastOnline = _now();
    _onPurpose = true;
    unawaited(_drop());
    _emit(ConnectionStatus(ConnectionPhase.reconnecting, path: transport.path, hello: _hello));
    lost.complete();
    return Future<void>.value();
  }

  /// Skips the wait before the next attempt.
  void retryNow() {
    final Completer<void>? wake = _wake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  /// Skips the wait before the next direct-path probe (the browser came back
  /// online or the tab became visible). Does nothing unless on the relay.
  void probeNow() {
    final Completer<void>? wake = _probeWake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  void _endSession() {
    _session++;
    _overlap = null;
    probeNow();
    final Completer<void>? overlapEnds = _overlapEnds;
    if (overlapEnds != null && !overlapEnds.isCompleted) overlapEnds.complete();
  }

  Future<void> disconnect() async {
    _running = false;
    _generation++;
    _lastOnline = null;
    _loss = null;
    _race?.end();
    retryNow();
    final Completer<void>? lost = _lost;
    if (lost != null && !lost.isCompleted) lost.complete();
    await _drop();
    await _unpark();
    _emit(const ConnectionStatus(ConnectionPhase.offline));
  }

  /// Ends the online session. A relay path whose server just left stays
  /// open, parked for the reconnect.
  Future<void> _drop() async {
    final EventSubscription? subscription = _subscription;
    ServerTransport? closing = _transport;
    _subscription = null;
    _transport = null;
    _endSession();
    if (closing case final RelayLink relay when !relay.isClosed && !relay.serverOnline && _running) {
      final ServerTransport? parked = _parked;
      _parked = closing;
      closing = parked;
    }
    await subscription?.cancel();
    await closing?.close();
  }

  Future<void> _unpark() async {
    final ServerTransport? parked = _parked;
    _parked = null;
    await parked?.close();
  }

  /// The parked relay path when it is still open, taken for an attempt.
  ServerTransport? _takeParked(ConnectionPath path) {
    final ServerTransport? parked = _parked;
    if (parked == null || parked.path != path) return null;
    _parked = null;
    if ((parked as RelayLink).isClosed) {
      unawaited(parked.close());
      return null;
    }
    return parked;
  }

  /// The words for a path no server answered on: in the first minute after
  /// a loss, the loss's own cause when the server said it stops, else that
  /// the connection was lost.
  ErrorCopy _silence(ErrorCopy problem) {
    final DateTime? online = _lastOnline;
    if (online == null || _now().difference(online) >= const Duration(minutes: 1)) return problem;
    final ErrorCopy? loss = _loss;
    if (loss != null && (identical(loss, closingCopy['server-stopping']) || identical(loss, transportCopy('server-left')))) return loss;
    return transportCopy('lost');
  }

  bool _live(int generation) => _running && generation == _generation;

  /// Sends an authorized request on the open path. A path failure starts a
  /// reconnect and is rethrown. A counted request refused as replayed takes
  /// the server's counter and goes again once. A [ApiRequest.background]
  /// request lets every other request go first.
  Future<ApiResponse> request(ApiRequest request) async {
    if (_transport == null || _status.phase != ConnectionPhase.online || token == null) throw NotConnected(_status);
    final RequestSlots? lane = request.background ? _backgroundSlots : null;
    await lane?.take();
    try {
      await _slots.take();
      try {
        await _pacer.take(background: request.background);
        final ApiRequest first = _authorized(request);
        final ApiResponse response = await _send(first);
        final int? seen = response.seenCounter, sent = int.tryParse(first.headers[counterHeader] ?? '');
        // The very counter it refuses as seen: a browser sent this request
        // twice, and the first copy was taken.
        if (seen == null || sent == null || seen <= sent) return response;
        _counter = math.max(_counter, seen);
        return await _send(_authorized(request));
      } finally {
        _slots.release();
      }
    } finally {
      lane?.release();
    }
  }

  /// [request], sent again after the server's hint while it answers
  /// `rate-limited` or `busy` with one, at most [retries] times. The last
  /// answer comes back either way, so nothing is dropped unsaid. Only for
  /// requests that are safe to repeat: reads, and the batch read.
  Future<ApiResponse> requestRetrying(ApiRequest request, {int retries = retryLimit, math.Random? jitter}) async {
    final math.Random random = jitter ?? math.Random();
    for (int attempt = 0;; attempt++) {
      final ApiResponse response = await this.request(request);
      final Duration? wait = response.retryAfter;
      if (wait == null || attempt >= retries || !(response.errorCode == 'rate-limited' || response.errorCode == 'busy')) return response;
      await delay(wait + Duration(milliseconds: 10 + random.nextInt(40) + attempt * 25));
      if (_status.phase != ConnectionPhase.online) throw NotConnected(_status);
    }
  }

  /// Ends the pairing on the server (`DELETE /v1/token`). Online, the request
  /// leaves before this returns, ahead of the pace and the slots, so that it
  /// also goes out from a page that is closing. Otherwise it waits for the
  /// server, at most [within]. Returns whether the server takes the token no
  /// longer.
  Future<bool> endPairing({Duration within = const Duration(seconds: 30)}) async {
    final Future<bool> asked = _askEnd();
    return await Future.any(<Future<bool>>[asked, delay(within).then((void _) => false)]) || _ended;
  }

  /// The server said that the token is no use.
  bool get _ended => token == null && endedToken != null;

  Future<bool> _askEnd() async {
    int lost = 0;
    while (!_ended) {
      switch (_status.phase) {
        case ConnectionPhase.online:
          try {
            return (await _send(_authorized(const ApiRequest('DELETE', '/v1/token', counted: false, keepalive: true)))).ok || _ended;
          } on Object {
            // Lost on the way: again when the connection is back.
            if (++lost == retryLimit) return _ended;
          }
        case ConnectionPhase.connecting || ConnectionPhase.reconnecting:
          try {
            await _statuses.stream.first;
            // Not from inside the news of it.
            await Future<void>.value();
          } on StateError {
            // Disposed meanwhile.
            return _ended;
          }
        case ConnectionPhase.offline || ConnectionPhase.needsPairing || ConnectionPhase.refused:
          return _ended;
      }
    }
    return true;
  }

  /// Stops reconnecting and closes everything; says nothing more after.
  Future<void> dispose() async {
    await disconnect();
    _silent = true;
    await _statuses.close();
    await _events.close();
    await _tokens.close();
  }
}
