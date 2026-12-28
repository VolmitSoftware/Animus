part of 'server_connection.dart';

/// The open session: its event stream and requests, the probes of the direct
/// path beside it, and how it ends.
extension _ConnectionSession on ServerConnection {
  /// Opens the event stream on [transport] and waits for its `open` frame.
  /// Every later frame goes to [deliver]. Throws [StreamRefused] when the
  /// stream closed first.
  Future<(EventSubscription, Map<String, Object?>)> _openStream(
    ServerTransport transport,
    void Function(Map<String, Object?> event) deliver,
    void Function(EventSubscription subscription) ended,
  ) async {
    final EventSubscription subscription = await transport.subscribe(token!.token);
    final Completer<Map<String, Object?>> first = Completer<Map<String, Object?>>();
    subscription.events.listen(
      (Map<String, Object?> event) {
        if (!first.isCompleted) {
          if (event['type'] == 'open') {
            first.complete(event);
            return;
          }
          if (event['type'] == 'closing') return;
        }
        deliver(event);
      },
      onError: (Object _) {},
      onDone: () {
        if (first.isCompleted) {
          ended(subscription);
          return;
        }
        // A reason is a code, or a status and a code ("4401 token-revoked").
        final List<String> words = (subscription.closeReason ?? 'stream-closed').split(' ');
        first.completeError(StreamRefused(words.length > 1 ? (int.tryParse(words.first) ?? 0) % 4000 : 0, words.last));
      },
    );
    try {
      return (subscription, await first.future);
    } on Object {
      await subscription.cancel();
      rethrow;
    }
  }

  /// The `open` frame moves the token's expiry and scopes.
  void _takeOpen(Map<String, Object?> frame) {
    final ServerToken? current = token;
    if (current == null) return;
    final Object? scopes = frame['scopes'];
    final ServerToken next = token = current.copyWith(
      expiresAt: DateTime.tryParse('${frame['expiresAt']}')?.toUtc(),
      scopes: scopes is List<Object?> ? <String>[for (final Object? scope in scopes) if (scope is String) scope] : null,
    );
    if (!_silent) _tokens.add(next);
  }

  void _deliver(ConnectionPath from, Map<String, Object?> event) {
    if (_silent) return;
    final EventOverlap? overlap = _overlap;
    if (overlap != null && !overlap.accept(from, event)) return;
    _events.add(event);
  }

  /// Probes the direct path with backoff for as long as [session] is the
  /// relay session, and switches to it once a probe succeeds. With [atOnce]
  /// the first probe goes without a wait and does not count as a failure.
  Future<void> _probeLoop(int session, String url, {bool atOnce = false}) async {
    int failures = 0;
    bool wait = !atOnce;
    while (_running && _session == session) {
      final bool counted = wait;
      if (wait) {
        final Completer<void> wake = Completer<void>();
        _probeWake = wake;
        await Future.any(<Future<void>>[delay(probeIntervals[math.min(failures, probeIntervals.length - 1)]), wake.future]);
        if (identical(_probeWake, wake)) _probeWake = null;
        if (!_running || _session != session) return;
      }
      wait = true;
      if (await _probe(session, url)) return;
      if (counted) failures++;
    }
  }

  /// One probe of the direct path while the relay session [session] carries
  /// everything. Nothing it does touches the relay session: a failure closes
  /// only the probe's own transport. Returns whether the switch committed.
  ///
  /// The order keeps requests and events whole: hello must carry the pinned
  /// fingerprint and the server's proof, capabilities must accept the token,
  /// then the direct event stream opens (its `open` frame) beside the relay
  /// stream for [overlap]. Only when it is still open after that do new
  /// requests go direct and the relay stream close. Requests already sent
  /// over the relay keep their transport until they answer.
  Future<bool> _probe(int session, String url) async {
    final Future<void> budget = delay(handshakeTimeout);
    final PathRace race = PathRace();
    ServerTransport? direct;
    EventSubscription? stream;
    bool committed = false;
    final Completer<void> ended = Completer<void>();
    bool stale() => !_running || _session != session || token == null;
    try {
      final ServerTransport opened = direct = await race.open(open(ConnectionPath.direct, url), ConnectionPath.direct, budget);
      if (stale()) return false;
      final (ApiResponse hello, bool proven) = await race.within(greetServer(opened, _profile.fingerprint), ConnectionPath.direct, budget, silent: 'timeout');
      if (stale() || !proven) return false;
      final Map<String, Object?> body = hello.body! as Map<String, Object?>;
      if (!speaksProtocol(body)) return false;
      final ApiResponse capabilities =
          await race.within(opened.send(_authorized(const ApiRequest('GET', '/v1/capabilities'))), ConnectionPath.direct, budget, silent: 'timeout');
      if (stale() || !capabilities.ok) return false;
      final (EventSubscription subscription, Map<String, Object?> frame) = await race.within(
        _openStream(
          opened,
          (Map<String, Object?> event) => _deliver(ConnectionPath.direct, event),
          (EventSubscription subscription) {
            if (committed) {
              _streamEnded(opened, subscription);
            } else if (!ended.isCompleted) {
              ended.complete();
            }
          },
        ),
        ConnectionPath.direct,
        budget,
        silent: 'timeout',
        late: ((EventSubscription, Map<String, Object?>) late) => unawaited(late.$1.cancel()),
      );
      stream = subscription;
      if (stale()) return false;
      final EventOverlap overlapping = _overlap = EventOverlap();
      final Completer<void> sessionEnded = _overlapEnds = Completer<void>();
      await Future.any(<Future<void>>[delay(overlap), ended.future, sessionEnded.future]);
      if (identical(_overlapEnds, sessionEnded)) _overlapEnds = null;
      if (ended.isCompleted || stale()) {
        if (identical(_overlap, overlapping)) _overlap = null;
        return false;
      }
      committed = true;
      _commit(opened, subscription, body, capabilities, frame, overlapping);
      return true;
    } on Object {
      return false;
    } finally {
      if (!committed) {
        await stream?.cancel();
        await direct?.close();
      }
    }
  }

