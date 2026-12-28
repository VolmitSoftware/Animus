/// What the footer says about the open workspace, and why Apply cannot go
/// yet, both from plain facts.
library;

import 'package:arcane_ui/workbench.dart' show WorkTone;

import '../plural.dart';

/// Why Apply cannot go yet, said the same everywhere: files with [problems],
/// files also [serverChanged], and behaviors that need Run commands
/// ([commands]) the pairing lacks. Null when nothing stops it.
String? applyBlockedReason({required int problems, required int serverChanged, int commands = 0}) {
  final String? files = switch ((problems > 0, serverChanged > 0)) {
    (true, true) => 'Fix ${countOf(problems, 'file')} and compare ${countOf(serverChanged, 'file')} before Apply.',
    (true, false) => 'Fix ${countOf(problems, 'file')} before Apply.',
    (false, true) => '${countOf(serverChanged, 'file')} changed on the server. Compare ${serverChanged == 1 ? 'it' : 'them'} before Apply.',
    (false, false) => null,
  };
  final String? run = commands > 0 ? '${countOf(commands, 'file')} ${commands == 1 ? 'needs' : 'need'} the permission Run commands.' : null;
  if (files == null || run == null) return files ?? run;
  return '$files $run';
}

/// The quiet state of a workspace. Nothing in it asks for an action: what
/// does is a notice.
final class SaveLine {
  const SaveLine(this.text, {this.tone = WorkTone.neutral, this.busy = false});

  final String text;
  final WorkTone tone;

  /// Work runs right now.
  final bool busy;

  @override
  bool operator ==(Object other) => other is SaveLine && other.text == text && other.tone == tone && other.busy == busy;

  @override
  int get hashCode => Object.hash(text, tone, busy);

  @override
  String toString() => text;
}

/// A workspace that this browser keeps. [stored] is the moment after a save
/// that somebody asked for.
SaveLine browserSaveLine({required bool unsaved, required bool saving, bool stored = false}) {
  if (unsaved) return const SaveLine('Not saved', tone: WorkTone.problem);
  if (saving) return const SaveLine('Saving', busy: true);
  return SaveLine(stored ? 'Saved' : 'Saved in this browser', tone: stored ? WorkTone.success : WorkTone.neutral);
}

/// The workspace of a paired server: [changes] files wait, [work] names what
/// runs, [applied] or [undone] files went through a moment ago, and [read] of
/// [reading] files have arrived.
SaveLine serverSaveLine({
  required int changes,
  bool unsaved = false,
  String? work,
  int? applied,
  int? undone,
  int read = 0,
  int reading = 0,
}) {
  if (unsaved) return const SaveLine('Not saved', tone: WorkTone.problem);
  if (work != null) return SaveLine(work, busy: true);
  if (applied != null && applied > 0) return SaveLine('Applied ${countOf(applied, 'file')}', tone: WorkTone.success);
  if (undone != null && undone > 0) return SaveLine('Undid ${countOf(undone, 'file')}', tone: WorkTone.success);
  if (changes > 0) return SaveLine('${countOf(changes, 'file')} not applied', tone: WorkTone.accent);
  if (reading > 0 && read < reading) return SaveLine('Reading $read of $reading', busy: true);
  return const SaveLine('Everything applied');
}

/// What the footer says while [changes] files are on their way.
String applyingLine(int changes) => 'Applying ${countOf(changes, 'file')}';

/// "Preview in game until 14:20", from the end that the server gave.
String previewLine(DateTime? until) => until == null ? 'Preview in game' : 'Preview in game until ${clock(until)}';

/// The time of day as `14:20`, or `14:20:05` with [seconds].
String clock(DateTime time, {bool seconds = false}) => time.toLocal().toString().substring(11, seconds ? 19 : 16);
