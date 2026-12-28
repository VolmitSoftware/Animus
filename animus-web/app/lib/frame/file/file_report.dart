import '../../logic/diagnostic_text.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/shop_checks.dart' show shopUnknownItems;
import '../../logic/inspect/server_behaviors.dart' show serverBehaviorsDiagnostics;
import '../../logic/npc/group_model.dart' show workspaceGroups;
import '../../logic/npc/npc_lookups.dart' show lookupDiagnostics;
import '../../logic/npc/npc_ids.dart' show NpcIds;
import '../../logic/page/file_checks.dart' show fileChecks;
import '../../logic/pending_problems.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../screens/server/sync_desk.dart' show SyncDesk;
import '../../state/editor_store.dart';
import '../../state/library.dart' show LibraryEntry;
import '../../state/live_session.dart';
import '../editor_scope.dart';

/// What is wrong with one file, as the header, the dock, the footer and the
/// rows of its form show it.
final class FileReport {
  FileReport(this.document, this.problems, this.check, this.server)
      : errors = problems.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;

  final AnimusDocument document;

  /// Each problem once, errors and warnings as they were found.
  final List<Diagnostic> problems;
  final DocumentCheck check;

  /// Those of [problems] that only the server knows of.
  final Set<Diagnostic> server;
  final int errors;

  int get warnings => problems.length - errors;

  /// "2 problems", "1 warning", "Checking" or "No problems".
  String get line => switch (check) {
        DocumentCheck.valid => 'No problems',
        DocumentCheck.checking => 'Checking',
        DocumentCheck.problems when errors == 0 => countOf(warnings, 'warning'),
        DocumentCheck.problems => countOf(errors, 'problem'),
      };
}

/// The reports of the open files, each kept until something in it moves.
final class FileReports {
  FileReports(this._editor) {
    pending.addListener(_editor.changed);
  }

  final Editor _editor;

  /// Problems of a field that somebody is about to fill in.
  final PendingProblems pending = PendingProblems();

  static const List<Diagnostic> _none = <Diagnostic>[];

  final Map<String, (Object, FileReport)> _kept = <String, (Object, FileReport)>{};

  /// What an import could not take over, by file. It shows with the problems
  /// of the file as long as the page is open.
  final Map<String, List<Diagnostic>> _notes = <String, List<Diagnostic>>{};

  String _noted(DocumentKind kind, String id) => '${_editor.store.workspace?.id} ${documentKey(kind, id)}';

  void note(DocumentKind kind, String id, List<String> notes) {
    _notes[_noted(kind, id)] = <Diagnostic>[for (final String each in notes) Diagnostic(DiagnosticSeverity.warning, r'$', each, code: 'import-note')];
    _editor.changed();
  }

  FileReport of(AnimusDocument document) {
    final String key = documentKey(document.kind, document.id);
    final LiveSession? session = _editor.session;
    final List<Diagnostic> fromServer = session?.serverDiagnostics[key] ?? SyncDesk.foundIn(_editor, document);
    final bool open = _editor.file?.kind == document.kind && _editor.file?.documentId == document.id;
    final List<Diagnostic> visible = open ? pending.visible(document.diagnostics) : document.diagnostics;
    final bool shop = document.kind == DocumentKind.shop, list = document.kind == DocumentKind.serverBehaviors, quest = document.kind == DocumentKind.quest;
    final Object? lists = document.kind == DocumentKind.npc
        ? _editor.names.sources
        : shop
            ? _editor.names.items
            : list || quest
                ? _editor.store.workspace?.documents
                : null;
    final Object inputs = (_Same(document), _Same(document.kind == DocumentKind.npc ? _editor.store.workspace?.documents : null), _Same(fromServer), _Same(lists), _Same(quest ? _editor.names.items : null), _Same(quest ? _editor.store.library(DocumentKind.npc) : null), _Same(_notes[_noted(document.kind, document.id)]), visible.length);
    final (Object, FileReport)? kept = _kept[key];
    if (kept != null && kept.$1 == inputs) return kept.$2;
    final FileReport report = _read(document, visible, fromServer);
    if (_kept.length > 32) _kept.clear();
    _kept[key] = (inputs, report);
    return report;
  }

  FileReport _read(AnimusDocument document, List<Diagnostic> visible, List<Diagnostic> fromServer) {
    final List<Diagnostic> lookups = document.kind == DocumentKind.npc ? lookupDiagnostics(document, _editor.names.sources) : _none;
    final List<Diagnostic> shown = <Diagnostic>[...visible, ...lookups];
    final List<Diagnostic> server = serverOnly(shown, fromServer);
    final List<Diagnostic> problems = groupRepeats(withoutRepeats(<Diagnostic>[
      for (final Diagnostic each in shown)
        if (each.code != 'no-schema') each,
      ...server,
      ...?_notes[_noted(document.kind, document.id)],
      if (document.kind == DocumentKind.shop) ...shopUnknownItems(asMap(document.json), _editor.names.items),
      ...fileChecks(document, npcs: () => NpcIds.of(_editor.store).ids, quests: () => <String>{for (final LibraryEntry each in _editor.store.library(DocumentKind.quest)) each.id}, items: _editor.names.items, groups: () => workspaceGroups(_editor.store.workspace?.documents ?? const <AnimusDocument>[])),
      if (document.kind == DocumentKind.serverBehaviors) ...serverBehaviorsDiagnostics(document.json, _editor.store.workspace?.documents ?? const <AnimusDocument>[]),
    ]));
    return FileReport(
      document,
      problems,
      documentCheck(all: <Diagnostic>[...document.diagnostics, ...lookups], shown: shown, problems: problems),
      Set<Diagnostic>.identity()..addAll(server),
    );
  }

  void dispose() => pending.removeListener(_editor.changed);
}

/// Compares by identity inside of a record.
final class _Same {
  const _Same(this.value);

  final Object? value;

  @override
  bool operator ==(Object other) => other is _Same && identical(other.value, value);

  @override
  int get hashCode => identityHashCode(value);
}
