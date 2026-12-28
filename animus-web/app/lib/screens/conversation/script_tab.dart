import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/conversation/conversation_check.dart';
import '../../logic/conversation/conversation_edit.dart' show setStart;
import '../../logic/conversation/conversation_model.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/page/setting_index.dart' show pathWithin;
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/setting_row.dart';
import '../../parts/mono.dart';
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import 'said_by.dart';
import 'script_drag.dart';
import 'script_edits.dart';
import 'script_fields.dart' show lineParts;
import 'script_outline.dart';
import 'script_rows.dart';
import 'script_scope.dart';

/// A conversation as a script: how it starts, who says it, and every line
/// with what follows it.
class ScriptTab extends StatefulWidget {
  const ScriptTab(this.file, {super.key});

  final FileContext file;

  @override
  State<ScriptTab> createState() => _ScriptTabState();
}

class _ScriptTabState extends State<ScriptTab> {
  late final ScriptDesk _desk = ScriptDesk(widget.file.editor.window, _redraw);
  late final ScriptDrag _drag = ScriptDrag(widget.file.editor.window, _redraw);

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() => _drag.dispose();

  static const BoxStyle _script = BoxStyle(position: BoxPosition.relative, display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero, padding: Insets.only(bottom: Length.px(24)));
  static const BoxStyle _faults = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(2), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    // The edit that was just made is in the latest file at once, and the text
    // that comes with it can take the focus before the next key.
    final ScriptScope scope = ScriptScope(widget.file.latest, _desk);
    if (scope.found == null) return const StyledBox();
    _desk
      ..rows = _rows(scope).toList()
      ..built();
    return Watch<(String, Object?, int, int)>(
      read: (Editor editor) {
        _openWanted(scope);
        return (
          <String>[for (final (String row, _) in _desk.rows) if (scope.opened(row)) row].join('\n'),
          editor.reveal.lights(DocumentKind.behavior, scope.file.id, r'$'),
          // Rows name the files that they open and play.
          editor.store.libraryRevisionOf(DocumentKind.shop),
          editor.store.libraryRevisionOf(DocumentKind.animation),
        );
      },
      also: scope,
      builder: (BuildContext context, Editor editor, _) => _page(scope),
    );
  }

  Widget _page(ScriptScope scope) {
    final List<ConversationIssue> whole = <ConversationIssue>[
      for (final ConversationIssue each in scope.issues)
        // The row of the radius says what it takes.
        if (each.at == null && each.block == null && !each.message.startsWith('Radius')) each,
    ];
    final ScriptOutline outline = scope.outline;
    return StyledBox(id: ScriptDrag.area, styles: const <BoxStyle>[
      _script
    ], children: <Widget>[
      if (whole.isNotEmpty) StyledBox(styles: const <BoxStyle>[_faults], children: <Widget>[for (final ConversationIssue each in whole) FaultLine(each.message, tone: each.error ? WorkTone.problem : WorkTone.warning)]),
      WorkProperties(children: <Widget>[..._starts(scope), SaidBy(scope.file)]),
      _Part(scope, _drag, outline.start, key: const ValueKey<String>('start')),
      for (final ScriptList part in outline.reached) _Part(scope, _drag, part, key: ValueKey<String>(part.block)),
      if (outline.lost.isNotEmpty) const WorkHeading('Not reached'),
      for (final ScriptList part in outline.lost) _Part(scope, _drag, part, lost: true, key: ValueKey<String>('lost ${part.block}')),
      ScriptLanding(_drag),
    ]);
  }

  List<Widget> _starts(ScriptScope scope) {
    final FileContext file = scope.file;
    final ConversationStart start = scope.conversation.start;
    final int? trigger = startTrigger(scope.document);
    final String path = trigger == null ? r'$.entry' : '\$.triggers[$trigger]';
    final bool near = start.kind == ConversationStartKind.proximity;
    return <Widget>[
      SettingRow(
        file,
        path,
        label: 'Starts',
        own: near,
        docs: Docs.editorConversations,
        tip: 'What a player does to start it.',
        control: (String id) => PickField<ConversationStartKind>(
          id: id,
          label: 'Starts',
          value: start.kind,
          shown: start.kind.label,
          picks: () => <Pick<ConversationStartKind>>[for (final ConversationStartKind each in ConversationStartKind.values) Pick<ConversationStartKind>(each, each.label)],
          onPicked: (ConversationStartKind next) {
            if (next != scope.latest.found?.start.kind) scope.edit('start ${inSentence(next.label)}', (Conversation c) => setStart(c, next));
          },
        ),
      ),
      if (near && trigger != null) NumberRow(file, '$path.radius', label: 'Radius', min: .5, max: 64, step: .5, unit: 'blocks', required: true),
      if (start.kind == ConversationStartKind.manual && file.advanced) _command(scope),
    ];
  }

  Widget _command(ScriptScope scope) {
    final Editor editor = scope.editor;
    final AnimusDocument? npc = runnersOf(editor.store.workspace?.documents ?? const <AnimusDocument>[], scope.file.id).where((AnimusDocument each) => each.kind == DocumentKind.npc).firstOrNull;
    final String command = '/animus behaviors run ${npc?.id ?? '<npc>'} ${scope.file.id}';
    return WorkProperty(
      label: 'Command',
      control: StyledBox.text(command, tag: BoxTag.code, styles: <BoxStyle>[monoOf(WorkColors.of(context)), _code]),
      tools: <Widget>[IconButton(icon: ArcaneIcon.copy(size: IconSize.sm), tooltip: 'Copy command', size: ButtonSize.iconSm, onPressed: () => unawaited(editor.actions.copyText(command, 'Copied the command')))],
    );
  }

  static const BoxStyle _code = BoxStyle(minWidth: Length.zero, padding: Insets.symmetric(vertical: Length.px(5)), wordBreaking: WordBreaking.breakWord);

  /// The rows from top to bottom that the arrow keys go through.
  Iterable<(String, bool)> _rows(ScriptScope scope) sync* {
    Iterable<(String, bool)> of(ScriptList list) sync* {
      for (final ScriptStep step in list.steps) {
        if (step.step is! ConversationEnd) yield (scope.rowOf(step.at), step.step is ConversationLine || step.step is ConversationChoices);
        if (step.yes case final ScriptList yes) yield* of(yes);
        if (step.no case final ScriptList no) yield* of(no);
        for (final ScriptAnswer answer in step.answers) {
          yield (scope.answerRowOf(step.at, answer.index), true);
          if (answer.follows case final ScriptList follows) yield* of(follows);
        }
      }
    }

    for (final ScriptList part in scope.outline.parts) {
      yield* of(part);
    }
  }

  static const List<String> _besideText = <String>['color', 'hover', 'style', 'id'];

  /// Opens the row whose settings hold the place that somebody asked to see.
  void _openWanted(ScriptScope scope) {
    final String? wanted = scope.file.wanted;
    if (wanted == null) return;
    bool holds(String path) => pathWithin(wanted, path);
    void open(String row) => scope.file.state.open['$row settings'] = true;
    for (final ScriptList part in scope.outline.parts) {
      for (final ScriptStep step in part.all) {
        final StepNodes nodes = scope.nodes[step.at.key]!;
        switch (step.step) {
          case ConversationLine():
            if (<String>[?nodes.wait, ?nodes.sound, ?nodes.animation, for (final String part in lineParts) scope.linePath(step.at, part)].any(holds)) return open(scope.rowOf(step.at));
          case ConversationBranch():
            if (holds(nodes.main) && wanted != nodes.main && !holds('${nodes.main}.then') && !holds('${nodes.main}.else')) return open(scope.rowOf(step.at));
          case ConversationAction():
            if (holds(nodes.main) && wanted != nodes.main) return open(scope.rowOf(step.at));
          case ConversationChoices():
            for (final ScriptAnswer answer in step.answers) {
              final String path = '${scope.optionsPath(step.at)}[${answer.index}]';
              if (_besideText.any((String key) => holds('$path.$key'))) return open(scope.answerRowOf(step.at, answer.index));
            }
          default:
            break;
        }
      }
    }
  }
}

