// The plain-Dart parts of the start page, the pair page and the Review
// sheet: the Continue list, pairing problems, permissions
// in words, change lines and discards.
import 'package:animus_editor/logic/change_sets.dart';
import 'package:animus_editor/logic/page/compare_rows.dart';
import 'package:animus_editor/logic/page/pair_text.dart';
import 'package:animus_editor/logic/page/start_rows.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/model/server_binding.dart';
import 'package:animus_editor/services/server/error_copy.dart';
import 'package:animus_editor/services/server/scope_words.dart';
import 'package:animus_editor/services/server/server_pairing.dart';
import 'package:animus_editor/services/server/server_profiles.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:test/test.dart';

ServerProfile server(String name, String hex) =>
    ServerProfile(fingerprint: 'sha256:${hex * 64}'.substring(0, 'sha256:'.length + 64), serverKey: 'key', name: name, directUrl: 'http://127.0.0.1:9797');

void main() {
  group('continueRows', () {
    test('should list each paired server once, with its workspace, before local workspaces', () {
      final ServerProfile town = server('Town', 'a');
      final ServerProfile hub = server('Hub', 'b');
      final List<WorkspaceSummary> workspaces = <WorkspaceSummary>[
        WorkspaceSummary('server-${town.id}', 'Town', 3, 1169, serverId: town.id),
        const WorkspaceSummary('local-1', 'Examples', 1, 25),
        const WorkspaceSummary('server-gone', 'Old server', 1, 4, serverId: 'gone'),
      ];
      final List<ContinueRow> rows = continueRows(<ServerProfile>[town, hub], workspaces);
      expect(rows.map((ContinueRow row) => row.name), <String>['Town', 'Hub', 'Examples', 'Old server']);
      expect(rows[0].workspace?.documentCount, 1169);
      expect(rows[1].workspace, isNull, reason: 'a server paired but never opened still shows');
      expect(rows.where((ContinueRow row) => row.name == 'Town'), hasLength(1), reason: 'a server is never listed twice');
      expect(rows[3].orphan, isTrue);
      expect(rows[2].orphan, isFalse);
    });

    test('should count files in words', () {
      expect(documentsLine(1), '1 file');
      expect(documentsLine(496), '496 files');
    });
  });

  group('pairProblem', () {
    const String page = 'https://animus.example', local = 'http://127.0.0.1:9797';
    PairProblem of(PairingFailure failure, {String origin = page, String? direct}) => pairProblem(PairingRefused.because(failure), pageOrigin: origin, directUrl: direct);
    PairProblem code(String code, {String? direct}) => pairProblem(PairingRefused(code, transportCopy(code)), pageOrigin: page, directUrl: direct);

    test('should say in one sentence why there is no pairing', () {
      const Map<PairingFailure, String> titles = <PairingFailure, String>{
        PairingFailure.expired: 'This link expired.',
        PairingFailure.used: 'This link was already used.',
        PairingFailure.revoked: 'This link was revoked.',
        PairingFailure.unknown: 'The server does not know this link.',
        PairingFailure.originNotAllowed: 'The server does not accept this editor\'s address.',
        PairingFailure.localNetworkBlocked: 'The browser blocked the connection to your server.',
        PairingFailure.relayUnavailable: 'The server is not connected to the relay.',
        PairingFailure.relayUnreachable: 'The relay did not answer.',
        PairingFailure.unreachable: 'The server did not answer.',
        PairingFailure.wrongServer: 'A different server answered.',
      };
      for (final MapEntry<PairingFailure, String> each in titles.entries) {
        expect(of(each.key).title, each.value, reason: each.key.name);
      }
      expect(titles.keys.toSet(), PairingFailure.values.toSet()..remove(PairingFailure.other));
      expect(notALink.title, 'This is not a pairing link.');
    });

    test('should ask for a new link only when the link cannot work again', () {
      final Set<PairingFailure> spent = <PairingFailure>{for (final PairingFailure each in PairingFailure.values) if (of(each).newLink) each};
      expect(spent, <PairingFailure>{PairingFailure.expired, PairingFailure.used, PairingFailure.revoked, PairingFailure.unknown, PairingFailure.wrongServer});
      expect(notALink.newLink, isTrue);
      for (final PairingFailure each in spent) {
        expect(of(each).next, isEmpty, reason: 'the command and the field stand under it');
      }
    });

    test('should name the address of the page when the server refuses it', () {
      expect(of(PairingFailure.originNotAllowed).next, 'Add https://animus.example to allowedOrigins under [editor] in config.toml.');
    });

    test('should point at the browser when an https page gets no answer from a local server', () {
      for (final String silent in <String>['no-answer', 'unreachable', 'timeout', 'dropped']) {
        expect(code(silent, direct: local).title, 'The browser blocked the connection to your server.', reason: silent);
        expect(code(silent, direct: 'https://mc.example:9797').title, 'The server did not answer.', reason: silent);
        expect(code(silent).title, 'The server did not answer.', reason: silent);
      }
      expect(of(PairingFailure.unreachable, origin: 'http://127.0.0.1:8870', direct: local).title, 'The server did not answer.');
    });

    test('should name the page from disk as the cause when a server cannot be reached from it', () {
      for (final PairingFailure each in <PairingFailure>[PairingFailure.originNotAllowed, PairingFailure.unreachable, PairingFailure.relayUnavailable, PairingFailure.relayUnreachable, PairingFailure.localNetworkBlocked]) {
        final PairProblem problem = of(each, origin: 'file:///home/me/editor/index.html', direct: local);
        expect(problem.title, 'Servers do not accept an editor opened from disk.', reason: each.name);
        expect(problem.newLink, isFalse, reason: each.name);
      }
      expect(of(PairingFailure.used, origin: 'file:///home/me/editor/index.html').newLink, isTrue);
    });

    test('should say how long the server takes no other attempt', () {
      final PairProblem limit = pairProblem(PairingRefused('rate-limited', serverCopy('rate-limited'), retryAfter: const Duration(milliseconds: 41200)), pageOrigin: page);
      expect(limit.title, 'Too many pairing attempts.');
      expect(limit.next, 'Try again in 42 s.');
      expect(limit.wait, const Duration(milliseconds: 41200));
      expect(limit.newLink, isFalse);
    });

    test('should keep the words of the server for another refusal', () {
      final PairProblem other = pairProblem(PairingRefused('internal', serverCopy('internal')), pageOrigin: page);
      expect(other.title, serverCopy('internal').cause);
      expect(other.next, serverCopy('internal').next);
      expect(other.newLink, isFalse);
    });

    test('should name the browser for the server list', () {
      expect(browserName('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'), 'Chrome on macOS');
      expect(browserName('Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:132.0) Gecko/20100101 Firefox/132.0'), 'Firefox on Windows');
      expect(browserName('Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 Chrome/131.0 Safari/537.36 Edg/131.0'), 'Edge on Windows');
      expect(browserName('curl/8'), 'Browser');
    });
  });

  group('scopeSentences', () {
    test('should name every permission in words, unknown ones as they are', () {
      expect(scopeSentences(<String>['spawn', 'read', 'apply:gui', 'later:thing']), <String>['See files', 'Edit shops and GUIs', 'Spawn and despawn', 'later:thing']);
      expect(scopeWord('import'), 'Import');
    });
  });

  group('changeLine', () {
    DraftChange draft(DraftState state, {String? from}) => DraftChange('npc:town/baker', DocumentKind.npc, 'town/baker', state, null, from: from);

    test('should say what changed in a few words', () {
      expect(changeLine(draft(DraftState.created)), 'New');
      expect(changeLine(draft(DraftState.deleted)), 'Deleted');
      expect(changeLine(draft(DraftState.moved, from: 'baker')), 'Moved from baker');
      expect(changeLine(draft(DraftState.modified), base: <String, Object?>{'name': 'a', 'type': 'player'}, mine: <String, Object?>{'name': 'b', 'type': 'zombie'}),
          'Changed name and body');
      expect(changeLine(draft(DraftState.modified), base: <String, Object?>{'a': 1}, mine: <String, Object?>{'a': 2, 'skinLayers': 1, 'c': 1, 'd': 1}),
          'Changed a, c and 2 more');
      expect(fieldWord('skinLayers'), 'skin layers');
    });
  });

  group('discardOf', () {
    const ServerBase base = ServerBase(revision: 3, hash: 'sha256:x', path: 'npcs/town/baker.json', source: <String, Object?>{'name': 'Baker'});
    const ServerBinding binding = ServerBinding(serverId: 's', fingerprint: 'f', bases: <String, ServerBase>{'npc:town/baker': base});

    test('should put an edited or deleted document back as the server has it', () {
      for (final DraftState state in <DraftState>[DraftState.modified, DraftState.deleted]) {
        final List<DocumentChange>? changes = discardOf(DraftChange('npc:town/baker', DocumentKind.npc, 'town/baker', state, null), binding);
        expect(changes, hasLength(1));
        expect(changes!.single.source, contains('"Baker"'));
        expect(changes.single.path, 'npcs/town/baker.json');
      }
    });

    test('should remove a new document and move a moved one back', () {
      expect(discardOf(const DraftChange('npc:new', DocumentKind.npc, 'new', DraftState.created, null), binding)!.single.source, isNull);
      final List<DocumentChange> back = discardOf(const DraftChange('npc:market/baker', DocumentKind.npc, 'market/baker', DraftState.moved, null, from: 'town/baker'), binding)!;
      expect(back.map((DocumentChange change) => (change.id, change.source == null)), <(String, bool)>[('market/baker', true), ('town/baker', false)]);
    });

    test('should refuse when the server copy is not stored here', () {
      expect(discardOf(const DraftChange('npc:other', DocumentKind.npc, 'other', DraftState.modified, null), binding), isNull);
    });
  });
}