  void _commit(ServerTransport direct, EventSubscription stream, Map<String, Object?> hello, ApiResponse capabilities, Map<String, Object?> frame,
      EventOverlap overlapping) {
    final ServerTransport? relay = _transport;
    final EventSubscription? relayStream = _subscription;
    _transport = direct;
    _subscription = stream;
    _hello = hello;
    if (capabilities.body case final Map<String, Object?> body) _capabilities = body;
    _takeOpen(frame);
    _session++;
    _emit(ConnectionStatus(ConnectionPhase.online, path: ConnectionPath.direct, hello: _hello));
    unawaited(relayStream?.cancel());
    if (relay != null) {
      _retired.add(relay);
      _closeIfIdle(relay);
    }
    // Relay frames can trail the direct ones; keep matching them for one
    // more overlap so a late direct copy of a relay event is still dropped.
    unawaited(delay(overlap).then((void _) {
      if (identical(_overlap, overlapping)) _overlap = null;
    }));
  }

  void _closeIfIdle(ServerTransport transport) {
    if ((_inFlight[transport] ?? 0) > 0 || !_retired.remove(transport)) return;
    unawaited(transport.close());
  }

  void _streamEnded(ServerTransport transport, EventSubscription subscription) {
    if (!identical(_subscription, subscription)) return;
    // A reason is a code, or a status and a code ("4429 rate-limited"): match whole words,
    // so "rate-limited" is not read as the closing reason "limit".
    final List<String> words = (subscription.closeReason ?? '').split(' ');
    final String? tokenCode = tokenErrorCodes.where(words.contains).firstOrNull;
    if (tokenCode != null) {
      _needsPairing(serverCopy(tokenCode));
      return;
    }
    final String? closing = closingCopy.keys.where(words.contains).firstOrNull;
    final String code = words.last;
    // A direct stream closed with 4000 + status carries a server error code;
    // the relay closes with its own codes.
    final ErrorCopy? refused = closing == null && transport.path == ConnectionPath.direct ? serverErrorCopy[code] : null;
    if (refused != null || (closing == null && _relayRefusals.contains(code))) _streamRefused = true;
    _connectionLost(transport.path, closing != null ? closingCopy[closing]! : refused ?? transportErrorCopy[code] ?? relayErrorCopy[code] ?? transportCopy('stream-closed'));
  }

  /// Relay close reasons that refuse the stream rather than lose the path.
  static const Set<String> _relayRefusals = <String>{'rate-limited', 'capacity'};

  void _needsPairing(ErrorCopy problem) {
    _running = false;
    endedToken = token?.tokenId ?? endedToken;
    token = null;
    _race?.end();
    unawaited(_drop());
    final Completer<void>? lost = _lost;
    if (lost != null && !lost.isCompleted) lost.complete();
    _emit(ConnectionStatus(ConnectionPhase.needsPairing, problem: problem, hello: _hello));
  }

  void _connectionLost(ConnectionPath path, ErrorCopy problem) {
    if (_transport == null || _transport!.path != path) return;
    _lostPath = path;
    _loss = problem;
    _lastOnline = _now();
    unawaited(_drop());
    _emit(ConnectionStatus(ConnectionPhase.reconnecting, path: path, problem: problem, hello: _hello));
    final Completer<void>? lost = _lost;
    if (lost != null && !lost.isCompleted) lost.complete();
  }

  bool _tokenRefused(ApiResponse response) {
    if (response.status != 401 || !tokenErrorCodes.contains(response.errorCode)) return false;
    _needsPairing(response.problem);
    return true;
  }

  ApiRequest _authorized(ApiRequest request) {
    final ServerToken? token = this.token;
    if (token == null) throw NotConnected(_status);
    final Map<String, String> headers = <String, String>{'Authorization': 'Bearer ${token.token}'};
    if (request.method != 'GET' && request.counted) {
      _counter = math.max(_counter + 1, _now().millisecondsSinceEpoch);
      headers[counterHeader] = '$_counter';
    }
    return request.withHeaders(headers);
  }

  /// Sends an [_authorized] request over the session.
  Future<ApiResponse> _send(ApiRequest request) async {
    final ServerTransport? transport = _transport;
    if (transport == null || _status.phase != ConnectionPhase.online) throw NotConnected(_status);
    _inFlight[transport] = (_inFlight[transport] ?? 0) + 1;
    try {
      final ApiResponse response = await transport.send(request);
      _tokenRefused(response);
      if (response.errorCode == 'rate-limited') _pacer.hold(response.retryAfter ?? const Duration(seconds: 1));
      return response;
    } on TransportFailure catch (failure) {
      if (identical(_transport, transport)) _connectionLost(transport.path, failure.copy);
      rethrow;
    } finally {
      final int left = _inFlight[transport]! - 1;
      if (left == 0) {
        _inFlight.remove(transport);
      } else {
        _inFlight[transport] = left;
      }
      _closeIfIdle(transport);
    }
  }
}

/// The words for a stream that closed before its `open` frame: the server's
/// own, or the path's.
ErrorCopy _refusal(StreamRefused refused) =>
    serverErrorCopy[refused.code] ?? transportErrorCopy[refused.code] ?? relayErrorCopy[refused.code] ?? serverCopy(refused.code, status: refused.status == 0 ? null : refused.status);
