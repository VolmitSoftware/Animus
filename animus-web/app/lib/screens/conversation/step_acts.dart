import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/conversation/conversation_edit.dart';
import '../../logic/conversation/conversation_json.dart';
import '../../logic/conversation/conversation_model.dart';
import '../../logic/conversation/conversation_words.dart';
import 'script_drag.dart';
import 'script_edits.dart';
import 'script_outline.dart';
import 'script_rows.dart' show ScriptSteps;
import 'script_scope.dart';

/// Puts a step of [kind] before the one at [at], or in its place. What is to
/// be filled in first takes the focus.
void putStep(ScriptScope scope, StepKind kind, StepAt at, {bool replaces = false}) => scope.edit(
      'add ${kind == StepKind.goTo ? 'a Go to' : kind.label}',
      (Conversation c) => replaces ? replaceStep(c, at, kind.make(c)) : insertStep(c, at, kind.make(c)),
      writes: kind == StepKind.say || kind == StepKind.ask ? (ScriptScope after) => after.rowOf(at) : null,
      asks: switch (kind) {
        StepKind.check => (ScriptScope after) => '${after.nodes[at.key]!.main}.arguments.name',
        StepKind.act => (ScriptScope after) => '${after.nodes[at.key]!.main}.capability',
        StepKind.goTo => (ScriptScope after) => after.nodes[at.key]!.main,
        _ => null,
      },
      starts: kind == StepKind.end ? null : at,
    );

/// The kinds of steps as entries of a menu. A Go to and an End only fit at
/// the end of a list.
List<ArcaneMenuItem> kindItems(ScriptScope scope, StepAt at, {required bool last, bool say = true}) => <ArcaneMenuItem>[
      for (final StepKind kind in StepKind.values)
        if ((last || !kind.ends) && (say || kind != StepKind.say)) MenuItemAction(label: kind.label, onSelect: () => putStep(scope, kind, at)),
    ];

/// "Add step", at the end of a list, or as a tool of its last row.
class AddScriptStep extends StatelessWidget {
  const AddScriptStep(this.scope, this.list, {this.tool = false, super.key});

  final ScriptScope scope;
  final ScriptList list;
  final bool tool;

  @override
  Widget build(BuildContext context) => WorkMemo(
        inputs: (list.end.key, tool),
        builder: () => ArcaneDropdownMenu(
          menuLabel: 'Add step',
          alignment: tool ? DropdownAlignment.right : DropdownAlignment.left,
          trigger: tool
              ? IconButton(icon: ArcaneIcon.plus(size: IconSize.sm), tooltip: 'Add step', size: ButtonSize.iconSm)
              : Button.outline(label: 'Add step', icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.sm),
          items: kindItems(scope, list.end, last: true),
        ),
      );
}

/// What can be done with the step of one row.
final class StepActs {
  StepActs(this.scope, this.list, this.step, this.row);

  final ScriptScope scope;
  final ScriptList list;
  final ScriptStep step;
  final String row;

  StepAt get at => step.at;
  bool get ends => endsList(step.step);
  bool get last => at.index == list.steps.length - 1;
  bool get up => at.index > 0 && !ends;
  bool get down => !last && !ends && !endsList(list.steps[at.index + 1].step);
  bool get _text => step.step is ConversationLine || step.step is ConversationChoices;

  String get name => switch (step.step) {
        ConversationLine(:final String text) => text.trim().isEmpty ? 'Empty line' : text.trim(),
        ConversationChoices(:final String prompt) => prompt.trim().isEmpty ? 'Empty question' : prompt.trim(),
        final ConversationStep other => stepKind(other),
      };

