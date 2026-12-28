import 'dart:async';

import 'package:animus_editor/frame/notices.dart';
import 'package:animus_editor/logic/page/reminders.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';
import 'package:animus_editor/state/workspace_coordination.dart';
import 'package:animus_editor/state/workspace_records.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:animus_editor/state/workspace_route.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/held_records.dart';
import 'support/memory_host.dart';
import 'support/page.dart';

/// Records of a browser that is slow or full when a test says so.
class _Browser extends HeldRecords {
  _Browser(super.of);

  bool holds = false, full = false;

  /// A read of this workspace waits for [read] to complete.
  String? slowId;
  Completer<void> reads = Completer<void>();

  @override
  Future<void> write(String id, int expected, RecordWrite write) {
    if (full) return Future<void>.error(const WorkspaceWriteFailure('QuotaExceededError', quota: true));
    return holds ? super.write(id, expected, write) : of.write(id, expected, write);
  }

  @override
  Future<StoredWorkspace?> read(String id) async {
    if (id == slowId) await reads.future;
    return of.read(id);
  }
}

const String _greeter = 'examples/greeter';

String? _nameIn(WorkspaceSnapshot? workspace) => (workspace?.document(DocumentKind.npc, _greeter)?.json as Map<String, Object?>?)?['name'] as String?;

