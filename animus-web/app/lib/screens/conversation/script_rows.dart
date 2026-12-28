import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/conversation/conversation_check.dart';
import '../../logic/conversation/conversation_edit.dart' show maximumOptions;
import '../../logic/conversation/conversation_model.dart';
import '../../logic/conversation/conversation_words.dart';
import '../../logic/suggest/field_profiles.dart' show argumentProfile;
import '../../logic/words.dart';
import '../../model/animus_document.dart';
import '../../parts/form/setting_row.dart' show changeStep, leaveField, problemWords;
import '../../parts/pick/pick_field.dart';
import '../../parts/text/guide_field.dart';
import '../../parts/text/guide_names.dart';
import '../behavior/step_list.dart' show StepRule;
import '../test/running_step.dart';
import 'answer_rows.dart';
import 'script_drag.dart';
import 'script_edits.dart';
import 'script_fields.dart';
import 'script_line.dart';
import 'script_outline.dart';
import 'script_scope.dart';
import 'step_acts.dart';

/// The steps of a part or of one side of an If, with what stands under them.
class ScriptSteps extends StatelessWidget {
  const ScriptSteps(this.scope, this.drag, this.list, {this.inner = false, super.key});

  final ScriptScope scope;
  final ScriptDrag drag;
  final ScriptList list;

  /// Stands under a row of the script.
  final bool inner;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => list.route.isEmpty ? GuideNames(behavior: scope.desk.namesIn(list.block, scope.steps), child: _all()) : _all();

  Widget _all() => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        for (final ScriptStep step in list.steps) _step(step),
        // Under a row that has steps, the tools of the last one add another.
        if (!list.ended && (!inner || list.steps.isEmpty)) ScriptAdd(key: const ValueKey<String>('add'), id: addBox(list), phone: scope.file.phone, child: AddScriptStep(scope, list)),
      ]);

  Widget _step(ScriptStep step) {
    final String row = scope.rowOf(step.at);
    final bool phone = scope.file.phone;
    return StyledBox(key: ValueKey<String>(row), id: '$row-all', styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      ScriptStepRow(scope, drag, list, step, row, inner: inner),
      if (step.step case final ConversationChoices choices)
        StepRule(phone: phone, children: <Widget>[
          for (final ScriptAnswer answer in step.answers) ...<Widget>[
            ScriptAnswerRow(scope, drag, step, answer, key: ValueKey<String>(scope.answerRowOf(step.at, answer.index))),
            if (answer.follows case final ScriptList follows)
              StepRule(key: ValueKey<String>('after ${scope.answerRowOf(step.at, answer.index)}'), phone: phone, children: <Widget>[ScriptSteps(scope, drag, follows, inner: true)]),
          ],
          if (choices.options.length < maximumOptions) AddAnswer(scope, step.at, choices.options.length, key: const ValueKey<String>('add answer')),
        ]),
      if (step.yes case final ScriptList yes) StepRule(phone: phone, children: <Widget>[_Side('Yes', phone: phone, child: ScriptSteps(scope, drag, yes, inner: true)), _Side('No', phone: phone, child: ScriptSteps(scope, drag, step.no!, inner: true))]),
    ]);
  }

  /// The box of the button at the end of [list], where a row can land.
  static String addBox(ScriptList list) => 'script-add-${list.end.key}';
}

/// One side of an If. Its name stands before the steps, or over them where
/// there is little room.
class _Side extends StatelessWidget {
  const _Side(this.name, {required this.phone, required this.child});

  final String name;
  final bool phone;
  final Widget child;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, minWidth: Length.zero);
  static const BoxStyle _grow = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _word = BoxStyle(width: Length.px(32), shrink: 0, height: Length.px(28), display: BoxDisplay.flex, align: BoxAlign.center, padding: Insets.only(left: Length.px(7)), fontSize: Length.px(12), weight: 600, on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(height: Length.px(44)))]);
  static const BoxStyle _over = BoxStyle(width: Length.full, on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(height: Length.px(26)))]);

  @override
  Widget build(BuildContext context) => StyledBox(
        semantics: BoxSemantics(role: BoxRole.group, label: name),
        styles: <BoxStyle>[if (!phone) _row],
        children: <Widget>[
          StyledBox.text(name, styles: <BoxStyle>[_word, if (phone) _over, BoxStyle(color: WorkColors.of(context).muted)]),
          StyledBox(styles: const <BoxStyle>[_grow], children: <Widget>[child]),
        ],
      );
}

/// What is wrong at a row: what the script knows of, else what the check of
/// the file found at [paths].
List<(String, WorkTone)> rowProblems(ScriptScope scope, StepAt at, String row, List<String> paths, {int? option}) {
  if (scope.desk.held == row) return const <(String, WorkTone)>[];
  final List<ConversationIssue> issues = issuesAt(scope.issues, at, option: option);
  if (issues.isNotEmpty) return <(String, WorkTone)>[for (final ConversationIssue issue in issues) (withoutPoint(issue.message), issue.error ? WorkTone.problem : WorkTone.warning)];
  return <(String, WorkTone)>{
    for (final String path in paths)
      for (final Diagnostic each in scope.file.problemsAt(path)) (problemWords(scope.file, each), each.severity == DiagnosticSeverity.error ? WorkTone.problem : WorkTone.warning),
  }.toList();
}

class ScriptStepRow extends StatelessWidget {
  const ScriptStepRow(this.scope, this.drag, this.list, this.step, this.row, {required this.inner, super.key});

  final ScriptScope scope;
  final ScriptDrag drag;
  final ScriptList list;
  final ScriptStep step;
  final String row;
  final bool inner;

  StepAt get at => step.at;
  StepNodes get _nodes => scope.nodes[at.key]!;

