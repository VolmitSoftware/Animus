import 'dart:convert';

import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/services/server/pairing.dart';
import 'package:test/test.dart';

import '../tool/fake_server/api.dart';
import '../tool/fake_server/events.dart';
import '../tool/fake_server/identity.dart';
import '../tool/fake_server/protocol.dart';
import '../tool/fake_server/tokens.dart';

/// The pairing part of the fake server, asked without a port: it has to keep
/// to the contract that the plugin keeps to.
void main() {
  late FakeApi api;
  int counter = 0;

  Future<FakeResponse> call(String method, String path, {String? token, Object? body, int? count}) => api.handle(FakeRequest(
        transport: Transport.relay,
        method: method,
        target: path,
        headers: <String, String>{
          if (token != null) 'Authorization': 'Bearer $token',
          if (token != null && method != 'GET') 'X-Animus-Counter': '${count ?? ++counter}',
        },
        body: body,
      ));

  void expectMessage(String definition, Object? body) =>
      expect(SharedSchemas.embedded.validateMessage(definition, jsonDecode(jsonEncode(body))), isEmpty, reason: '$definition: ${jsonEncode(body)}');

  Future<Map<String, Object?>> pair({List<String>? scopes, List<String> folders = const <String>[]}) async {
    final Pairing pairing = api.tokens.pair(scopes: scopes, folders: folders, label: 'laptop');
    final FakeResponse answer = await call('POST', '/v1/pair', body: <String, Object?>{'tokenId': pairing.tokenId, 'secret': pairing.secret});
    expect(answer.status, 200);
    expectMessage('pair-response', answer.body);
    return answer.body! as Map<String, Object?>;
  }

  setUp(() => api = FakeApi(const FakeSettings(dataDirectory: '../../schema/fixtures/export')));

  test('should put the scopes in every link and the folders only in a limited one', () {
    Map<String, Object?> payload(List<String> folders) {
      final String code = pairingCode(
        relayUrl: 'wss://relay.example.com',
        fingerprint: api.identity.fingerprint,
        serverKey: api.identity.serverKey,
        tokenId: 'tok_0001AbCd',
        secret: 'A' * 43,
        expiresAt: DateTime.utc(2030),
        scopes: defaultScopes,
        folders: folders.isEmpty ? null : folders,
      );
      expect(decodePairingCode(code, SharedSchemas.embedded).folders, folders.isEmpty ? isNull : folders);
      return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(code.substring(pairingPrefix.length))))) as Map<String, Object?>;
    }

    expect(payload(<String>[])['scopes'], defaultScopes);
    expect(payload(<String>[]).containsKey('folders'), isFalse);
    expect(payload(<String>['town'])['folders'], <String>['town']);
  });

  test('should pair with folders and a lifetime, and say the same of the token later', () async {
    final Map<String, Object?> paired = await pair(scopes: <String>['read', 'spawn'], folders: <String>['town']);
    expect(paired['folders'], <String>['town']);
    expect(paired['lifetimeSeconds'], 7 * 24 * 3600);
    final FakeResponse token = await call('GET', '/v1/token', token: paired['token']! as String);
    expect(token.status, 200);
    expectMessage('token-response', token.body);
    final Map<String, Object?> body = token.body! as Map<String, Object?>;
    expect(body['label'], 'laptop');
    expect(body['scopes'], <String>['read', 'spawn']);
    expect(body['folders'], <String>['town']);
    expect((await pair()).containsKey('folders'), isFalse);
  });

  test('should refuse an NPC of another folder as folder-denied', () async {
    final String token = (await pair(folders: <String>['town']))['token']! as String;
    final FakeResponse refused = await call('GET', '/v1/documents/npc/examples%2Fgreeter', token: token);
    expect(refused.status, 403);
    expectMessage('error-response', refused.body);
    expect(((refused.body! as Map<String, Object?>)['error']! as Map<String, Object?>)['code'], 'folder-denied');
  });

  test('should name the counter it has seen when it refuses one as replayed', () async {
    final String token = (await pair())['token']! as String;
    const Map<String, Object?> body = <String, Object?>{'documents': <Object?>[]};
    await call('POST', '/v1/validate', token: token, body: body, count: 7);
    final FakeResponse refused = await call('POST', '/v1/validate', token: token, body: body, count: 7);
    expectMessage('error-response', refused.body);
    expect(((refused.body! as Map<String, Object?>)['error']! as Map<String, Object?>)['counter'], 7);
  });

  test('should start every event stream with an open frame', () async {
    final Map<String, Object?> paired = await pair();
    final List<Map<String, Object?>> frames = <Map<String, Object?>>[];
    final EventsOpened opened = api.openEvents(
      FakeRequest(transport: Transport.relay, method: 'GET', target: '/v1/events', headers: <String, String>{'Authorization': 'Bearer ${paired['token']}'}),
      StreamPath.relay,
      frames.add,
      () {},
    );
    expect(opened.open, isTrue);
    opened.greet!();
    expectMessage('event', frames.single);
    expect(frames.single['type'], 'open');
    expect(frames.single['tokenId'], paired['tokenId']);
    expect(frames.single['scopes'], paired['scopes']);
    opened.remove!();
  });

  test('should end a token on DELETE /v1/token, and answer the same the second time', () async {
    final String token = (await pair())['token']! as String;
    expect((await call('DELETE', '/v1/token', token: token)).status, 204);
    expect((await call('DELETE', '/v1/token', token: token)).status, 204);
    expect((await call('GET', '/v1/token', token: token)).status, 401);
  });
}
