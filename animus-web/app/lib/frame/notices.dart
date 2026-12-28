import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../logic/page/editor_mode.dart';
import '../logic/page/reminders.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart' show documentKey, parseDocumentKey;
import '../state/editor_store.dart';
import '../state/live_session.dart';
import '../state/workspace_route.dart';
import 'editor_scope.dart';

/// The strip under the toolbar: what a person has to act on now, one at a
/// time with the count of the others. What it says is decided in
/// `logic/page/reminders.dart`.
class Notices extends StatelessWidget {
  const Notices({super.key});

  @override
  Widget build(BuildContext context) => Watch<_Shown>(
        read: _Shown.of,
        builder: (BuildContext context, Editor editor, _Shown now) => NoticeStrip(now.reminders),
      );
}

/// Draws [reminders] with what each of them offers.
class NoticeStrip extends StatelessWidget {
  const NoticeStrip(this.reminders, {super.key});

  final List<Reminder> reminders;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return WorkNotices(<WorkNotice>[
      for (final Reminder each in reminders)
        WorkNotice(
          id: each.id,
          tone: each.tone,
          text: each.text,
          actions: <WorkAction>[for (final ReminderAct act in each.acts) WorkAction(act.label, () => runReminder(editor, each, act))],
          onDismiss: each.putAside ? () => _putAside(editor, each) : null,
        ),
    ]);
  }
}

/// The reminders of a page, equal when they say the same.
final class _Shown {
  const _Shown(this.reminders);

  factory _Shown.of(Editor editor) => _Shown(<Reminder>[
        for (final Reminder each in shownReminders(editor))
          if (!editor.view.putAside.contains(each.id)) each,
      ]);

  final List<Reminder> reminders;

  @override
  bool operator ==(Object other) => other is _Shown && other.reminders.length == reminders.length && reminders.indexed.every(((int, Reminder) each) => other.reminders[each.$1] == each.$2);

  @override
  int get hashCode => Object.hashAll(reminders);
}

/// What the strip asks for on this page. Start and Import have only what is
/// about the browser and about files that were picked.
List<Reminder> shownReminders(Editor editor) {
  final DocumentRoute? file = editor.place == Place.file && !editor.listFills ? editor.file : null;
  final bool code = editor.advanced && (file?.view == ViewMode.code || file?.view == ViewMode.split);
  return reminders(editor.moments.facts(editor.session, atStart: editor.place == Place.start), seen: <String>{?editor.comparing, if (code) documentKey(file!.kind, file.documentId)});
}

void _putAside(Editor editor, Reminder reminder) {
  switch (reminder.id) {
    case 'replaced':
      editor.store.dismissProblem();
    case 'nothing-opened':
      editor.view.change(() => editor.view.nothingOpened = null);
    case _:
      editor.view.change(() => editor.view.putAside.add(reminder.id));
  }
}

/// Does what [reminder] offers.
void runReminder(Editor editor, Reminder reminder, ReminderAct act) {
  final (DocumentKind, String)? file = reminder.file == null ? null : parseDocumentKey(reminder.file!);
  switch (act) {
    case ReminderAct.exportZip:
      unawaited(editor.actions.exportZip());
    case ReminderAct.saveAgain:
      unawaited(editor.actions.saveAgain());
    case ReminderAct.openLeft:
      if (editor.store.leftUnsaved?.id case final String id) editor.actions.openWorkspace(id);
    case ReminderAct.showFile:
      if (reminder.id == 'replaced') editor.store.dismissProblem();
      final DocumentRoute? open = editor.file;
      if (file != null) {
        editor.actions.open(file.$1, file.$2);
      } else if (open != null) {
        editor.go(open);
      }
    case ReminderAct.takeOver:
      editor.store.takeOver();
    case ReminderAct.pairAgain:
      final String? workspaceId = editor.store.workspace?.id;
      editor.go(PairRoute('', workspaceId == null ? null : editor.hub.serverOfWorkspace(workspaceId)?.id));
    case ReminderAct.showConnection:
      editor.actions.overview();
    case ReminderAct.connect || ReminderAct.tryNow:
      unawaited(editor.session?.connection.connect());
    case ReminderAct.checkAgain:
      unawaited(editor.session?.checkPending());
    case ReminderAct.stopWaiting:
      unawaited(editor.session?.forgetPending());
    case ReminderAct.applyAgain:
      unawaited(editor.actions.apply());
    case ReminderAct.showChanges || ReminderAct.showBlocked:
      editor.actions.showServer();
    case ReminderAct.compare:
      if (reminder.file case final String key) editor.compare(key);
    case ReminderAct.retryFiles:
      unawaited(editor.session?.retryFailedLoads());
    case ReminderAct.retryList:
      unawaited(editor.session?.loadCatalog());
    case ReminderAct.openCode:
      final String? workspaceId = editor.store.workspace?.id;
      if (file == null || workspaceId == null) return;
      // Simple has no code view, and the typed code waits in there.
      if (!editor.advanced) editor.view.setMode(EditorMode.advanced);
      editor.go(DocumentRoute(workspaceId, file.$1, file.$2, ViewMode.code));
    case ReminderAct.openFolder:
      unawaited(editor.actions.openFolder());
    case ReminderAct.openImport:
      editor.view.openImport?.call();
  }
}
