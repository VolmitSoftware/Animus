part of 'server_connection.dart';

/// Rounds of tries: every round starts all paths together, and a pause follows
/// one in which none got online.
extension _ConnectionRounds on ServerConnection {
  Future<void> _loop(int generation, Completer<void> firstRound) async {
    int attempt = 0;
    final DateTime started = _now();
    // Why the last round failed: a retry in flight keeps saying it, so the
    // words do not alternate on every attempt.
    ErrorCopy? lastProblem;
    while (_live(generation)) {
      _emit(ConnectionStatus(ConnectionPhase.connecting, attempt: attempt, problem: attempt > 0 ? lastProblem : null, hello: _hello));
      ErrorCopy? problem = await _round(generation);
      if (!firstRound.isCompleted) firstRound.complete();
      if (problem == null) {
        final Completer<void>? lost = _lost;
        if (lost == null) break;
        await lost.future;
        _lost = null;
        if (!_live(generation)) break;
        if (!_streamRefused) {
          attempt = 0;
          lastProblem = null;
          if (!_onPurpose) {
            final (Duration least, Duration most) = returnPause;
            await _pause(least + (most - least) * _chance());
          }
          _onPurpose = false;
          continue;
        }
        // Refused right after opening: counts as a failed attempt.
        _streamRefused = false;
        problem = _status.problem;
      }
      if (!_live(generation)) break;
      attempt++;
      final Duration backoff = reconnectDelay(attempt, away: _now().difference(_lastOnline ?? started), visible: visible());
      final Duration? hinted = _refusedWait;
      _refusedWait = null;
      final Duration wait = hinted != null && hinted > backoff ? hinted : backoff;
      lastProblem = problem;
      _emit(ConnectionStatus(ConnectionPhase.reconnecting, attempt: attempt, retryAt: _now().add(wait), problem: problem, hello: _hello));
      await _pause(wait);
    }
    if (!firstRound.isCompleted) firstRound.complete();
    if (generation != _generation) return;
    _running = false;
    await _unpark();
  }

  /// Waits for [wait], for [retryNow] or for the server to be back on the
  /// parked relay path.
  Future<void> _pause(Duration wait) async {
    final Completer<void> wake = Completer<void>();
    _wake = wake;
    await Future.any(<Future<void>>[
      delay(wait),
      wake.future,
      if (_parked case final RelayLink parked) parked.serverBack,
    ]);
    _wake = null;
  }

  /// Tries every path at the same time. Returns null once one is online, or
  /// when nothing more is to be tried; else why none is.
  Future<ErrorCopy?> _round(int generation) async {
    final PathRace race = _race = PathRace();
    // A relay session probes the direct path at once unless it was just lost
    // or this round saw it fail.
    bool directFailed = _lostPath == ConnectionPath.direct;
    _lostPath = null;
    final List<ErrorCopy> problems = <ErrorCopy>[];
    Future<void> direct = Future<void>.value();
    if (_profile.directUrl case final String url) {
      direct = _attempt(race, ConnectionPath.direct, url).then((ErrorCopy? problem) {
        if (problem == null) return;
        problems.add(problem);
        directFailed = true;
      });
    }
    Future<void> relay = Future<void>.value();
    if (_profile.relayUrl case final String url) {
      relay = _relayAttempt(race, url, direct).then((ErrorCopy? problem) {
        if (problem != null) problems.add(problem);
      });
    }
    await Future.any(<Future<void>>[
      race.over,
      Future.wait(<Future<void>>[direct, relay]),
    ]);
    race.end();
    if (race.won) {
      if (_transport?.path == ConnectionPath.relay && _profile.directUrl != null) {
        unawaited(_probeLoop(_session, _profile.directUrl!, atOnce: !directFailed));
      }
      return null;
    }
    if (!_live(generation) || problems.isEmpty) return null;
    final Iterable<ErrorCopy> answered = problems.where((ErrorCopy problem) => !_noAnswer.contains(problem));
    // Both paths silent points at the server, not at either path.
    if (answered.isEmpty) return _silence(problems.length > 1 ? transportCopy('no-answer') : problems.single);
    final Iterable<ErrorCopy> refused = answered.where(_refusals.contains);
    if (refused.length == problems.length) {
      _running = false;
      _emit(ConnectionStatus(ConnectionPhase.refused, problem: refused.first));
      return null;
    }
    // A server that answered and refused this page's address comes first: it
    // names the setting to change.
    return answered.firstWhere(
      (ErrorCopy problem) => identical(problem, serverErrorCopy['origin-not-allowed']),
      orElse: () => refused.firstOrNull ?? answered.last,
    );
  }

