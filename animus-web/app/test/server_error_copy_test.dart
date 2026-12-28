import 'package:animus_editor/logic/page/connection_words.dart';
import 'package:animus_editor/services/server/connection_status.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:animus_editor/services/server/scope_words.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:arcane_ui/workbench.dart' show WorkTone;
import 'package:test/test.dart';

import 'fixtures.dart';

List<String> _enum(Map<String, Object?> defs, List<String> path) {
  Object? node = defs;
  for (final String step in path) {
    node = (node! as Map<String, Object?>)[step];
  }
  return <String>[for (final Object? value in (node! as Map<String, Object?>)['enum']! as List<Object?>) value! as String];
}

void _sound(String code, ErrorCopy copy) {
  expect(copy.cause, endsWith('.'), reason: code);
  expect(copy.next, endsWith('.'), reason: code);
  expect(copy.text, isNot(contains('\u2014')), reason: code);
  expect(copy.text, isNot(contains('..')), reason: code);
}

void main() {
  final Map<String, Object?> defs = (readJson('editor-v1.schema.json')! as Map<String, Object?>)[r'$defs']! as Map<String, Object?>;

  test('every server error code has a cause and a next action', () {
    for (final String code in _enum(defs, <String>['error-code'])) {
      expect(serverErrorCopy.containsKey(code), isTrue, reason: 'no copy for $code');
      _sound(code, serverErrorCopy[code]!);
    }
  });

  test('every relay error code has a cause and a next action', () {
    for (final String code in _enum(defs, <String>['relay-error', 'properties', 'code'])) {
      expect(relayErrorCopy.containsKey(code), isTrue, reason: 'no copy for $code');
      _sound(code, relayErrorCopy[code]!);
    }
  });

  test('every closing reason has copy', () {
    final List<Object?> variants = (defs['event']! as Map<String, Object?>)['oneOf']! as List<Object?>;
    final Map<String, Object?> closing = variants
        .cast<Map<String, Object?>>()
        .firstWhere((Map<String, Object?> variant) => ((variant['properties']! as Map<String, Object?>)['type']! as Map<String, Object?>)['const'] == 'closing');
    for (final Object? reason in ((closing['properties']! as Map<String, Object?>)['reason']! as Map<String, Object?>)['enum']! as List<Object?>) {
      expect(closingCopy.containsKey(reason), isTrue, reason: 'no copy for $reason');
      _sound('$reason', closingCopy[reason]!);
    }
  });

  test('answers without an error body read by their status, never as a bare number', () {
    expect(serverCopy(null, status: 503).text, serverErrorCopy['busy']!.text);
    expect(serverCopy(null, status: 500).text, serverErrorCopy['internal']!.text);
    expect(serverCopy(null, status: 418).text, isNot(contains('418')));
    expect(serverCopy('no-such-code').text, isNot(contains('no-such-code')));
  });

  test('transport codes fall back to relay copy, then to a dropped connection', () {
    expect(transportCopy('capacity').text, relayErrorCopy['capacity']!.text);
    expect(transportCopy('server-offline').next, contains('/animus editor status'));
    expect(transportCopy('whatever').text, transportErrorCopy['dropped']!.text);
    for (final MapEntry<String, ErrorCopy> entry in transportErrorCopy.entries) {
      _sound(entry.key, entry.value);
    }
  });

  test('should name the missing permission and the pair command that keeps the token\'s own', () {
    final ErrorCopy copy = scopeMissingCopy('apply:commands', held: const <String>['read', 'spawn', 'apply:gui']);
    expect(copy.cause, 'This pairing lacks the Run commands permission.');
    expect(copy.next, 'Run /animus editor pair scopes=read,apply:gui,apply:commands,spawn and open the new link.');
    expect(copy.command, '/animus editor pair scopes=read,apply:gui,apply:commands,spawn', reason: 'the toast offers it to copy');
    expect(scopeMissingCopy('spawn', held: const <String>['read'], folders: const <String>['town']).command, '/animus editor pair scopes=read,spawn folders=town');
    _sound('scope-missing', copy);
  });

  test('should use the words of the server where it names the file, and its own command', () {
    const ApiResponse named = ApiResponse(403, <String, Object?>{
      'error': <String, Object?>{'code': 'scope-missing', 'message': 'shop town/market runs commands, so changing it needs apply:commands; pair with /animus editor pair scopes=...,apply:commands.', 'scope': 'apply:commands'},
    });
    final ErrorCopy copy = scopeMissingCopy(named.missingScope, held: const <String>['read'], said: named.serverMessage);
    expect(copy.cause, 'shop town/market runs commands, so changing it needs apply:commands.');
    expect(copy.command, '/animus editor pair scopes=read,apply:commands');
    expect(scopeMissingCopy('apply:commands', held: const <String>['read'], said: 'no').cause, 'This pairing lacks the Run commands permission.');
  });

  test('should keep both files of a sentence that names a second one', () {
    const String door = 'inventory shop:door gives args.item to inventory shop:prize, which runs commands or creates items or money, so changing it needs apply:commands';
    final ErrorCopy copy = scopeMissingCopy('apply:commands', held: const <String>['read'], said: '$door; pair with /animus editor pair scopes=...,apply:commands.');
    expect(copy.cause, '$door.');
    expect(copy.command, '/animus editor pair scopes=read,apply:commands');
  });

  test('should leave out of the pair command what a server grants by itself', () {
    final Map<String, Object?> pairing = (readJson('editor-v1.endpoints.json')! as Map<String, Object?>)['pairing']! as Map<String, Object?>;
    final List<String> usual = <String>[for (final Object? scope in pairing['defaultScopes']! as List<Object?>) scope! as String];
    expect(pairCommand(), '/animus editor pair');
    expect(pairCommand(scopes: usual), '/animus editor pair');
    expect(pairCommand(scopes: usual, folders: const <String>['guards', 'town/market']), '/animus editor pair folders=guards,town/market');
    expect(pairCommand(scopes: <String>[...usual, 'apply:commands']), contains('scopes='));
    expect(scopeWords.keys, _enum(defs, <String>['scope']), reason: 'every scope has its words, in the order of the schema');
  });

  test('should suggest no scopes when the server does not name the missing one', () {
    final ErrorCopy copy = scopeMissingCopy(null, held: const <String>['read', 'import', 'spawn']);
    expect(copy.text, serverErrorCopy['scope-missing']!.text);
    expect(copy.text, isNot(contains('scopes=')));
    expect(copy.text, isNot(contains('import')));
    expect(copy.command, isNull);
  });

  test('should name the scope without a command when the token\'s scopes are not known', () {
    final ErrorCopy copy = scopeMissingCopy('terrain');
    expect(copy.cause, 'This pairing lacks the See terrain permission.');
    expect(copy.text, isNot(contains('scopes=')));
  });

  test('should read the missing scope from a refusal\'s error detail', () {
    const ApiResponse named = ApiResponse(403, <String, Object?>{
      'error': <String, Object?>{'code': 'scope-missing', 'message': 'needs apply:commands', 'scope': 'apply:commands'},
    });
    const ApiResponse older = ApiResponse(403, <String, Object?>{'error': <String, Object?>{'code': 'scope-missing', 'message': 'no'}});
    expect(named.missingScope, 'apply:commands');
    expect(named.problem.cause, 'This pairing lacks the Run commands permission.');
    expect(older.missingScope, isNull);
    expect(older.problem.text, serverErrorCopy['scope-missing']!.text);
  });

  group('serverState', () {
    (String, WorkTone) of(ConnectionPhase phase, {int attempt = 0, bool probed = false}) => serverState(ConnectionStatus(phase, attempt: attempt, probed: probed));

    test('should have one word for every state', () {
      expect(of(ConnectionPhase.online), ('Online', WorkTone.success));
      expect(of(ConnectionPhase.connecting), ('Checking', WorkTone.accent));
      expect(of(ConnectionPhase.connecting, probed: true), ('Checking', WorkTone.accent));
      expect(of(ConnectionPhase.reconnecting), ('Not reachable', WorkTone.warning));
      expect(of(ConnectionPhase.offline, probed: true), ('Not reachable', WorkTone.warning));
      expect(of(ConnectionPhase.needsPairing), ('Pairing ended', WorkTone.problem));
      expect(of(ConnectionPhase.refused), ('Refused', WorkTone.problem));
      expect(of(ConnectionPhase.offline), ('Disconnected', WorkTone.neutral), reason: 'the person did it');
    });

    test('should not go back to Checking while a server stays away', () {
      expect(of(ConnectionPhase.connecting, attempt: 3), ('Not reachable', WorkTone.warning));
    });
  });

  group('stateReason', () {
    test('should say why, and when the next try is', () {
      final DateTime at = DateTime(2026, 1, 4, 14, 2, 10);
      expect(stateReason(ConnectionStatus(ConnectionPhase.reconnecting, problem: transportCopy('relay-unreachable'), retryAt: at)), 'Relay did not answer. Check your network. Next try at 14:02:10.');
      expect(stateReason(ConnectionStatus(ConnectionPhase.refused, problem: transportCopy('wrong-server'))), transportCopy('wrong-server').text);
    });

    test('should be empty where the word says it', () {
      expect(stateReason(const ConnectionStatus(ConnectionPhase.online)), isEmpty);
      expect(stateReason(const ConnectionStatus(ConnectionPhase.offline)), isEmpty);
      expect(stateReason(ConnectionStatus(ConnectionPhase.needsPairing, problem: serverCopy('token-expired'))), isEmpty);
    });
  });

  test('should name a server platform as its makers spell it', () {
    expect(platformName('paper'), 'Paper');
    expect(platformName('neoforge'), 'NeoForge');
    expect(platformName('Fabric'), 'Fabric');
    expect(platformName('custom'), 'Custom');
  });
}
