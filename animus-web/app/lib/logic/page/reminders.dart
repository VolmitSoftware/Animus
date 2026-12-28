/// What the strip under the toolbar asks for: everything a person has to act
/// on now, the most urgent first. A reminder goes when its cause does.
library;

import 'package:arcane_ui/workbench.dart' show WorkTone;

import '../../model/display_name.dart' show closing;
import '../plural.dart';

/// What a reminder offers; the frame gives each its work.
enum ReminderAct {
  exportZip('Export zip'),
  saveAgain('Save again'),
  openLeft('Open workspace'),
  showFile('Show the file'),
  takeOver('Take over'),
  pairAgain('Pair again'),
  showConnection('Show connection'),
  connect('Connect'),
  tryNow('Try now'),
  checkAgain('Check again'),
  stopWaiting('Stop waiting'),
  applyAgain('Try again'),
  showChanges('Show changes'),
  compare('Compare'),
  showBlocked('Show them'),
  retryFiles('Retry'),
  retryList('Retry'),
  openCode('Open code'),
  openFolder('Open folder'),
  openImport('Open workspace');

  const ReminderAct(this.label);

  final String label;
}

/// One line of the strip.
final class Reminder {
  const Reminder(this.id, this.tone, this.text, this.acts, {this.file, this.putAside = false});

  final String id;
  final WorkTone tone;
  final String text;

  /// The act that solves it first.
  final List<ReminderAct> acts;

  /// The `kind:id` of the one file it is about.
  final String? file;

  /// A person may put it aside for this visit.
  final bool putAside;

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.id == id &&
      other.tone == tone &&
      other.text == text &&
      other.file == file &&
      other.putAside == putAside &&
      other.acts.length == acts.length &&
      acts.indexed.every(((int, ReminderAct) each) => other.acts[each.$1] == each.$2);

  @override
  int get hashCode => Object.hash(id, tone, text, file, putAside, Object.hashAll(acts));

  @override
  String toString() => '$id: $text';
}

/// A file that a reminder names: its `kind:id` and what people call it.
typedef NamedFile = ({String key, String name});

/// The link to the paired server, as far as the strip cares.
enum LinkState {
  /// Online, or on its way there.
  fine,

  /// Lost for longer than a moment.
  offline,

  /// Somebody pressed Disconnect.
  disconnected,

  /// The server takes the token no longer, or there is none.
  pairingEnded,

  /// The server or its key refused the connection.
  refused,

  /// Another tab holds the server.
  otherTab,
}

/// The plain facts behind the strip.
final class EditorFacts {
  const EditorFacts({
    this.workspace,
    this.server,
    this.persistent = true,
    this.unsaved = false,
    this.storageFull = false,
    this.unsavedReason,
    this.leftUnsaved,
    this.replaced = false,
    this.link = LinkState.fine,
    this.linkProblem,
    this.changes = 0,
    this.unanswered = false,
    this.checkFailed = false,
    this.applyFailure,
    this.applyCanRepeat = true,
    this.tooLarge = const <NamedFile>[],
    this.bothChanged = const <NamedFile>[],
    this.broken = 0,
    this.commands = 0,
    this.tellsBlocked = false,
    this.notLoaded = 0,
    this.listProblem,
    this.codeUnused = const <NamedFile>[],
    this.nothingOpened,
    this.importOpen = false,
  });

  /// The name of the open workspace; null outside of one.
  final String? workspace;

  /// The name of its server.
  final String? server;

  /// False while the browser keeps nothing.
  final bool persistent;

  /// The browser refused the last edit.
  final bool unsaved, storageFull;
  final String? unsavedReason;

  /// The name of a workspace that was left with an edit the browser refused.
  final String? leftUnsaved;

  /// Another tab saved first, and this one took its version.
  final bool replaced;
  final LinkState link;
  final String? linkProblem;

  /// Files not applied.
  final int changes;

  /// An apply went out and nobody knows what became of it.
  final bool unanswered;

