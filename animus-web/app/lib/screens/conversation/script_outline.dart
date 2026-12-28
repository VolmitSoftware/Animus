/// How a conversation is laid out as a script, and where its steps stand in
/// the file.
library;

import '../../logic/conversation/conversation_edit.dart' show unreachedBlocks;
import '../../logic/conversation/conversation_json.dart';
import '../../logic/conversation/conversation_model.dart';
import '../../logic/gui/gui_json.dart';
import '../../model/animus_document.dart';
import '../behavior/step_place.dart';

/// How a behavior reads as a conversation, kept while its file is the same.
final Expando<ConversationRead> _reads = Expando<ConversationRead>('conversation');

ConversationRead conversationIn(AnimusDocument document) => _reads[document] ??= readConversation(asMap(document.json));

/// Go to and End: nothing can come after them.
bool endsList(ConversationStep step) => step is ConversationGoto || step is ConversationEnd;

/// The steps of a part, or of one side of an If.
final class ScriptList {
  const ScriptList(this.block, this.route, this.steps);

  final String block;
  final List<Object> route;
  final List<ScriptStep> steps;

  bool get ended => steps.isNotEmpty && endsList(steps.last.step);

  /// Where a step after the last one stands.
  StepAt get end => StepAt(block, <Object>[...route, steps.length]);

  /// The steps in it, with those of its answers and sides.
  Iterable<ScriptStep> get all sync* {
    for (final ScriptStep step in steps) {
      yield step;
      for (final ScriptList list in step.lists) {
        yield* list.all;
      }
    }
  }
}

final class ScriptStep {
  const ScriptStep(this.at, this.step, {this.answers = const <ScriptAnswer>[], this.yes, this.no});

  final StepAt at;
  final ConversationStep step;
  final List<ScriptAnswer> answers;
  final ScriptList? yes, no;

  /// What stands under it.
  Iterable<ScriptList> get lists => <ScriptList>[?yes, ?no, for (final ScriptAnswer answer in answers) ?answer.follows];
}

final class ScriptAnswer {
  const ScriptAnswer(this.index, this.option, {this.follows, this.leadsTo});

  final int index;
  final ConversationOption option;

  /// The steps after it, which stand under the first answer that leads there.
  final ScriptList? follows;

  /// The part it goes to, which stands elsewhere in the script.
  final String? leadsTo;
}

/// The whole script: what a start runs, then the parts that only a Go to
/// reaches, and those that nothing reaches.
final class ScriptOutline {
  ScriptOutline(this.start, this.reached, this.lost);

  factory ScriptOutline.of(Conversation conversation) => _Outliner(conversation).read();

  final ScriptList start;
  final List<ScriptList> reached, lost;

  Iterable<ScriptList> get parts => <ScriptList>[start, ...reached, ...lost];

  late final Map<String, ScriptStep> _steps = <String, ScriptStep>{for (final ScriptList part in parts) for (final ScriptStep step in part.all) step.at.key: step};

  ScriptStep? at(StepAt at) => _steps[at.key];
}

class _Outliner {
  _Outliner(this.conversation);

  final Conversation conversation;
  final Set<String> _drawn = <String>{};

  ScriptOutline read() {
    final ScriptList start = _part(conversation.entry);
    final Set<String> unreached = unreachedBlocks(conversation).toSet();
    final List<String> left = <String>[for (final String name in conversation.blocks.keys) if (!_drawn.contains(name)) name];
    // A part that an answer of another one leads to stands under that answer.
    final Set<String> led = <String>{
      for (final String name in left)
        for (final ConversationChoices choices in choicesIn(conversation.blocks[name]!))
          for (final ConversationOption option in choices.options)
            if (option.next != null && option.next != name) option.next!,
    };
    final List<ScriptList> reached = <ScriptList>[], lost = <ScriptList>[];
    for (final String name in <String>[...left.where((String name) => !led.contains(name)), ...left.where(led.contains)]) {
      if (!_drawn.contains(name)) (unreached.contains(name) ? lost : reached).add(_part(name));
    }
    return ScriptOutline(start, reached, lost);
  }

  ScriptList _part(String name) {
    _drawn.add(name);
    return _list(conversation.blocks[name]!, name, const <Object>[]);
  }

  ScriptList _list(StepList list, String block, List<Object> route) => ScriptList(block, route, <ScriptStep>[
        for (final (int index, ConversationStep step) in list.steps.indexed) _step(step, StepAt(block, <Object>[...route, index])),
      ]);