/// A part of the script with its name over it.
class _Part extends StatelessWidget {
  const _Part(this.scope, this.drag, this.part, {this.lost = false, super.key});

  final ScriptScope scope;
  final ScriptDrag drag;
  final ScriptList part;

  /// Nothing leads to it.
  final bool lost;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero, padding: Insets.only(top: Length.px(8)));
  static const BoxStyle _lost = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.spaceBetween, columnGap: Length.px(8), padding: Insets.symmetric(horizontal: Length.px(8)));
  static const BoxStyle _name = BoxStyle(weight: 600, minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);

  @override
  Widget build(BuildContext context) {
    final String title = partTitle(scope.conversation, part.block);
    return StyledBox(id: fieldId(childPath(r'$.routines', part.block)), semantics: BoxSemantics(role: BoxRole.group, label: title), styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      if (!lost)
        WorkHeading(title)
      else
        StyledBox(styles: const <BoxStyle>[
          _lost
        ], children: <Widget>[
          StyledBox.text(title, tag: BoxTag.h3, styles: <BoxStyle>[_name, BoxStyle(color: WorkColors.of(context).muted)]),
          Button.ghost(label: 'Delete', semanticLabel: 'Delete $title', size: ButtonSize.sm, onPressed: () => scope.remove('delete routine ${part.block}', 'Deleted $title', (Conversation c) => c.blocks.remove(part.block))),
        ]),
      WorkList(label: 'Steps of $title', children: <Widget>[ScriptSteps(scope, drag, part)]),
    ]);
  }
}