  /// Places whose settings stand under the row and say their problems.
  List<String> get _settings => switch (step.step) {
        ConversationLine() => <String>[for (final String part in lineParts) scope.linePath(at, part)],
        _ => const <String>[],
      };

  @override
  Widget build(BuildContext context) {
    final ConversationStep here = step.step;
    final bool open = scope.opened(row);
    final bool holds = here is ConversationBranch || here is ConversationAction;
    final List<(String, WorkTone)> problems = rowProblems(scope, at, row, <String>[
      if (here is ConversationLine) '${_nodes.main}.arguments.text',
      if (here is ConversationLine) '${_nodes.main}.templates',
      if (here is ConversationChoices) '${_nodes.main}.arguments.prompt',
      if (here is ConversationGoto) _nodes.main,
      if (holds && !open) _nodes.main,
      if (!open) ..._settings,
    ]);
    final StepActs acts = StepActs(scope, list, step, row);
    return WorkMemo(
      inputs: (
        (row, at.key, _said(here), open ? scope.file : null, problems.join('\n'), scope.lit(_nodes.main)),
        (drag.held == row, scope.file.phone, scope.file.advanced, acts.up, acts.down, acts.last, inner, WorkColors.of(context)),
      ),
      builder: () => ScriptLine(
        id: row,
        name: acts.name,
        phone: scope.file.phone,
        problems: problems,
        lit: scope.lit(_nodes.main),
        dragged: drag.held == row,
        drag: drag.of(row, acts.gaps),
        onKey: here is ConversationLine || here is ConversationChoices ? null : acts.key,
        onLeave: () => leaveRow(scope, row),
        lead: switch (here) {
          ConversationLine() || ConversationChoices() => null,
          _ => ScriptWord(stepKind(here)),
        },
        end: <Widget>[
          RunningMark(scope.file.id, <String>{_nodes.main, ?_nodes.wait, ?_nodes.sound, ?_nodes.animation}),
          if (here is ConversationLine)
            if (lineNote(here) case final String note)
              ScriptPress(note, id: '$row-note', name: 'Line settings', quiet: true, open: open, onTap: () => scope.open(row, open: !scope.latest.opened(row))),
        ],
        tools: <Widget>[if (inner && acts.last && !acts.ends && !scope.file.phone) AddScriptStep(scope, list, tool: true)],
        menu: acts.menu(context),
        below: <Widget>[if (open) ScriptSettings(phone: scope.file.phone, children: stepSettings(scope, at, here))],
        child: _child(here, open: open, acts: acts),
      ),
    );
  }

  /// What the row says, compared with `==`.
  Object _said(ConversationStep here) => switch (here) {
        ConversationLine() => (here.text, lineNote(here)),
        ConversationChoices(:final String prompt, :final List<ConversationOption> options) => (prompt, options.length),
        ConversationBranch() => conditionLabel(here),
        ConversationAction(:final String capability, :final Map<String, Object?> arguments) => actionLabel(capability, arguments, names: scope.steps.nameOf),
        ConversationGoto(:final String target) => (target, scope.conversation.blocks.containsKey(target) ? partTitle(scope.conversation, target) : null),
        ConversationEnd() => 'end',
      };

  Widget _child(ConversationStep here, {required bool open, required StepActs acts}) => switch (here) {
        ConversationLine(:final String text) => _text(text, acts, capability: sayCapability, argument: 'text', label: 'Line', placeholder: 'What the NPC says'),
        ConversationChoices(:final String prompt) => _text(prompt, acts, capability: choicesCapability, argument: 'prompt', label: 'Question', placeholder: 'What the NPC asks'),
        ConversationBranch() => _press(inSentence(conditionLabel(here)), open, 'If'),
        ConversationAction(:final String capability, :final Map<String, Object?> arguments) => _press(actionLabel(capability, arguments, names: scope.steps.nameOf), open, 'Do'),
        ConversationGoto(:final String target) => _goTo(target),
        ConversationEnd() => const StyledBox(),
      };

  Widget _press(String words, bool open, String name) => ScriptPress(words, id: '$row-field', name: name, open: open, onTap: () => scope.open(row, open: !scope.latest.opened(row)));

  Widget _goTo(String target) => PickField<String>(
        id: '$row-field',
        label: 'Go to',
        value: target,
        shown: target.isEmpty ? null : (scope.conversation.blocks.containsKey(target) ? partTitle(scope.conversation, target) : target),
        placeholder: 'Pick a part',
        picks: () => partPicks(scope.latest),
        onPicked: (String next) => scope.edit(changeStep('Go to'), (Conversation c) {
          if (stepAt(c, at) case final ConversationGoto goTo) goTo.target = next;
        }),
      );

  Widget _text(String text, StepActs acts, {required String capability, required String argument, required String label, required String placeholder}) => GuideField(
        id: '$row-field',
        label: label,
        value: text,
        quiet: true,
        placeholder: placeholder,
        control: scope.desk.control(row),
        profile: argumentProfile(capability, argument),
        onKey: acts.key,
        onFocus: (bool on) {
          if (on && text.isEmpty) scope.desk.hold(row);
        },
        onChanged: acts.write,
      );
}

/// An edit after this one is another step of Undo.
void leaveRow(ScriptScope scope, String row) {
  scope.desk.leave(row);
  leaveField(scope.file);
}

/// The parts of a conversation by what they are called.
List<Pick<String>> partPicks(ScriptScope scope) => <Pick<String>>[
      for (final String name in scope.conversation.blocks.keys)
        Pick<String>(name, partTitle(scope.conversation, name), detail: scope.file.advanced ? name : null, words: <String>[name]),
    ];