  /// The relay's try. With the server away from the relay it goes on the
  /// moment the server is back, for as long as [other] is still trying.
  Future<ErrorCopy?> _relayAttempt(PathRace race, String url, Future<void> other) async {
    bool alone = false;
    final Future<void> left = other.then((void _) => alone = true);
    while (true) {
      final ErrorCopy? problem = await _attempt(race, ConnectionPath.relay, url);
      if (!identical(problem, transportCopy('server-offline'))) return problem;
      if (_parked case final RelayLink parked) {
        await Future.any(<Future<void>>[parked.serverBack, left, race.over]);
        if (!alone && !race.isOver && !parked.isClosed) continue;
      }
      return problem;
    }
  }

  /// One path of a round: opens, proves the server, and becomes the session
  /// when its turn comes. Returns the problem, or null once online or when
  /// another path won.
  Future<ErrorCopy?> _attempt(PathRace race, ConnectionPath path, String url) async {
    ServerTransport? opened;
    try {
      final Future<void> budget = delay(handshakeTimeout);
      final ServerTransport transport = opened = _takeParked(path) ?? await race.open(open(path, url), path, budget);
      if (transport case final RelayLink relay when !relay.serverOnline) {
        // The relay is up and the server is not on it: keep the relay open
        // and hear the moment it comes back.
        await _unpark();
        _parked = transport;
        return transportCopy('server-offline');
      }
      final (ApiResponse hello, bool proven) = await race.within(greetServer(transport, _profile.fingerprint), path, budget, silent: 'timeout');
      final Object? body = hello.body;
      if (!hello.ok || body is! Map<String, Object?>) return hello.problem;
      if (!proven) return transportCopy('wrong-server');
      if (!speaksProtocol(body)) return serverCopy('unsupported-protocol');
      return await race.turn(() => _goOnline(race, transport, body));
    } on TransportFailure catch (failure) {
      return failure.copy;
    } on Object {
      // A malformed answer or a bug: reported like a dropped path, then retried.
      return transportCopy('dropped');
    } finally {
      if (!identical(opened, _transport) && !identical(opened, _parked)) await opened?.close();
    }
  }

  /// Asks for the capabilities with the token, opens the event stream on a
  /// proven path and makes it the session.
  Future<ErrorCopy?> _goOnline(PathRace race, ServerTransport transport, Map<String, Object?> hello) async {
    final ConnectionPath path = transport.path;
    final Future<void> budget = delay(handshakeTimeout);
    final ApiResponse capabilities = await race.within(transport.send(_authorized(const ApiRequest('GET', '/v1/capabilities'))), path, budget, silent: 'timeout');
    if (!capabilities.ok) {
      _refusedWait = capabilities.retryAfter ?? _refusedWait;
      if (_tokenRefused(capabilities)) _hello = hello;
      return capabilities.problem;
    }
    final (EventSubscription, Map<String, Object?>) stream;
    try {
      stream = await race.within(
        _openStream(transport, (Map<String, Object?> event) => _deliver(path, event), (EventSubscription ended) => _streamEnded(transport, ended)),
        path,
        budget,
        silent: 'timeout',
        late: ((EventSubscription, Map<String, Object?>) late) => unawaited(late.$1.cancel()),
      );
    } on StreamRefused catch (refused) {
      _refusedWait = refused.retryAfter ?? _refusedWait;
      final ErrorCopy problem = _refusal(refused);
      if (tokenErrorCodes.contains(refused.code)) _needsPairing(problem);
      return problem;
    }
    final (EventSubscription subscription, Map<String, Object?> frame) = stream;
    _hello = hello;
    if (capabilities.body case final Map<String, Object?> body) _capabilities = body;
    _transport = transport;
    _subscription = subscription;
    _lost = Completer<void>();
    _session++;
    _refusedWait = null;
    _onPurpose = false;
    _lastOnline = _now();
    race.win();
    unawaited(_unpark());
    _takeOpen(frame);
    _emit(ConnectionStatus(ConnectionPhase.online, path: path, hello: _hello));
    return null;
  }

  /// Path failures that mean nothing answered at all.
  static final Set<ErrorCopy> _noAnswer = Set<ErrorCopy>.identity()
    ..addAll(<ErrorCopy>[
      for (final String code in const <String>['unreachable', 'timeout', 'relay-unreachable', 'server-offline', 'server-left', 'lost']) transportCopy(code),
    ]);

  /// Answers no retry changes.
  static final Set<ErrorCopy> _refusals = Set<ErrorCopy>.identity()..addAll(<ErrorCopy>[transportCopy('wrong-server'), serverCopy('unsupported-protocol')]);
}
