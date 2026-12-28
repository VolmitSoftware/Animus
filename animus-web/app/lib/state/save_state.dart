/// Where the open workspace stands: kept in this browser, or applied to its
/// server. `logic/page/save_line.dart` has the words.
library;

enum SavePhase {
  /// Local: every edit is stored in this browser.
  saved,

  /// Local: an edit is being stored.
  saving,

  /// Local or server: the browser refused to store an edit ([SaveState.reason]).
  notSaved,

  /// Server: nothing waits to be applied.
  upToDate,

  /// Server: [SaveState.count] changes wait to be applied.
  changes,

  /// Server: an apply or undo is on its way.
  applying,

  /// Server: the last apply wrote [SaveState.count] documents.
  applied,

  /// Server: the last undo put [SaveState.count] documents back.
  undone,

  /// Server: the last apply did not go through ([SaveState.reason]).
  failed,

  /// Server: not connected; [SaveState.count] changes are kept.
  offline,
}

class SaveState {
  const SaveState(this.phase, {this.count = 0, this.reason, this.retry = true});

  final SavePhase phase;
  final int count;
  final String? reason;

  /// A failed apply that sending again could fix; false for a refusal that
  /// needs something else first, such as a new pairing.
  final bool retry;

  @override
  bool operator ==(Object other) => other is SaveState && other.phase == phase && other.count == count && other.reason == reason && other.retry == retry;

  @override
  int get hashCode => Object.hash(phase, count, reason, retry);
}
