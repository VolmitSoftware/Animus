import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/conversation/conversation_edit.dart';
import '../../logic/conversation/conversation_model.dart';
import '../../logic/suggest/field_profile.dart';
import '../../parts/game_colors.dart';
import '../../parts/text/guide_field.dart';
import 'script_drag.dart';
import 'script_edits.dart';
import 'script_fields.dart';
import 'script_line.dart';
import 'script_outline.dart';
import 'script_rows.dart' show leaveRow, rowProblems;
import 'script_scope.dart';
import 'step_acts.dart' show atEdge;

/// "Add answer" under the answers of a question.
class AddAnswer extends StatelessWidget {
  const AddAnswer(this.scope, this.at, this.count, {super.key});

  final ScriptScope scope;
  final StepAt at;
  final int count;

  @override
  Widget build(BuildContext context) => WorkMemo(
        inputs: (at.key, count, scope.file.phone),
        builder: () => ScriptAdd(
          phone: scope.file.phone,
          child: Button.outline(
            label: 'Add answer',
            icon: ArcaneIcon.plus(size: IconSize.sm),
            size: ButtonSize.sm,
            onPressed: () => scope.edit('add an answer', (Conversation c) => addAnswer(c, at, count), writes: (ScriptScope after) => after.answerRowOf(at, count)),
          ),
        ),
      );
}

/// One answer: its letter, what the player reads, and where it leads.
class ScriptAnswerRow extends StatelessWidget {
  const ScriptAnswerRow(this.scope, this.drag, this.step, this.answer, {super.key});

  final ScriptScope scope;
  final ScriptDrag drag;
  final ScriptStep step;
  final ScriptAnswer answer;

  StepAt get at => step.at;
  int get index => answer.index;
  ConversationOption get _option => answer.option;
  String get _letter => String.fromCharCode(0x61 + index);

  @override
  Widget build(BuildContext context) {
    final String row = scope.answerRowOf(at, index);
    final String path = '${scope.optionsPath(at)}[$index]';
    final bool open = scope.opened(row);
    final bool phone = scope.file.phone;
    final int count = step.answers.length;
    final int? trigger = answerTrigger(scope.document, (step.step as ConversationChoices).dialogue, _option.id);
    final String? leads = answer.leadsTo;
    final String? note = _note();
    final List<(String, WorkTone)> problems = rowProblems(scope, at, row, <String>[if (open) '$path.text' else path, if (trigger != null) '\$.triggers[$trigger]'], option: index);
    final String name = _option.text.trim().isEmpty ? 'Answer $_letter' : _option.text.trim();
    return WorkMemo(
      inputs: (
        (row, at.key, index, count, _option.text, _option.color, note, trigger, scope.lit(path)),
        (open ? scope.file : null, problems.join('\n'), leads, leads == null ? null : _title(leads), answer.follows == null, drag.held == row, phone, WorkColors.of(context)),
      ),
      builder: () {
        final ScriptLine line = ScriptLine(
          id: row,
          name: name,
          phone: phone,
          problems: problems,
          lit: scope.lit(path),
          dragged: drag.held == row,
          drag: drag.of(row, () => _gaps(count)),
          onLeave: () => leaveRow(scope, row),
          lead: ScriptWord(_letter, narrow: true),
          end: <Widget>[
            if (GameColors.of(_option.color ?? '') case final Color color) _Dot(color),
            if (note != null) ScriptPress(note, id: '$row-note', name: 'Answer settings', quiet: true, open: open, onTap: () => scope.open(row, open: !scope.latest.opened(row))),
            if (leads != null && scope.conversation.blocks.containsKey(leads))
              ScriptPress('goes to ${_title(leads)}', id: '$row-leads', quiet: true, open: false, onTap: () => _follow(row))
            else if (leads == null && answer.follows == null)
              const _Ends(),
          ],
          tools: <Widget>[
            if (leads == null && answer.follows == null)
              IconButton(icon: ArcaneIcon.cornerDownRight(size: IconSize.sm), tooltip: 'Add what follows $name', size: ButtonSize.iconSm, onPressed: () => _follow(row)),
          ],
          menu: _menu(context, row, count),
          below: <Widget>[if (open) ScriptSettings(phone: phone, children: answerSettings(scope, at, index))],
          child: GuideField(
            id: '$row-field',
            label: 'Answer $_letter',
            value: _option.text,
            quiet: true,
            placeholder: 'What the player can say',
            control: scope.desk.control(row),
            profile: FieldProfile.richText,
            onKey: (KeyPress press) => _key(press, row, count),
            onFocus: (bool on) {
              if (on && _option.text.isEmpty) scope.desk.hold(row);
            },
            onChanged: (String text) => scope.edit('change an answer', (Conversation c) => writeAnswer(c, at, index, text.replaceAll(RegExp(r'\s*\n\s*'), ' ')), coalesce: 'text $row'),
          ),
        );
        // The problems of what the answer runs lead to it as well.
        return trigger == null ? line : StyledBox(id: ScriptScope.triggerId(trigger), children: <Widget>[line]);
      },
    );
  }

  String _title(String name) => partTitle(scope.conversation, name);

  /// What is set, while the settings are closed.
  String? _note() {
    final List<String> set = <String>[
      if (_option.style case final String style) answerStyles[style] ?? style,
      if (_option.hover != null) 'Hover text',
      if (_option.color case final String color when GameColors.of(color) == null) color,
    ];
    return set.isEmpty ? null : set.join(', ');
  }

