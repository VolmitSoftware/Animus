import 'dart:async';

import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:animus_editor/services/server/server_connection.dart';
import 'package:animus_editor/services/server/server_pairing.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:test/test.dart';

import 'support/fake_transport.dart';

/// Both paths to a server set out together: the first that proves it wins.
void main() {
  late FakeNetwork network;
  late Waits waits;
  late ServerConnection connection;
  late double chance;

  ServerConnection make({ServerProfile server = profile, TransportFactory? open}) => ServerConnection(
        profile: server,
        token: token,
        open: open ?? network.open,
        delay: waits.call,
        handshakeTimeout: handshakeBudget,
        visible: () => true,
        chance: () => chance,
      );

  setUp(() {
    network = FakeNetwork(serverHandler());
    waits = Waits();
    chance = 0;
    connection = make();
  });

  tearDown(() async => connection.dispose());

  group('connecting', () {
    test('should not wait for an address that does not answer', () async {
      network.silent.add(ConnectionPath.direct);
      await connection.connect();
      expect(connection.status.path, ConnectionPath.relay);
      expect(network.opened.take(2), <ConnectionPath>[ConnectionPath.direct, ConnectionPath.relay]);
    });

    test('should not wait for a relay that does not answer', () async {
      network.silent.add(ConnectionPath.relay);
      await connection.connect();
      expect(connection.status.path, ConnectionPath.direct);
    });

    test('should close the path that came second, send it no token and open one stream', () async {
      await connection.connect();
      await settle();
      final ConnectionPath won = connection.status.path!;
      expect(network.streams, hasLength(1));
      for (final FakeTransport transport in network.transports) {
        expect(transport.closed, transport.path != won);
      }
      expect(network.sentTo('/v1/capabilities').map(((ConnectionPath, ApiRequest) sent) => sent.$1), <ConnectionPath>[won]);
    });

    test('should close a path that opens after the other has won', () async {
      final Completer<void> opens = Completer<void>();
      connection = make(open: (ConnectionPath path, String url) async {
        if (path == ConnectionPath.relay) await opens.future;
        return network.open(path, url);
      });
      await connection.connect();
      opens.complete();
      await settle();
      expect(network.transportOn(ConnectionPath.relay).closed, isTrue);
      expect(connection.status.path, ConnectionPath.direct);
    });

    test('should go on over the relay when the address belongs to another server', () async {
      network.pathHandlers[ConnectionPath.direct] = serverHandler(fingerprint: 'sha256:${'0' * 64}');
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.online);
      expect(connection.status.path, ConnectionPath.relay);
    });

    test('should keep trying when one path has another server and the other is silent', () async {
      network.pathHandlers[ConnectionPath.direct] = serverHandler(fingerprint: 'sha256:${'0' * 64}');
      network.down.add(ConnectionPath.relay);
      await connection.connect();
      expect(connection.status.phase, ConnectionPhase.reconnecting);
      expect(connection.status.problem, transportCopy('wrong-server'));
    });

    test('should name the address that the server refuses before a silent relay', () async {
      network.pathHandlers[ConnectionPath.direct] = (ApiRequest request) => const ApiResponse(403, <String, Object?>{
            'error': <String, Object?>{'code': 'origin-not-allowed', 'message': 'no'}
          });
      network.serverOnRelay = false;
      await connection.connect();
      expect(connection.status.problem, serverCopy('origin-not-allowed'));
    });

    test('should open the stream over the second path when the first refuses it', () async {
      network.closeBeforeOpen[ConnectionPath.direct] = 'busy';
      await connection.connect();
      expect(connection.status.path, ConnectionPath.relay);
      expect(network.streams.map(((ConnectionPath, FakeSubscription) stream) => stream.$1), <ConnectionPath>[ConnectionPath.direct, ConnectionPath.relay]);
    });

    test('should go online the moment the server is back on the relay though its address is silent', () async {
      network.silent.add(ConnectionPath.direct);
      network.serverOnRelay = false;
      final Future<void> round = connection.connect();
      await settle();
      expect(connection.status.phase, ConnectionPhase.connecting);
      network.serverReturns();
      await round;
      expect(connection.status.path, ConnectionPath.relay);
      expect(network.opened.where((ConnectionPath path) => path == ConnectionPath.relay), hasLength(1), reason: 'the open relay connection goes on');
    });

    test('should ask the address again at once when the relay was only quicker', () async {
      final Completer<void> slow = Completer<void>();
      network.gate = (ConnectionPath path, ApiRequest request) => path == ConnectionPath.direct && !slow.isCompleted ? slow.future : Future<void>.value();
      await connection.connect();
      expect(connection.status.path, ConnectionPath.relay);
      slow.complete();
      await settle();
      waits.release(connection.overlap);
      await settle();
      expect(connection.status.path, ConnectionPath.direct);
    });

    test('should close both paths when the connection is not wanted any more', () async {
      network.gate = (ConnectionPath path, ApiRequest request) => Completer<void>().future;
      final Future<void> round = connection.connect();
      await settle();
      expect(network.transports, hasLength(2));
      await connection.disconnect();
      await round;
      await settle();
      expect(network.transports.every((FakeTransport transport) => transport.closed), isTrue);
      expect(connection.status.phase, ConnectionPhase.offline);
    });
  });

  group('after a loss', () {
    Future<Duration> waitAfterLoss(double by, {ServerProfile server = relayOnly}) async {
      chance = by;
      connection = make(server: server);
      await connection.connect();
      await network.transports.last.close();
      await settle();
      expect(connection.status.phase, ConnectionPhase.reconnecting);
      return waits.durations.single;
    }

    test('should wait 0.2 to 1 second by chance before the first try, on either path', () async {
      for (final ServerProfile server in <ServerProfile>[relayOnly, directOnly]) {
        expect(await waitAfterLoss(0, server: server), const Duration(milliseconds: 200));
        waits.releaseAll();
        await settle();
        expect(connection.status.phase, ConnectionPhase.online);
        expect(await waitAfterLoss(1, server: server), const Duration(seconds: 1));
        waits.releaseAll();
        await connection.dispose();
      }
    });

    test('should wait the growing pauses after that try', () async {
      await waitAfterLoss(0.5);
      network.down.add(ConnectionPath.relay);
      waits.releaseAll();
      await settle();
      expect(waits.durations, <Duration>[const Duration(seconds: 1)]);
      waits.releaseAll();
      await settle();
      waits.releaseAll();
      await settle();
      expect(waits.durations, <Duration>[const Duration(seconds: 2)]);
    });

    test('should try at once when asked during the wait', () async {
      await waitAfterLoss(1);
      connection.retryNow();
      await settle();
      expect(connection.status.phase, ConnectionPhase.online);
    });
  });

  group('pairing', () {
    setUp(() => network.handler = serverHandler(rest: (ApiRequest request) => pairAnswer()));

    Future<void> pair() => pairServer(fakePayload(directUrl: 'http://127.0.0.1:9797', relayUrl: 'ws://127.0.0.1:9797'), network.open);

    test('should not wait for an address that does not answer', () async {
      network.silent.add(ConnectionPath.direct);
      await pair();
      expect(network.sentTo('/v1/pair').single.$1, ConnectionPath.relay);
    });

    test('should send the secret over one path and close both', () async {
      await pair();
      await settle();
      expect(network.sentTo('/v1/pair'), hasLength(1));
      expect(network.transports.every((FakeTransport transport) => transport.closed), isTrue);
    });

    test('should send the secret over the second path when the first breaks', () async {
      network.pathHandlers[ConnectionPath.direct] = serverHandler(rest: (ApiRequest request) => throw const TransportFailure(ConnectionPath.direct, 'dropped'));
      await pair();
      expect(network.sentTo('/v1/pair').map(((ConnectionPath, ApiRequest) sent) => sent.$1), <ConnectionPath>[ConnectionPath.direct, ConnectionPath.relay]);
    });
  });
}
