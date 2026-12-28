/// The edits of a script that a person makes in one go.
library;

import '../../logic/conversation/conversation_edit.dart';
import '../../logic/conversation/conversation_model.dart';
import '../../logic/conversation/conversation_words.dart';
import '../../logic/gui/gui_json.dart';
import 'script_outline.dart';

const String flagCheck = 'animus:flag-state', questCheck = 'animus:quest-state', permissionCheck = 'animus:has-permission';

/// A new If asks for a flag of the player.
ConversationBranch newBranch() => ConversationBranch(capability: flagCheck, arguments: <String, Object?>{'name': ''});

/// What can be added to a list.
enum StepKind {
  say('Say'),
  ask('Ask'),
  check('If'),
  act('Do'),
  goTo('Go to'),
  end('End');

  const StepKind(this.label);

  final String label;

  ConversationStep make(Conversation c) => switch (this) {
        StepKind.say => ConversationLine(''),
        StepKind.ask => newChoices(c, '', <String>['', '']),
        StepKind.check => newBranch(),
        StepKind.act => newAction(c),
        StepKind.goTo => ConversationGoto(c.entry),
        StepKind.end => ConversationEnd(),
      };

  /// Nothing can come after it.
  bool get ends => this == StepKind.goTo || this == StepKind.end;

  /// The step that a `/word` in an empty line stands for.
  static StepKind? typed(String text) => switch (text.trim().toLowerCase()) {
        '/ask' || '/question' => StepKind.ask,
        '/if' || '/condition' => StepKind.check,
        '/do' || '/action' => StepKind.act,
        '/goto' || '/go' => StepKind.goTo,
        '/end' => StepKind.end,
        _ => null,
      };
}

/// The step at [from] before the one at [to], which is counted while it still
/// stands in its old place. Returns whether it went there.
bool moveStepTo(Conversation c, StepAt from, StepAt to) {
  final StepList? source = listAt(c, from.block, from.listRoute), target = listAt(c, to.block, to.listRoute);
  final ConversationStep? step = stepAt(c, from);
  if (source == null || target == null || step == null || !stepFits(c, from, to)) return false;
  final int index = identical(source, target) && to.index > from.index ? to.index - 1 : to.index;
  if (identical(source, target) && index == from.index) return false;
  source.steps.removeAt(from.index);
  target.steps.insert(index.clamp(0, target.steps.length), step);
  return true;
}

/// Whether the step at [from] can stand before [to]: not in itself, a Go to
/// or an End only last, and nothing behind one of those.
bool stepFits(Conversation c, StepAt from, StepAt to) {
  final StepList? target = listAt(c, to.block, to.listRoute);
  final ConversationStep? step = stepAt(c, from);
  if (target == null || step == null) return false;
  if (from.block == to.block && to.route.length > from.route.length && from.route.indexed.every(((int, Object) each) => to.route[each.$1] == each.$2)) return false;
  final List<ConversationStep> others = <ConversationStep>[for (final ConversationStep each in target.steps) if (!identical(each, step)) each];
  final int index = to.index - (target.steps.take(to.index).any((ConversationStep each) => identical(each, step)) ? 1 : 0);
  if (endsList(step)) return index >= others.length && (others.isEmpty || !endsList(others.last));
  return index == 0 || !endsList(others[index - 1]);
}

ConversationChoices? _choicesAt(Conversation c, StepAt at) => switch (stepAt(c, at)) {
      final ConversationChoices choices => choices,
      _ => null,
    };

void addAnswer(Conversation c, StepAt at, int index) {
  final ConversationChoices? step = _choicesAt(c, at);
  if (step == null || step.options.length >= maximumOptions) return;
  step.options.insert(index.clamp(0, step.options.length), newOption(step, ''));
}

/// The answer at [from] before the one at [to], counted as in [moveStepTo].
void moveAnswer(Conversation c, StepAt at, int from, int to) {
  final ConversationChoices? step = _choicesAt(c, at);
  if (step == null || from >= step.options.length) return;
  step.options.insert((to > from ? to - 1 : to).clamp(0, step.options.length - 1), step.options.removeAt(from));
}

void removeAnswer(Conversation c, StepAt at, int index) {
  final ConversationChoices? step = _choicesAt(c, at);
  if (step != null && index < step.options.length) step.options.removeAt(index);
}

final RegExp _unnamed = RegExp(r'^option(-\d+)?$');

