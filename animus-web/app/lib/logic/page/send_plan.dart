/// What Send to server sends and how it reads, as plain data so it is unit
/// tested: the documents Apply sends, the line under a changed document and
/// the summary of a compare.
library;

import '../../model/animus_document.dart';
import '../offline/sync_plan.dart';

/// "3 new, 2 changed, 40 same".
String compareLine(PushPlan plan) =>
    '${plan.where(SyncState.added).length} new, ${plan.where(SyncState.conflict).length} changed, ${plan.where(SyncState.same).length} same';

/// Errors among the server's diagnostics.
int errorCount(Map<String, List<Diagnostic>> diagnostics) => diagnostics.values.fold<int>(
      0,
      (int total, List<Diagnostic> list) => total + list.where((Diagnostic diagnostic) => diagnostic.severity == DiagnosticSeverity.error).length,
    );

/// The sync layer's failure sentences in the page's words (Apply, not push;
/// the server's documents, not its catalog).
String plainSyncProblem(String message) {
  String text = message;
  const List<(String, String)> words = <(String, String)>[
    ('Press Check the earlier push once connected.', 'Check it once connected.'),
    ('Press Check the earlier push soon.', 'Check it soon.'),
    ('Press Check the earlier push.', 'Check it first.'),
    ('Tick files to send.', 'Pick files to apply.'),
    ('The push went out but its answer', 'The changes went out but the answer'),
    ('refused the push', 'refused the changes'),
    ('earlier push', 'earlier apply'),
    ('push again', 'apply again'),
    ('load the server catalog', "read the server's files"),
  ];
  for (final (String from, String to) in words) {
    text = text.replaceAll(from, to);
  }
  return text;
}
