import 'dart:async';
import 'dart:convert';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/file/file_names.dart';
import '../../frame/toasts.dart' show codeBarId;
import '../../logic/diagnostic_text.dart' show diagnosticSentence;
import '../../logic/inspect/inspect_schemas.dart';
import '../../logic/inspect/json_completion.dart';
import '../../logic/inspect/json_outline.dart';
import '../../logic/inspect/json_syntax.dart';
import '../../logic/inspect/schema_fields.dart' show SchemaView;
import '../../logic/npc/npc_catalog.dart' show npcBehaviorIds;
import '../../logic/recording/recording_edit.dart' show recordingProblems;
import '../../logic/suggest/completion_item.dart';
import '../../logic/suggest/completion_sources.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart' show DocumentChange;
import '../form/setting_row.dart' show problemWords;
import '../row_fact.dart';

/// The text of the open file. What is typed waits until somebody uses it:
/// it stays while the page is open and changes nothing before.
class CodeView extends StatefulWidget {
  const CodeView(this.file, {super.key});

  final FileContext file;

  @override
  State<CodeView> createState() => _CodeViewState();
}

/// A problem of the code with its line.
typedef _Located = ({String message, DiagnosticSeverity severity, int? line, bool server});

class _CodeViewState extends State<CodeView> {
  final CaretControl _control = CaretControl();
  int? _asked;

  /// What was found out about the text, kept until the text or the problems
  /// of the file change.
  Object? _for;
  List<_Located> _problems = const <_Located>[];
  JsonOutline _outline = scanJson('');
  String? _syntax, _refusal;
  int? _brokenLine;

  /// What was suggested at the caret last. It shows from the first letter of
  /// a key or a value on, and elsewhere on request.
  CaretText? _now;
  bool _typed = false, _focused = false, _wanted = false;
  List<WorkMatch<JsonSuggestion>> _matches = const <WorkMatch<JsonSuggestion>>[];

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _place = BoxStyle(shrink: 0, fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap, tabularFigures: true);
  static const BoxStyle _bar = BoxStyle(shrink: 0);
  static const BoxStyle _list = BoxStyle(maxHeight: Length.px(168), overflowY: BoxOverflow.auto, shrink: 0);

  static String _typedSince(CaretText now, int start) => start > now.caret ? '' : now.text.substring(start, now.caret);

  void _type(String text) {
    _typed = true;
    final FileContext file = widget.file;
    file.store.setCodeDraft(file.kind, file.id, text == file.latest.document.source ? null : text);
    setState(() {});
  }

  void _look(FileContext file, String text) {
    final Object inputs = (text, identityHashCode(file.report));
    if (inputs == _for) return;
    _for = inputs;
    _outline = scanJson(text);
    final JsonSyntaxProblem? syntax = jsonSyntaxProblem(text);
    _syntax = syntax?.text;
    _refusal = syntax == null && file.kind == DocumentKind.recording ? recordingProblems(jsonDecode(text), id: file.id).firstOrNull : null;
    if (syntax?.line case final int line when line != _brokenLine && !_focused) {
      file.editor.window.afterBuild(() {
        if (mounted && !_focused) _control.goTo(line, focuses: false);
      });
    }
    _brokenLine = syntax?.line;
    _problems = <_Located>[
      if (syntax != null) (message: diagnosticSentence(Diagnostic(DiagnosticSeverity.error, r'$', syntax.message)), severity: DiagnosticSeverity.error, line: syntax.line, server: false),
      for (final Diagnostic each in file.report.problems)
        if (syntax == null || each.code != 'json') (message: problemWords(file, each), severity: each.severity, line: _outline.lineForPath(each.path), server: file.report.server.contains(each)),
    ];
  }

  /// Shows the line of a field that has no row of its own.
  void _follow(FileContext file) {
    final Editor editor = file.editor;
    final String? wanted = file.wanted;
    if (wanted == null || _asked == editor.reveal.asked) return;
    final int asked = _asked = editor.reveal.asked;
    editor.window.afterBuild(() {
      if (!mounted || asked != editor.reveal.asked) return;
      final int? line = _outline.lineForPath(wanted);
      if (line != null) _control.goTo(line);
      editor.reveal.shown(null);
    });
  }

  void _moved(CaretText now, BoxArea? _) {
    final bool typed = _typed;
    _typed = false;
    if (now == _now && !typed) return;
    setState(() {
      _now = now;
      typed ? _suggest(now) : _wanted = false;
    });
  }

  void _suggest(CaretText now, {bool forced = false}) {
    final CaretContext? at = scanJson(now.text, caret: now.caret).caret;
    _wanted = forced || at != null && (at.prefix.isNotEmpty || now.caret > 0 && now.text[now.caret - 1] == '"');
    final FileContext file = widget.file;
    final InspectSchemas schemas = file.editor.names.schemas;
    final SchemaView? schema = _wanted ? schemas.forKind(file.kind) : null;
    if (schema == null) {
      _matches = const <WorkMatch<JsonSuggestion>>[];
      return;
    }
    final CompletionSources sources = file.editor.names.sources;
    _matches = <WorkMatch<JsonSuggestion>>[
      for (final JsonSuggestion each in suggestJson(now.text, now.caret, schema, catalog: schemas.catalog, hints: _hints(file, sources), sources: sources)) _matchOf(each, each.item),
    ];
  }