  /// Asking for its result has failed.
  final bool checkFailed;
  final String? applyFailure;

  /// Sending the same again could help.
  final bool applyCanRepeat;

  /// Files that do not fit through the relay.
  final List<NamedFile> tooLarge;

  /// Files changed here and on the server.
  final List<NamedFile> bothChanged;

  /// Changed files with problems, and those the pairing may not apply.
  final int broken, commands;

  /// Apply was pressed, or the last edit is a while ago.
  final bool tellsBlocked;

  /// Files of the server that did not arrive.
  final int notLoaded;
  final String? listProblem;

  /// Files with code that is typed but not used.
  final List<NamedFile> codeUnused;

  /// Why a picked folder or zip opened nothing.
  final String? nothingOpened;

  /// A conversion waits to be opened.
  final bool importOpen;
}

/// How long a connection may be gone before the strip says so.
const Duration offlineGrace = Duration(seconds: 5);

/// How long after the last edit the strip says what stops Apply.
const Duration blockedGrace = Duration(seconds: 10);

String _kept(int changes) => changes == 0 ? '' : ' ${countOf(changes, 'change')} ${changes == 1 ? 'is' : 'are'} kept.';

/// The reminders of [facts]: problems, then warnings, then what is merely
/// open, each in the order of the design. The files in [seen] stand on the
/// page, in Compare or as code, so nothing leads there.
List<Reminder> reminders(EditorFacts facts, {Set<String> seen = const <String>{}}) {
  List<NamedFile> unseen(List<NamedFile> files) => <NamedFile>[for (final NamedFile each in files) if (!seen.contains(each.key)) each];
  final List<NamedFile> bothChanged = unseen(facts.bothChanged), codeUnused = unseen(facts.codeUnused);
  final String place = facts.server ?? facts.workspace ?? 'This workspace';
  final List<Reminder> all = <Reminder>[
    if (facts.unsaved && facts.storageFull)
      const Reminder('storage-full', WorkTone.problem, 'Not saved: the browser is out of storage space.', <ReminderAct>[ReminderAct.exportZip, ReminderAct.saveAgain])
    else if (facts.unsaved)
      Reminder('not-saved', WorkTone.problem, 'Not saved: ${closing(facts.unsavedReason ?? 'the browser refused the edit')}', const <ReminderAct>[ReminderAct.saveAgain, ReminderAct.exportZip]),
    if (facts.leftUnsaved case final String name)
      Reminder('left-unsaved', WorkTone.problem, 'An edit in $name is not saved.', const <ReminderAct>[ReminderAct.openLeft]),
    if (!facts.persistent && facts.workspace != null)
      const Reminder('no-storage', WorkTone.warning, 'This browser keeps nothing. Export before you close the tab.', <ReminderAct>[ReminderAct.exportZip]),
    if (facts.replaced)
      const Reminder('replaced', WorkTone.warning, 'Another tab changed this workspace. Your last edit here was not kept.', <ReminderAct>[ReminderAct.showFile], putAside: true),
    ..._link(facts, place),
    if (facts.unanswered)
      Reminder('no-answer', WorkTone.problem, 'No answer to the last apply.', <ReminderAct>[ReminderAct.checkAgain, if (facts.checkFailed) ReminderAct.stopWaiting]),
    if (facts.tooLarge.isNotEmpty)
      _tooLarge(facts.tooLarge)
    else if (facts.applyFailure case final String reason when facts.bothChanged.isEmpty)
      Reminder('apply-failed', WorkTone.problem, 'Not applied: ${closing(reason)}', <ReminderAct>[facts.applyCanRepeat ? ReminderAct.applyAgain : ReminderAct.showChanges]),
    if (bothChanged.isNotEmpty) _bothChanged(bothChanged),
    if (facts.tellsBlocked && facts.broken + facts.commands > 0) _blocked(facts),
    if (facts.notLoaded > 0)
      Reminder('not-loaded', WorkTone.warning, '${countOf(facts.notLoaded, 'file')} of $place did not load.', const <ReminderAct>[ReminderAct.retryFiles]),
    if (facts.listProblem case final String reason)
      Reminder('list-failed', WorkTone.problem, 'The files of $place could not be listed: ${closing(reason)}', const <ReminderAct>[ReminderAct.retryList]),
    if (codeUnused.isNotEmpty) _codeUnused(codeUnused),
    if (facts.nothingOpened case final String sentence)
      Reminder('nothing-opened', WorkTone.warning, sentence, const <ReminderAct>[ReminderAct.openFolder], putAside: true),
    if (facts.importOpen) const Reminder('import-open', WorkTone.accent, 'The import is not opened yet.', <ReminderAct>[ReminderAct.openImport]),
  ];
  return <Reminder>[
    for (final WorkTone tone in const <WorkTone>[WorkTone.problem, WorkTone.warning, WorkTone.accent])
      for (final Reminder reminder in all)
        if (reminder.tone == tone) reminder,
  ];
}

