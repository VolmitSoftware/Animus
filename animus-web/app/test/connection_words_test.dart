import 'package:animus_editor/logic/page/connection_words.dart';
import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:test/test.dart';

void main() {
  test('should have one word for every way a server can stand', () {
    final Map<ConnectionStatus, (String, String)> said = <ConnectionStatus, (String, String)>{
      const ConnectionStatus(ConnectionPhase.connecting): ('Checking', 'Town is not reachable'),
      const ConnectionStatus(ConnectionPhase.connecting, attempt: 1): ('Not reachable', 'Town is not reachable'),
      const ConnectionStatus(ConnectionPhase.reconnecting, attempt: 1): ('Not reachable', 'Town is not reachable'),
      const ConnectionStatus(ConnectionPhase.offline, probed: true): ('Not reachable', 'Town is not reachable'),
      const ConnectionStatus(ConnectionPhase.offline): ('Disconnected', 'Town is disconnected'),
      const ConnectionStatus(ConnectionPhase.refused): ('Refused', 'Town refused the connection'),
    };
    for (final MapEntry<ConnectionStatus, (String, String)> each in said.entries) {
      expect((serverState(each.key).$1, awayLine('Town', each.key)), each.value);
    }
    expect(serverState(const ConnectionStatus(ConnectionPhase.online)).$1, 'Online');
    expect(serverState(const ConnectionStatus(ConnectionPhase.needsPairing)).$1, 'Pairing ended');
  });

  test('should give the reason and the next try only where the word leaves them open', () {
    final ConnectionStatus lost = ConnectionStatus(ConnectionPhase.reconnecting, problem: const ErrorCopy('Lost the connection.', 'Reconnecting.'), retryAt: DateTime(2026, 12, 27, 14, 2, 10));
    expect(stateReason(lost), 'Lost the connection. Reconnecting. Next try at 14:02:10.');
    expect(stateReason(const ConnectionStatus(ConnectionPhase.offline)), isEmpty);
    expect(stateReason(ConnectionStatus(ConnectionPhase.needsPairing, problem: lost.problem)), isEmpty);
  });
}