void main() {
  late _Browser browser;
  late EditorStore store;
  late String town, inn;
  int ids = 0;

  EditorStore open(WorkspaceRecords records, {WorkspaceLocks locks = const UnsharedWorkspaceLocks()}) =>
      EditorStore(repository: WorkspaceRepository(records), schemas: SharedSchemas.embedded, newId: () => 'ws-${++ids}', locks: locks);

  Future<void> name(String name) => store.commit(
        documents: <DocumentChange>[DocumentChange.update(DocumentKind.npc, _greeter, (Object? json) => <String, Object?>{...json! as Map<String, Object?>, 'name': name})],
        coalesce: 'name',
      );

  setUp(() async {
    browser = _Browser(MemoryWorkspaceRecords());
    store = open(browser);
    town = (await store.openFiles('Town', fixtureFiles('export'))).id;
    inn = (await store.duplicateWorkspace(town, 'Inn'))!.id;
  });

  Future<void> letWrites() async {
    for (int turn = 0; turn < 10; turn++) {
      browser.letAll();
      await pumpEventQueue();
    }
  }

  group('an edit on its way', () {
    for (final (String, Future<void> Function()) way in <(String, Future<void> Function())>[
      ('Start', () => store.closeWorkspace()),
      ('another workspace', () => store.openWorkspace(inn)),
      ('a workspace made from files', () => store.openFiles('New', fixtureFiles('export'))),
    ]) {
      test('should be stored in its own workspace when a person goes to ${way.$1}', () async {
        browser.holds = true;
        unawaited(name('One'));
        await pumpEventQueue();
        unawaited(name('One and two'));
        final Future<void> left = way.$2();
        await letWrites();
        await left;
        expect(store.workspace?.id, isNot(town));
        expect(store.hasPendingWork, isFalse);
        expect(_nameIn(await store.loadWorkspace(town)), 'One and two');
        expect(_nameIn(await store.loadWorkspace(inn)), isNot('One and two'));
      });
    }

    test('should not go into the workspace that took the place of a deleted one', () async {
      final Future<void> late = store.deleteWorkspace(town);
      unawaited(name('Too late'));
      await late;
      await store.openWorkspace(inn);
      await store.settled();
      expect(_nameIn(store.workspace), isNot('Too late'));
    });
  });

  group('a workspace that is read slowly', () {
    setUp(() => browser.slowId = inn);

    test('should give way to the one asked for after it', () async {
      final Future<bool> slow = store.openWorkspace(inn);
      await pumpEventQueue();
      await store.openWorkspace(town);
      browser.reads.complete();
      expect(await slow, isFalse);
      expect(store.workspace?.id, town);
    });

    test('should stay closed when a person went to Start meanwhile', () async {
      final Future<bool> slow = store.openWorkspace(inn);
      await pumpEventQueue();
      await store.closeWorkspace();
      browser.reads.complete();
      expect(await slow, isFalse);
      expect(store.workspace, isNull);
    });
  });

  test('should hold only the lock of the workspace that is open', () async {
    final SharedWorkspaceLocks locks = SharedWorkspaceLocks();
    final EditorStore here = open(browser, locks: locks.tab());
    unawaited(here.openWorkspace(town));
    await here.openWorkspace(inn);
    await pumpEventQueue();
    expect(here.ownedByThisTab, isTrue);
    expect(await locks.tab().tryHold(workspaceLockName(town)), isTrue);
    expect(await locks.tab().tryHold(workspaceLockName(inn)), isFalse);
  });

  group('an edit the browser refused', () {
    setUp(() async {
      browser.full = true;
      await name('Not stored');
      browser.full = false;
    });

    test('should wait until its workspace opens again', () async {
      await store.openWorkspace(inn);
      expect(store.hasUnsavedEdit, isFalse);
      expect(store.hasPendingWork, isTrue, reason: 'closing the page loses it');
      expect(store.leftUnsaved?.id, town);
      expect(_nameIn(await store.loadWorkspace(town)), 'Not stored', reason: 'an export has it');
      await store.openWorkspace(town);
      expect(_nameIn(store.workspace), 'Not stored');
      expect(store.unsavedReason, storageFullReason);
      expect(store.leftUnsaved, isNull);
      await store.saveAgain();
      expect(store.hasPendingWork, isFalse);
      await store.undo();
      expect(_nameIn(store.workspace), isNot('Not stored'), reason: 'its step came along');
    });

    test('should survive a new name of its workspace', () async {
      await store.closeWorkspace();
      await store.renameWorkspace(town, 'City');
      await store.openWorkspace(town);
      expect(store.workspace?.name, 'City');
      expect(_nameIn(store.workspace), 'Not stored');
      await store.saveAgain();
      expect(store.hasUnsavedEdit, isFalse);
      expect(store.problem, isNull);
    });

    test('should say that it was not kept when another tab saved meanwhile', () async {
      await store.closeWorkspace();
      final EditorStore other = open(browser);
      await other.openWorkspace(town);
      await other.commit(documents: const <DocumentChange>[DocumentChange(DocumentKind.npc, _greeter, null)]);
      await store.openWorkspace(town);
      expect(store.problem, reloadedFromOtherTab);
      expect(store.hasPendingWork, isFalse);
    });

    test('should go with its workspace', () async {
      await store.closeWorkspace();
      await store.deleteWorkspace(town);
      expect(store.hasPendingWork, isFalse);
      expect(_nameIn(store.deleted), 'Not stored');
    });
  });

  test('should keep the last letters and a refused edit when a person goes to Start and back', () async {
    late _Browser records;
    final TestPage page = await TestPage.open(
      at: '/npc/examples%2Fgreeter',
      hostOf: (String address, WorkspaceRecords of) => MemoryHost(address: address, records: records = _Browser(of), folder: siteFolder),
    );
    Future<void> let() async {
      for (int turn = 0; turn < 6; turn++) {
        records.letAll();
        await page.settle();
      }
    }

    String? shown() => (page.json(DocumentKind.npc, _greeter) as Map<String, Object?>)['name'] as String?;

    records.holds = true;
    page.driver.field('Name').edit('One');
    await page.settle(const Duration(milliseconds: 10));
    page.driver.field('Name').edit('One and two');
    page.driver.run(() => page.editor.go(const HomeRoute()));
    expect(page.host.asksBeforeLeaving, isTrue);
    await let();
    expect(page.editor.store.workspace, isNull);
    page.driver.run(() => page.editor.go(NpcListRoute(page.workspaceId)));
    await let();
    expect(shown(), 'One and two');

    records
      ..holds = false
      ..full = true;
    page.driver.field('Name').edit('Not stored');
    await page.settle();
    page.driver.run(() => page.editor.go(const HomeRoute()));
    await page.settle();
    expect(page.host.asksBeforeLeaving, isTrue);
    final Reminder left = shownReminders(page.editor).singleWhere((Reminder each) => each.id == 'left-unsaved');
    page.driver.button(left.acts.single.label).tap();
    await page.settle();
    expect(shown(), 'Not stored');
    expect(page.editor.store.hasUnsavedEdit, isTrue);
    await page.close();
  });
}