  List<ArcaneMenuItem> _menu(BuildContext context, String row, int count) {
    final bool leads = _option.next != null;
    return <ArcaneMenuItem>[
      MenuItemAction(label: leads ? 'Go to what follows' : 'Add what follows', shortcut: 'Mod+Enter', onSelect: () => _follow(row)),
      MenuItemAction(label: 'Add answer below', shortcut: 'Enter', disabled: count >= maximumOptions, onSelect: _below),
      MenuItemAction(label: 'Answer settings', onSelect: () => scope.open(row, open: true)),
      const MenuItemSeparator(),
      MenuItemAction(label: 'Move up', shortcut: 'Alt+Up', disabled: index == 0, onSelect: () => _move(-1)),
      MenuItemAction(label: 'Move down', shortcut: 'Alt+Down', disabled: index == count - 1, onSelect: () => _move(1)),
      MenuItemAction(label: 'Duplicate', shortcut: 'Mod+D', disabled: count >= maximumOptions, onSelect: _duplicate),
      const MenuItemSeparator(),
      MenuItemAction(label: 'Delete', destructive: true, onSelect: () => _delete(row)),
    ];
  }

  void _below() => scope.edit('add an answer', (Conversation c) => addAnswer(c, at, index + 1), writes: (ScriptScope after) => after.answerRowOf(at, index + 1));

  void _move(int by) => scope.edit('move an answer', (Conversation c) => moveAnswer(c, at, index, by > 0 ? index + 2 : index - 1), writes: (ScriptScope after) => after.answerRowOf(at, index + by), keeps: true);

  void _duplicate() => scope.edit('duplicate an answer', (Conversation c) => duplicateOption(c, at, index), writes: (ScriptScope after) => after.answerRowOf(at, index + 1));

  void _delete(String row) {
    if (!scope.desk.step(row, -1)) scope.desk.step(row, 1);
    scope.remove('remove an answer', 'Answer removed', (Conversation c) => removeAnswer(c, at, index), quiet: _option.text.trim().isEmpty);
  }

  /// Goes to the first step after this answer, or makes one.
  void _follow(String row) {
    final ScriptScope now = scope.latest;
    final ConversationStep? step = stepAt(now.conversation, at);
    if (step is! ConversationChoices || index >= step.options.length) return;
    final String? next = step.options[index].next;
    if (next == null || !now.conversation.blocks.containsKey(next)) {
      String name = '';
      scope.edit('add what follows', (Conversation c) => name = addFollowUp(c, at, index), writes: (ScriptScope after) => after.rowOf(StepAt(name, const <Object>[0])));
      return;
    }
    if (now.conversation.blocks[next]!.steps.isEmpty) return;
    scope.desk.go(now.rowOf(StepAt(next, const <Object>[0])));
  }

  bool _key(KeyPress press, String row, int count) {
    final bool more = press.apple ? press.meta : press.control;
    final bool plain = !more && !press.alt && !press.shift;
    final int by = press.key == BoxKey.arrowUp ? -1 : 1;
    switch (press.key) {
      case BoxKey.enter when more:
        _follow(row);
      case BoxKey.enter when !press.alt:
        if (count < maximumOptions) _below();
      case BoxKey.backspace when plain && count > 1 && (scope.desk.control(row).value?.text ?? '').isEmpty:
        _delete(row);
      case BoxKey.arrowUp || BoxKey.arrowDown when press.alt && !more:
        if (index + by >= 0 && index + by < count) _move(by);
      case BoxKey.arrowUp || BoxKey.arrowDown when plain:
        return atEdge(scope.desk.control(row), by) && scope.desk.step(row, by);
      default:
        if (!more || press.alt || press.shift || (press.place ?? press.character) != 'd') return false;
        if (count < maximumOptions) _duplicate();
    }
    return true;
  }

  /// An answer stays with its question.
  List<ScriptGap> _gaps(int count) {
    final ScriptScope now = scope.latest;
    void drop(int to) {
      if (to != index && to != index + 1) scope.edit('move an answer', (Conversation c) => moveAnswer(c, at, index, to));
    }

    return <ScriptGap>[
      for (int to = 0; to < count; to++) ScriptGap(now.answerRowOf(at, to), () => drop(to)),
      ScriptGap(now.answerRowOf(at, count - 1), () => drop(count), after: true),
    ];
  }
}

/// The color of an answer in the chat.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  static const BoxStyle _dot = BoxStyle(width: Length.px(12), height: Length.px(12), shrink: 0, corners: BoxCorners.all(Length.px(3)));

  @override
  Widget build(BuildContext context) => StyledBox(semantics: BoxSemantics.decoration, styles: <BoxStyle>[_dot, BoxStyle(background: color, outline: BoxLine(1, WorkColors.of(context).border))]);
}

/// Nothing follows the answer.
class _Ends extends StatelessWidget {
  const _Ends();

  static const BoxStyle _words = BoxStyle(fontSize: Length.px(12), padding: Insets.symmetric(horizontal: Length.px(7)), whiteSpace: WhiteSpace.nowrap);

  @override
  Widget build(BuildContext context) => StyledBox.text('ends', tag: BoxTag.span, styles: <BoxStyle>[_words, BoxStyle(color: WorkColors.of(context).muted)]);
}