  List<ArcaneMenuItem> menu(BuildContext context) {
    final StepAt below = at.sibling(at.index + 1);
    return <ArcaneMenuItem>[
      if (!ends) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Add line below', shortcut: _text ? 'Enter' : null, onSelect: _lineBelow),
        MenuItemSubmenu(label: 'Add step below', children: kindItems(scope, below, last: last, say: false)),
        const MenuItemSeparator(),
      ],
      if (step.step is ConversationLine) MenuItemAction(label: 'Line settings', onSelect: () => scope.open(row, open: true)),
      if (_text) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Insert player name', onSelect: () => _insert(playerNamePlaceholder)),
        MenuItemAction(label: 'Insert NPC name', onSelect: () => _insert(npcNamePlaceholder)),
        const MenuItemSeparator(),
      ],
      if (!ends) ...<ArcaneMenuItem>[
        MenuItemAction(label: 'Move up', shortcut: 'Alt+Up', disabled: !up, onSelect: () => _move(-1)),
        MenuItemAction(label: 'Move down', shortcut: 'Alt+Down', disabled: !down, onSelect: () => _move(1)),
        MenuItemAction(label: 'Duplicate', shortcut: 'Mod+D', onSelect: _duplicate),
        const MenuItemSeparator(),
      ],
      MenuItemAction(label: 'Delete', destructive: true, onSelect: delete),
    ];
  }

  void _lineBelow() => putStep(scope, StepKind.say, at.sibling(at.index + 1));

  void _insert(String words) {
    final CaretControl control = scope.desk.control(row);
    final CaretText? now = control.value;
    if (now != null) control.edit(now.insert(words));
  }

  void _move(int by) => scope.edit('move ${_what(step.step)}', (Conversation c) => moveStep(c, at, at.index + by), writes: _text ? (ScriptScope after) => after.rowOf(at.sibling(at.index + by)) : null, keeps: true);

  void _duplicate() {
    final StepAt twin = at.sibling(at.index + 1);
    scope.edit('duplicate ${_what(step.step)}', (Conversation c) => duplicateStep(c, at), writes: _text ? (ScriptScope after) => after.rowOf(twin) : null);
  }

  static String _what(ConversationStep step) => switch (step) {
        ConversationLine() => 'a line',
        ConversationChoices() => 'a question',
        _ => 'a step',
      };

  void delete() {
    final (String done, bool quiet) = switch (step.step) {
      ConversationLine(:final String text) => ('Line removed', text.trim().isEmpty),
      ConversationChoices() => ('Question removed', false),
      ConversationGoto() || ConversationEnd() => ('${stepKind(step.step)} removed', true),
      _ => ('Step removed', false),
    };
    if (!scope.desk.step(row, -1)) scope.desk.step(row, 1);
    scope.remove('remove ${_what(step.step)}', done, (Conversation c) {
      removeStep(c, at);
      dropEmptyPart(c, at.block);
    }, quiet: quiet);
  }

  /// Text that was typed or pasted. A line of the script has no line breaks.
  void write(String text) {
    final List<String> lines = <String>[for (final String line in text.split('\n')) if (line.trim().isNotEmpty) line.trim()];
    final bool several = text.contains('\n');
    if (step.step is ConversationChoices) {
      return scope.edit('change a question', (Conversation c) {
        if (stepAt(c, at) case final ConversationChoices choices) choices.prompt = several ? lines.join(' ') : text;
      }, coalesce: 'text $row');
    }
    if (several && lines.length > 1) {
      return scope.edit('paste ${lines.length} lines', (Conversation c) => writeLines(c, at, lines), writes: (ScriptScope after) => after.rowOf(at.sibling(at.index + lines.length - 1)));
    }
    scope.edit('change a line', (Conversation c) {
      if (stepAt(c, at) case final ConversationLine line) line.text = several ? lines.join() : text;
    }, coalesce: 'text $row');
  }

  /// The keys of a row, whatever stands in it.
  bool key(KeyPress press) {
    final bool more = press.apple ? press.meta : press.control;
    final bool plain = !more && !press.alt && !press.shift;
    switch (press.key) {
      case BoxKey.arrowUp || BoxKey.arrowDown when press.alt && !more:
        final int by = press.key == BoxKey.arrowUp ? -1 : 1;
        if (by < 0 ? up : down) _move(by);
        return true;
      case BoxKey.arrowUp || BoxKey.arrowDown when plain:
        final int by = press.key == BoxKey.arrowUp ? -1 : 1;
        return (!_text || atEdge(scope.desk.control(row), by)) && scope.desk.step(row, by);
      case BoxKey.enter when _text && !more && !press.alt:
        _enter();
        return true;
      case BoxKey.backspace || BoxKey.delete when plain && !_text && !press.typing:
        delete();
        return true;
      case BoxKey.backspace when plain && _text && (scope.desk.control(row).value?.text ?? '').isEmpty && step.step is ConversationLine:
        delete();
        return true;
      default:
        if (!more || press.alt || press.shift || (press.place ?? press.character) != 'd' || ends) return false;
        _duplicate();
        return true;
    }
  }

  void _enter() {
    if (step.step case ConversationChoices(:final List<ConversationOption> options)) {
      if (options.isNotEmpty) {
        scope.desk.write(scope.latest.answerRowOf(at, 0));
      } else {
        scope.edit('add an answer', (Conversation c) => addAnswer(c, at, 0), writes: (ScriptScope after) => after.answerRowOf(at, 0));
      }
      return;
    }
    final String text = scope.desk.control(row).value?.text ?? '';
    if (text.trim().startsWith('/')) {
      final StepKind? kind = StepKind.typed(text);
      if (kind == null) return;
      if (kind.ends && !last) {
        scope.editor.toasts.say('${kind.label} works only as the last step here');
        return;
      }
      putStep(scope, kind, at, replaces: true);
    } else if (inlineChoices(text) != null) {
      scope.edit('ask a question', (Conversation c) => lineToChoices(c, at), writes: (ScriptScope after) => after.answerRowOf(at, 0));
    } else {
      _lineBelow();
    }
  }

  /// Every place that the step can be dragged to.
  List<ScriptGap> gaps() {
    final ScriptScope now = scope.latest;
    final ScriptStep? own = now.outline.at(at);
    if (own == null) return const <ScriptGap>[];
    // What stands under the row goes along, so it cannot land there.
    final Set<ScriptList> under = <ScriptList>{};
    void take(ScriptStep step) {
      for (final ScriptList list in step.lists) {
        under.add(list);
        list.steps.forEach(take);
      }
    }

    take(own);
    final List<ScriptGap> found = <ScriptGap>[];
    void look(ScriptList list) {
      if (under.contains(list)) return;
      for (int index = 0; index <= list.steps.length; index++) {
        final StepAt to = StepAt(list.block, <Object>[...list.route, index]);
        if (!stepFits(now.conversation, at, to)) continue;
        final bool stays = to == at || to == at.sibling(at.index + 1);
        void drop() {
          if (!stays) scope.edit('move ${_what(step.step)}', (Conversation c) => moveStepTo(c, at, to));
        }

        if (index < list.steps.length) {
          found.add(ScriptGap('${now.rowOf(list.steps[index].at)}-all', drop));
        } else if (list.steps.isEmpty) {
          found.add(ScriptGap(ScriptSteps.addBox(list), drop));
        } else {
          found.add(ScriptGap('${now.rowOf(list.steps.last.at)}-all', drop, after: true));
        }
      }
      for (final ScriptStep step in list.steps) {
        step.lists.forEach(look);
      }
    }

    now.outline.parts.forEach(look);
    return found;
  }
}

/// Whether the caret stands in the first line on screen of a long text, or
/// with a positive [by] in the last one.
bool atEdge(CaretControl control, int by) {
  final CaretText? now = control.value;
  if (now == null) return true;
  final BoxArea? caret = control.areaAt(now.caret), edge = control.areaAt(by < 0 ? 0 : now.text.length);
  return caret == null || edge == null || (caret.top - edge.top).abs() < 4;
}