  ScriptStep _step(ConversationStep step, StepAt at) => switch (step) {
        ConversationBranch() => ScriptStep(at, step, yes: _list(step.then, at.block, <Object>[...at.route, 'then']), no: _list(step.otherwise, at.block, <Object>[...at.route, 'else'])),
        ConversationChoices() => ScriptStep(at, step, answers: <ScriptAnswer>[for (final (int index, ConversationOption option) in step.options.indexed) _answer(index, option)]),
        _ => ScriptStep(at, step),
      };

  ScriptAnswer _answer(int index, ConversationOption option) {
    final String? next = option.next;
    if (next == null) return ScriptAnswer(index, option);
    if (_drawn.contains(next) || !conversation.blocks.containsKey(next)) return ScriptAnswer(index, option, leadsTo: next);
    return ScriptAnswer(index, option, follows: _part(next));
  }
}

/// Where the parts of one step stand in the file. A line can have up to four:
/// the time before it, what it says, its sound and its animation.
final class StepNodes {
  const StepNodes(this.place, this.index, {this.wait, this.sound, this.animation});

  /// The step itself.
  final StepPlace place;
  final int index;
  final String? wait, sound, animation;

  String get main => place.at(index);
}

/// The place in [behavior] of every step of [conversation], which was read
/// from it, by [StepAt.key].
Map<String, StepNodes> stepNodes(JsonMap behavior, Conversation conversation) {
  final Map<String, StepNodes> found = <String, StepNodes>{};
  void walk(Object? value, List<JsonStep> path, StepList list, String block, List<Object> route) {
    final JsonMap node = asMap(value);
    final List<(StepPlace, int)> nodes = node['type'] == 'sequence' ? _flat(node, path) : <(StepPlace, int)>[(StepPlace.single(path), 0)];
    int next = 0;
    String take() {
      final (StepPlace place, int index) = nodes[next++];
      return place.at(index);
    }

    for (final (int index, ConversationStep step) in list.steps.indexed) {
      final StepAt at = StepAt(block, <Object>[...route, index]);
      if (step is! ConversationLine) {
        final (StepPlace place, int spot) = nodes[next++];
        found[at.key] = StepNodes(place, spot);
        if (step is! ConversationBranch) continue;
        final List<JsonStep> here = place.stepsAt(spot);
        walk(readIn(behavior, <JsonStep>[...here, 'then']), <JsonStep>[...here, 'then'], step.then, block, <Object>[...at.route, 'then']);
        if (step.otherwise.steps.isNotEmpty) walk(readIn(behavior, <JsonStep>[...here, 'else']), <JsonStep>[...here, 'else'], step.otherwise, block, <Object>[...at.route, 'else']);
        continue;
      }
      final (StepPlace, int) first = nodes[next];
      final String? wait = asMap(readIn(behavior, first.$1.stepsAt(first.$2)))['type'] == 'wait' ? take() : null;
      final (StepPlace place, int spot) = nodes[next++];
      found[at.key] = StepNodes(place, spot, wait: wait, sound: step.sound == null ? null : take(), animation: step.animation == null ? null : take());
    }
  }

  final JsonMap routines = asMap(behavior['routines']);
  for (final MapEntry<String, StepList> block in conversation.blocks.entries) {
    if (block.value.steps.isEmpty) continue;
    walk(routines[block.key], <JsonStep>['routines', block.key], block.value, block.key, const <Object>[]);
  }
  return found;
}

/// The nodes of a sequence, those of a sequence in it in its place.
List<(StepPlace, int)> _flat(JsonMap sequence, List<JsonStep> path) {
  final StepPlace place = StepPlace.list(<JsonStep>[...path, 'steps']);
  return <(StepPlace, int)>[
    for (final (int index, Object? child) in asList(sequence['steps']).indexed)
      if (asMap(child)['type'] == 'sequence') ..._flat(asMap(child), place.stepsAt(index)) else (place, index),
  ];
}

/// The trigger of [behavior] that starts it, or null when only a command does.
int? startTrigger(JsonMap behavior) {
  final int at = asList(behavior['triggers']).indexWhere((Object? each) => const <String>{'interaction', 'proximity'}.contains(asMap(each)['event']));
  return at < 0 ? null : at;
}

/// The trigger that runs what follows the answer [option] to [dialogue].
int? answerTrigger(JsonMap behavior, String dialogue, String option) {
  final int at = asList(behavior['triggers']).indexWhere((Object? each) => asMap(each)['event'] == 'dialogue_choice' && asMap(each)['dialogue'] == dialogue && asMap(each)['choice'] == option);
  return at < 0 ? null : at;
}