Iterable<Reminder> _link(EditorFacts facts, String place) => switch (facts.link) {
      LinkState.fine => const <Reminder>[],
      LinkState.otherTab => <Reminder>[
          Reminder('other-tab', WorkTone.warning, 'Another tab edits $place.', const <ReminderAct>[ReminderAct.takeOver]),
        ],
      LinkState.pairingEnded => <Reminder>[
          Reminder('pairing-ended', WorkTone.problem, 'The pairing with $place ended.${_kept(facts.changes)}', const <ReminderAct>[ReminderAct.pairAgain]),
        ],
      LinkState.refused => <Reminder>[
          Reminder(
            'refused',
            WorkTone.problem,
            facts.linkProblem == null ? '$place refused the connection.' : '$place refused the connection: ${closing(facts.linkProblem!)}',
            const <ReminderAct>[ReminderAct.showConnection],
          ),
        ],
      LinkState.disconnected => <Reminder>[
          Reminder('disconnected', WorkTone.warning, '$place is disconnected.', const <ReminderAct>[ReminderAct.connect]),
        ],
      LinkState.offline => <Reminder>[
          Reminder(
            'offline',
            WorkTone.warning,
            '$place is not reachable.',
            const <ReminderAct>[ReminderAct.tryNow],
          ),
        ],
    };

Reminder _tooLarge(List<NamedFile> files) => files.length == 1
    ? Reminder('too-large', WorkTone.problem, '${files.single.name} is too large for the relay.', const <ReminderAct>[ReminderAct.showFile], file: files.single.key)
    : Reminder('too-large', WorkTone.problem, '${countOf(files.length, 'file')} together are too large for the relay.', const <ReminderAct>[ReminderAct.showChanges]);

Reminder _bothChanged(List<NamedFile> files) => Reminder(
      'both-changed',
      WorkTone.warning,
      files.length == 1 ? '${files.single.name} changed on the server too.' : '${files.length} files changed on the server too.',
      const <ReminderAct>[ReminderAct.compare],
      file: files.first.key,
    );

Reminder _blocked(EditorFacts facts) {
  final String text = facts.broken > 0
      ? '${countOf(facts.broken, 'file')} ${facts.broken == 1 ? 'needs' : 'need'} a fix before Apply.'
      : '${countOf(facts.commands, 'file')} ${facts.commands == 1 ? 'needs' : 'need'} the permission Run commands.';
  return Reminder('blocked', WorkTone.warning, text, const <ReminderAct>[ReminderAct.showBlocked]);
}

Reminder _codeUnused(List<NamedFile> files) => Reminder(
      'code-unused',
      WorkTone.warning,
      files.length == 1 ? 'The code of ${files.single.name} is not used yet.' : 'The code of ${files.length} files is not used yet.',
      const <ReminderAct>[ReminderAct.openCode],
      file: files.first.key,
    );
