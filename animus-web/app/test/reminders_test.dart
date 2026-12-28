import 'package:animus_editor/logic/page/reminders.dart';
import 'package:arcane_ui/workbench.dart' show WorkTone;
import 'package:test/test.dart';

const NamedFile _market = (key: 'shop:market', name: 'Market');
const NamedFile _baker = (key: 'npc:town/baker', name: 'Baker');

Reminder _only(EditorFacts facts) => reminders(facts).single;

void main() {
  test('should say nothing while all is well', () {
    expect(reminders(const EditorFacts(workspace: 'Harbor SMP', server: 'Harbor SMP')), isEmpty);
  });

  group('each cause', () {
    const Map<String, (EditorFacts, String, WorkTone, ReminderAct)> rows = <String, (EditorFacts, String, WorkTone, ReminderAct)>{
      'storage-full': (EditorFacts(workspace: 'A', unsaved: true, storageFull: true), 'Not saved: the browser is out of storage space.', WorkTone.problem, ReminderAct.exportZip),
      'not-saved': (EditorFacts(workspace: 'A', unsaved: true, unsavedReason: 'the browser refused to store it'), 'Not saved: the browser refused to store it.', WorkTone.problem, ReminderAct.saveAgain),
      'left-unsaved': (EditorFacts(leftUnsaved: 'Town'), 'An edit in Town is not saved.', WorkTone.problem, ReminderAct.openLeft),
      'no-storage': (EditorFacts(workspace: 'A', persistent: false), 'This browser keeps nothing. Export before you close the tab.', WorkTone.warning, ReminderAct.exportZip),
      'replaced': (EditorFacts(workspace: 'A', replaced: true), 'Another tab changed this workspace. Your last edit here was not kept.', WorkTone.warning, ReminderAct.showFile),
      'other-tab': (EditorFacts(server: 'Harbor SMP', link: LinkState.otherTab), 'Another tab edits Harbor SMP.', WorkTone.warning, ReminderAct.takeOver),
      'pairing-ended': (EditorFacts(server: 'Harbor SMP', link: LinkState.pairingEnded, changes: 3), 'The pairing with Harbor SMP ended. 3 changes are kept.', WorkTone.problem, ReminderAct.pairAgain),
      'refused': (EditorFacts(server: 'Harbor SMP', link: LinkState.refused, linkProblem: 'its key is another one'), 'Harbor SMP refused the connection: its key is another one.', WorkTone.problem, ReminderAct.showConnection),
      'offline': (EditorFacts(server: 'Harbor SMP', link: LinkState.offline), 'Harbor SMP is not reachable.', WorkTone.warning, ReminderAct.tryNow),
      'disconnected': (EditorFacts(server: 'Harbor SMP', link: LinkState.disconnected), 'Harbor SMP is disconnected.', WorkTone.warning, ReminderAct.connect),
      'no-answer': (EditorFacts(server: 'Harbor SMP', unanswered: true), 'No answer to the last apply.', WorkTone.problem, ReminderAct.checkAgain),
      'apply-failed': (EditorFacts(server: 'Harbor SMP', applyFailure: 'the server refused the change set'), 'Not applied: the server refused the change set.', WorkTone.problem, ReminderAct.applyAgain),
      'too-large': (EditorFacts(server: 'Harbor SMP', tooLarge: <NamedFile>[_market], applyFailure: 'Too large for the relay.'), 'Market is too large for the relay.', WorkTone.problem, ReminderAct.showFile),
      'both-changed': (EditorFacts(server: 'Harbor SMP', bothChanged: <NamedFile>[_market]), 'Market changed on the server too.', WorkTone.warning, ReminderAct.compare),
      'blocked': (EditorFacts(server: 'Harbor SMP', broken: 2, tellsBlocked: true), '2 files need a fix before Apply.', WorkTone.warning, ReminderAct.showBlocked),
      'not-loaded': (EditorFacts(server: 'Harbor SMP', notLoaded: 12), '12 files of Harbor SMP did not load.', WorkTone.warning, ReminderAct.retryFiles),
      'list-failed': (EditorFacts(server: 'Harbor SMP', listProblem: 'no answer'), 'The files of Harbor SMP could not be listed: no answer.', WorkTone.problem, ReminderAct.retryList),
      'code-unused': (EditorFacts(workspace: 'A', codeUnused: <NamedFile>[_baker]), 'The code of Baker is not used yet.', WorkTone.warning, ReminderAct.openCode),
      'nothing-opened': (EditorFacts(nothingOpened: 'notes.zip holds no Animus files.'), 'notes.zip holds no Animus files.', WorkTone.warning, ReminderAct.openFolder),
      'import-open': (EditorFacts(importOpen: true), 'The import is not opened yet.', WorkTone.accent, ReminderAct.openImport),
    };
    for (final MapEntry<String, (EditorFacts, String, WorkTone, ReminderAct)> row in rows.entries) {
      test('should raise ${row.key} with its words and its act', () {
        final Reminder found = _only(row.value.$1);
        expect(found.id, row.key);
        expect(found.text, row.value.$2);
        expect(found.tone, row.value.$3);
        expect(found.acts.first, row.value.$4);
      });
    }
  });

  test('should put problems before warnings and those before what is merely open', () {
    final List<Reminder> all = reminders(const EditorFacts(
      server: 'Harbor SMP',
      importOpen: true,
      bothChanged: <NamedFile>[_market],
      unanswered: true,
      persistent: true,
      listProblem: 'no answer',
    ));
    expect(<String>[for (final Reminder each in all) each.id], <String>['no-answer', 'list-failed', 'both-changed', 'import-open']);
  });

  test('should only put aside what can wait', () {
    final Iterable<Reminder> all = reminders(const EditorFacts(
      workspace: 'A',
      replaced: true,
      nothingOpened: 'Nothing.',
      persistent: false,
      notLoaded: 1,
    ));
    expect(<String>{for (final Reminder each in all) if (each.putAside) each.id}, <String>{'replaced', 'nothing-opened'});
  });

  test('should offer to stop waiting only after a check has failed', () {
    expect(_only(const EditorFacts(unanswered: true)).acts, <ReminderAct>[ReminderAct.checkAgain]);
    expect(_only(const EditorFacts(unanswered: true, checkFailed: true)).acts, <ReminderAct>[ReminderAct.checkAgain, ReminderAct.stopWaiting]);
  });

  test('should wait before it says what stops Apply, and name the missing permission', () {
    expect(reminders(const EditorFacts(broken: 1)), isEmpty);
    expect(_only(const EditorFacts(commands: 1, tellsBlocked: true)).text, '1 file needs the permission Run commands.');
  });

  test('should show the changes when trying again cannot help', () {
    expect(_only(const EditorFacts(applyFailure: 'the pairing may not write', applyCanRepeat: false)).acts, <ReminderAct>[ReminderAct.showChanges]);
  });

  test('should name the file that changed on both sides and not the refusal it caused', () {
    final Reminder only = _only(const EditorFacts(server: 'Harbor SMP', applyFailure: '1 file changed on the server', bothChanged: <NamedFile>[_market]));
    expect(only.id, 'both-changed');
  });

  test('should be equal while it says the same', () {
    expect(reminders(const EditorFacts(unanswered: true)).single, reminders(const EditorFacts(unanswered: true)).single);
    expect(_only(const EditorFacts(unanswered: true)) == _only(const EditorFacts(unanswered: true, checkFailed: true)), isFalse);
  });
}