/// The words of an answer. One that nothing follows yet takes its id from
/// them, as later the trigger holds on to it.
void writeAnswer(Conversation c, StepAt at, int index, String text) {
  final ConversationChoices? step = _choicesAt(c, at);
  if (step == null || index >= step.options.length) return;
  final ConversationOption edited = step.options[index]..text = text;
  if (edited.next != null || edited.trigger != null || text.isEmpty && !_unnamed.hasMatch(edited.id)) return;
  edited.id = freeId(identifierFrom(text, fallback: 'option'), <String>[for (final ConversationOption other in step.options) if (!identical(other, edited)) other.id], length: 32);
}

/// Text that was pasted with line breaks, as a line of the script each.
void writeLines(Conversation c, StepAt at, List<String> lines) {
  if (stepAt(c, at) case final ConversationLine line) {
    line.text = lines.first;
    for (final (int index, String text) in lines.skip(1).indexed) {
      insertStep(c, at.sibling(at.index + 1 + index), ConversationLine(text));
    }
  }
}

/// What an If asks, as its list names it.
enum CheckKind {
  flag('Flag'),
  quest('Quest stage'),
  permission('Permission'),
  item('Item held'),
  relationship('Flag with this NPC'),
  expression('Expression'),
  other('Other');

  const CheckKind(this.label);

  final String label;

  static CheckKind of(ConversationBranch branch) {
    if (branch.expression case final String expression) return heldItemOf(expression) != null ? CheckKind.item : CheckKind.expression;
    return switch (branch.capability) {
      flagCheck => branch.arguments['scope'] == 'relationship' ? CheckKind.relationship : CheckKind.flag,
      questCheck => CheckKind.quest,
      permissionCheck => CheckKind.permission,
      _ => CheckKind.other,
    };
  }

  /// [branch] asks this from now on. The name of its flag or quest stays.
  void ask(ConversationBranch branch) {
    final String name = asString(branch.arguments['name']) ?? '';
    branch
      ..expression = null
      ..capability = null
      ..arguments = <String, Object?>{};
    switch (this) {
      case CheckKind.flag:
        branch
          ..capability = flagCheck
          ..arguments = <String, Object?>{'name': name};
      case CheckKind.relationship:
        branch
          ..capability = flagCheck
          ..arguments = <String, Object?>{'name': name, 'scope': 'relationship'};
      case CheckKind.quest:
        branch
          ..capability = questCheck
          ..arguments = <String, Object?>{'name': name, 'atLeast': 1};
      case CheckKind.permission:
        branch
          ..capability = permissionCheck
          ..arguments = <String, Object?>{'permission': ''};
      case CheckKind.item:
        branch.expression = heldItemExpression('minecraft:emerald');
      case CheckKind.expression || CheckKind.other:
        branch.expression = 'true';
    }
  }
}

/// What a line takes in by itself when it comes right after it: the file has
/// no other way to say that a sound or an animation belongs to a line.
String? foldedInto(Conversation c, StepAt at, String capability) {
  if (at.index == 0) return null;
  return switch (stepAt(c, at.sibling(at.index - 1))) {
    ConversationLine(:final String? sound, :final String? animation) => switch (capability) {
        playSoundCapability when sound == null && animation == null => 'sound',
        playAnimationCapability when animation == null => 'animation',
        _ => null,
      },
    _ => null,
  };
}

/// How many steps [names] hold together.
int stepsOf(Conversation c, Iterable<String> names) {
  int count(StepList list) => list.steps.fold(0, (int sum, ConversationStep step) => sum + 1 + (step is ConversationBranch ? count(step.then) + count(step.otherwise) : 0));
  return names.fold(0, (int sum, String name) => sum + (c.blocks[name] == null ? 0 : count(c.blocks[name]!)));
}

/// What a part is called: the first one, the answer that leads to it, or its
/// name.
String partTitle(Conversation c, String name) => name == c.entry ? 'Main' : blockTitle(c, name);

/// Takes the part [name] out once its last step is gone, when only one answer
/// led there: that answer ends the talk again.
void dropEmptyPart(Conversation c, String name) {
  if (name == c.entry || (c.blocks[name]?.steps.isNotEmpty ?? true)) return;
  final List<ConversationOption> leading = <ConversationOption>[];
  bool called = false;
  void look(StepList list) {
    for (final ConversationStep step in list.steps) {
      switch (step) {
        case ConversationChoices(:final List<ConversationOption> options):
          leading.addAll(options.where((ConversationOption option) => option.next == name));
        case ConversationBranch(:final StepList then, :final StepList otherwise):
          look(then);
          look(otherwise);
        case ConversationGoto(:final String target):
          called = called || target == name;
        default:
          break;
      }
    }
  }

  c.blocks.values.forEach(look);
  if (called || leading.length != 1) return;
  leading.single
    ..next = null
    ..trigger = null
    ..triggerRaw = <String, Object?>{};
  c.blocks.remove(name);
}