  static WorkMatch<JsonSuggestion> _matchOf(JsonSuggestion each, CompletionItem item) => WorkMatch<JsonSuggestion>(each, item.label, note: item.detail.isEmpty ? null : item.detail, detail: item.type.isEmpty ? null : item.type, keepsOpen: each.isKey || each.reopen);

  static ValueHints? _hints(FileContext file, CompletionSources sources) => switch (file.kind) {
        DocumentKind.behavior => behaviorHints(guiIds: <DocumentKind, List<String>>{for (final DocumentKind kind in const <DocumentKind>[DocumentKind.inventory, DocumentKind.menu, DocumentKind.shop]) kind: sources.ids(kind)}),
        DocumentKind.npc => npcHints(behaviorIds: npcBehaviorIds(file.store.workspace?.documents ?? const <AnimusDocument>[]), skinIds: sources.ids(DocumentKind.skin)),
        _ => null,
      };

  void _choose(JsonSuggestion chosen) {
    final CaretText? now = _now;
    if (now == null) return;
    final (String text, int caret) = chosen.applyTo(now.text);
    final CaretText next = CaretText(text, caret: caret);
    _control.edit(next);
    setState(() {
      _now = next;
      _wanted = false;
      if (chosen.isKey || chosen.reopen) _suggest(next, forced: true);
    });
  }

  Future<void> _use(FileContext file, String text) async {
    await file.store.commit(documents: <DocumentChange>[DocumentChange(file.kind, file.id, text)], label: 'edit the code of ${fileName(file)}');
    file.store.setCodeDraft(file.kind, file.id, null);
    file.editor.toasts.undoable('Used the code of ${fileName(file)}');
  }

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    final String? draft = file.store.codeDraft(file.kind, file.id);
    final String text = draft ?? file.document.source;
    _look(file, text);
    _follow(file);
    final CaretText? now = _now;
    final bool usable = draft != null && _syntax == null && _refusal == null;
    return StyledBox(styles: const <BoxStyle>[
      _fill
    ], children: <Widget>[
      WorkSuggest<JsonSuggestion>(
        label: 'Keys and values',
        matches: _wanted ? _matches : const <WorkMatch<JsonSuggestion>>[],
        word: _matches.isEmpty || now == null ? '' : _typedSince(now, _matches.first.value.replaceStart),
        emptyLabel: 'Nothing to complete here',
        at: () => _control.area,
        onAsked: () => setState(() => _suggest(now ?? CaretText.atEnd(text), forced: true)),
        onChosen: _choose,
        builder: (KeyHandler keys, BoxSemantics semantics) => WorkCode(
          id: 'code',
          label: 'Code of ${fileName(file)}',
          text: text,
          control: _control,
          coloring: jsonColoring,
          problems: <WorkProblem>[
            for (final _Located each in _problems)
              if (each.line case final int line) WorkProblem.at(each.message, line: line, tone: _toneOf(each.severity)),
          ],
          checked: text,
          onChanged: _type,
          onCaret: _moved,
          onFocus: (bool on) => setState(() {
            _focused = on;
            if (!on) _wanted = false;
          }),
          onKey: keys,
          semantics: semantics,
        ),
      ),
      // One box, so that a toast stands above the problems too.
      StyledBox(id: codeBarId, styles: const <BoxStyle>[_bar], children: <Widget>[
        if (_problems.isNotEmpty)
          StyledBox(styles: const <BoxStyle>[
            _list
          ], children: <Widget>[
            WorkList(label: 'Problems by line', children: <Widget>[
              for (final (int at, _Located each) in _problems.take(100).indexed)
                WorkRow(
                  id: 'code-problem-$at',
                  name: each.message,
                  leading: WorkMark(each.severity == DiagnosticSeverity.error ? 'Problem' : 'Warning', tone: _toneOf(each.severity), icon: each.severity == DiagnosticSeverity.error ? ArcaneIcon.circleX : ArcaneIcon.triangleAlert),
                  marks: <Widget>[RowFact(<String>[if (each.line case final int line) 'Line $line', if (each.server) 'Server'].join(', '))],
                  onTap: each.line == null ? null : () => _control.goTo(each.line!),
                ),
            ]),
          ]),
        WorkBar.footer(label: 'Code', start: <Widget>[if (now != null) StyledBox.text('Line ${now.line + 1}, column ${now.caret - (now.caret == 0 ? -1 : now.text.lastIndexOf('\n', now.caret - 1))}', styles: <BoxStyle>[_place, BoxStyle(color: WorkColors.of(context).muted)])], middle: _refusal == null ? null : StyledBox.text('Not used: $_refusal', styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).problem)]), end: <Widget>[
          Button.ghost(label: 'Discard', size: ButtonSize.sm, disabled: draft == null, onPressed: () => setState(() => file.store.setCodeDraft(file.kind, file.id, null))),
          Button(label: 'Use this code', size: ButtonSize.sm, disabled: !usable, onPressed: () => unawaited(_use(file, text))),
        ]),
      ]),
    ]);
  }

  static WorkTone _toneOf(DiagnosticSeverity severity) => switch (severity) {
        DiagnosticSeverity.error => WorkTone.problem,
        DiagnosticSeverity.warning => WorkTone.warning,
        DiagnosticSeverity.info => WorkTone.neutral,
      };
}
