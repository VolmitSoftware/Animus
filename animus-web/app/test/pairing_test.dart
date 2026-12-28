import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/services/server/pairing.dart';
import 'package:animus_editor/services/server/server_pairing.dart';
import 'package:animus_editor/services/server/scope_words.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/services/server/transport.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import '../tool/fake_server/identity.dart';
import 'support/fake_transport.dart';

void main() {
  final SharedSchemas schemas = SharedSchemas.embedded;
  final Map<String, Object?> pairing = readFixture('editor/pairing.json')! as Map<String, Object?>;

  test('should decode every valid pairing fixture and pin its fingerprint', () {
    for (final Object? raw in pairing['valid']! as List<Object?>) {
      final Map<String, Object?> entry = raw! as Map<String, Object?>;
      final Map<String, Object?> payload = entry['payload']! as Map<String, Object?>;
      final PairingPayload decoded = decodePairingCode(entry['code']! as String, schemas);
      expect(decoded.fingerprint, payload['fingerprint']);
      expect(decoded.directUrl, payload['directUrl']);
      expect(decoded.relayUrl, payload['relayUrl']);
      expect(decoded.scopes, payload['scopes']);
      expect(decoded.folders, payload['folders'], reason: 'null reaches every folder');
      expect(decoded.serverId, (payload['fingerprint']! as String).substring(7, 23));
    }
  });

  test('should refuse every invalid pairing fixture', () {
    for (final Object? raw in pairing['invalid']! as List<Object?>) {
      final Map<String, Object?> entry = raw! as Map<String, Object?>;
      expect(() => decodePairingCode(entry['code']! as String, schemas), throwsA(isA<PairingCodeError>()), reason: '${entry['reason']}');
    }
  });

  test('should take the code out of a pasted link', () {
    expect(extractPairingCode('  https://animus.volmitsoftware.com/#/pair/ANM1.abc  '), 'ANM1.abc');
    expect(extractPairingCode('ANM1.abc'), 'ANM1.abc');
  });

  test('should accept a loopback ws relay and refuse a remote one', () {
    expect(schemas.validateMessage('pairing-payload', _payload('ws://127.0.0.1:9797')), isEmpty);
    expect(schemas.validateMessage('pairing-payload', _payload('ws://relay.example.net')), isNotEmpty);
  });

  test('should exchange the secret for a token over the first path with the pinned fingerprint', () async {
    final FakeNetwork network = FakeNetwork(serverHandler(rest: (ApiRequest request) {
      if (request.path != '/v1/pair') return const ApiResponse(404, null);
      return const ApiResponse(200, <String, Object?>{
        'token': 'anm_tok_0001AbCd.ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
        'tokenId': 'tok_0001AbCd',
        'scopes': <Object?>['read', 'validate'],
        'folders': <Object?>['town'],
        'expiresAt': '2026-11-11T12:00:00Z',
        'lifetimeSeconds': 604800,
        'fingerprint': fakeFingerprint,
        'admin': '0000000a-0000-4000-8000-0000000000b2',
      });
    }));
    final PairingPayload payload = fakePayload(relayUrl: 'ws://127.0.0.1:9797');
    final (ServerToken token, String? _) = await pairServer(payload, network.open, client: 'test');
    expect(token.tokenId, 'tok_0001AbCd');
    expect(token.has('validate'), isTrue);
    expect(token.folders, <String>['town']);
    expect(token.lifetime, const Duration(days: 7));
    final ServerToken kept = ServerToken.fromJson(token.toJson())!;
    expect(kept.folders, token.folders);
    expect(kept.lifetime, token.lifetime);
    expect(token.admin, '0000000a-0000-4000-8000-0000000000b2', reason: 'the pairing player owns NPCs made here');
    expect(ServerToken.fromJson(token.toJson())!.admin, token.admin, reason: 'kept with the stored token');
    expect(network.sent.last.$2.body, containsPair('secret', payload.secret));
  });

  test('should refuse to pair with a server that answers with another fingerprint', () async {
    final FakeNetwork network = FakeNetwork(serverHandler(fingerprint: 'sha256:${'1' * 64}'));
    final PairingPayload payload = decodePairingCode(((pairing['valid']! as List<Object?>)[0]! as Map<String, Object?>)['code']! as String, schemas);
    await expectLater(pairServer(payload, network.open), throwsA(isA<PairingRefused>()));
    expect(network.sent.where((( ConnectionPath, ApiRequest) sent) => sent.$2.path == '/v1/pair'), isEmpty);
  });

  group('ServerProfileStore', () {
    const ServerProfile remembered = ServerProfile(fingerprint: fakeFingerprint, serverKey: fakeServerKey, name: 'Town', relayUrl: 'wss://relay', remember: true);
    final ServerToken token = ServerToken(token: 'anm_x.y', tokenId: 'x', scopes: const <String>['read'], expiresAt: DateTime.utc(2030));

    test('should keep a remembered token in local storage and a session token only in the session', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      final ServerProfileStore store = ServerProfileStore(local: local, session: MemoryKeyValueStore());
      store.save(<ServerProfile>[remembered]);
      store.saveToken(remembered, token);
      final ServerProfileStore reopened = ServerProfileStore(local: local, session: MemoryKeyValueStore());
      expect(reopened.token(reopened.load().single)!.tokenId, 'x');
      final ServerProfile forgetful = remembered.copyWith(remember: false);
      store.save(<ServerProfile>[forgetful]);
      store.saveToken(forgetful, token);
      final ServerProfileStore later = ServerProfileStore(local: local, session: MemoryKeyValueStore());
      expect(later.token(later.load().single), isNull);
      expect(store.token(forgetful), isNotNull);
    });

    test('should drop a stored profile whose key does not hash to its fingerprint', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore()
        ..write(ServerProfileStore.profilesKey, '[{"fingerprint":"sha256:${'0' * 64}","serverKey":"$fakeServerKey","name":"Evil"}]');
      expect(ServerProfileStore(local: local, session: MemoryKeyValueStore()).load(), isEmpty);
    });

    test('should keep what the pairing allowed, for the command of the next one', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      const ServerProfile limited = ServerProfile(
        fingerprint: fakeFingerprint,
        serverKey: fakeServerKey,
        name: 'Town',
        directUrl: 'https://a',
        label: 'laptop',
        client: 'Chrome on macOS',
        scopes: <String>['read', 'apply:npcs'],
        folders: <String>['town/market'],
      );
      ServerProfileStore(local: local, session: MemoryKeyValueStore()).save(const <ServerProfile>[limited]);
      final ServerProfile read = ServerProfileStore(local: local, session: MemoryKeyValueStore()).load().single;
      expect(read.toJson(), limited.toJson());
      expect(pairCommand(scopes: read.scopes, folders: read.folders), '/animus editor pair scopes=read,apply:npcs folders=town/market');
      expect(remembered.folders, isNull, reason: 'every folder');
    });

    test('should move a token between the browser and the tab, never keep it in both', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore(), session = MemoryKeyValueStore();
      final ServerProfileStore store = ServerProfileStore(local: local, session: session)..saveToken(remembered, token);
      expect((local.values.length, session.values.length), (1, 0));
      store.saveToken(remembered.copyWith(remember: false), token);
      expect((local.values.length, session.values.length), (0, 1));
    });

    test('should remove only the token that ended', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      final ServerProfileStore store = ServerProfileStore(local: local, session: MemoryKeyValueStore())..saveToken(remembered, token);
      store.forgetToken(remembered, 'older');
      expect(store.token(remembered)?.tokenId, 'x', reason: 'another tab paired again since');
      store.forgetToken(remembered, 'x');
      expect(store.token(remembered), isNull);
    });

    test('should hear that another tab changed a token', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore();
      final ServerProfileStore store = ServerProfileStore(local: local, session: MemoryKeyValueStore());
      int heard = 0;
      store.tokenChanges.listen((void _) => heard++);
      local.writeFromOtherTab(ServerProfileStore.tokenKey(remembered.id), '{}');
      expect(heard, 1);
      local.writeFromOtherTab('animus.theme', 'dark');
      expect(heard, 1);
    });

    test('should keep a forgotten pairing where its token was until the server ended it', () {
      final MemoryKeyValueStore local = MemoryKeyValueStore(), session = MemoryKeyValueStore();
      final ServerProfileStore store = ServerProfileStore(local: local, session: session)..keepLeaving(remembered, token);
      expect((local.values.length, session.values.length), (1, 0));
      final (ServerProfile left, ServerToken ends) = store.leaving().single;
      expect((left.id, ends.token), (remembered.id, 'anm_x.y'));
      store.dropLeaving('other');
      expect(store.leaving(), hasLength(1));
      store.dropLeaving('x');
      expect(local.values, isEmpty);
      store.keepLeaving(remembered.copyWith(remember: false), token);
      expect((local.values.length, session.values.length), (0, 1), reason: 'a token of this tab does not outlive it');
    });
  });
}

Map<String, Object?> _payload(String relayUrl) => <String, Object?>{
      'v': 1,
      'relayUrl': relayUrl,
      'fingerprint': fakeFingerprint,
      'serverKey': fakeServerKey,
      'tokenId': 'tok_0001AbCd',
      'secret': 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM',
      'expiresAt': '2026-11-04T12:10:00Z',
      'scopes': const <String>['read'],
    };
