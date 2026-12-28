import 'package:animus_editor/logic/conversation/conversation_json.dart';
import 'package:animus_editor/logic/conversation/conversation_model.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/screens/conversation/script_edits.dart';
import 'package:animus_editor/screens/conversation/script_outline.dart';
import 'package:test/test.dart';

import 'town.dart';

/// Asks, checks a flag, and has a part that only a Go to leads to.
JsonMap _talk() => behavior(
      'town:talk',
      steps: <Object?>[
        say('Hello.'),
        <String, Object?>{'type': 'action', 'capability': 'animus:play-sound', 'arguments': <String, Object?>{'sound': 'minecraft:entity.villager.yes'}},
        ask('what', 'What now?', <JsonMap>[option('bread', 'Bread'), option('more', 'More bread'), option('bye', 'Bye')]),
        <String, Object?>{
          'type': 'condition',
          'capability': 'animus:flag-state',
          'arguments': <String, Object?>{'name': 'met'},
          'then': steps(<Object?>[say('Again!'), say('You.')]),
          'else': say('Who?'),
        },
      ],
      routines: <String, Object?>{
        'bread': steps(<Object?>[say('Here.'), <String, Object?>{'type': 'call', 'routine': 'later'}]),
        'later': steps(<Object?>[say('Later.')]),
        'lost': steps(<Object?>[say('Nobody hears it.')]),
      },
      triggers: <Object?>[
        <String, Object?>{'id': 'click', 'event': 'interaction'},
        answerTo('what', 'bread', 'bread'),
        answerTo('what', 'more', 'bread'),
      ],
    );

Conversation _read() => (readConversation(_talk()) as ConversationFits).conversation;

StepAt _main(List<Object> route) => StepAt('main', route);

List<String> _lines(StepList list) => <String>[for (final ConversationStep step in list.steps) if (step is ConversationLine) step.text];

void main() {
  late Conversation talk;
  setUp(() => talk = _read());

  group('the outline of a script', () {
    test('should put the steps after an answer under the first answer that leads there', () {
      final ScriptOutline outline = ScriptOutline.of(talk);
      final List<ScriptAnswer> answers = outline.start.steps[1].answers;
      expect(answers[0].follows!.block, 'bread');
      expect((answers[1].follows, answers[1].leadsTo), (null, 'bread'));
      expect((answers[2].follows, answers[2].leadsTo), (null, null));
    });

    test('should tell a part that a Go to reaches from one that nothing reaches', () {
      final ScriptOutline outline = ScriptOutline.of(talk);
      expect(<String>[for (final ScriptList part in outline.reached) part.block], <String>['later']);
      expect(<String>[for (final ScriptList part in outline.lost) part.block], <String>['lost']);
    });

    test('should find the place in the file of every step, with the sound of a line', () {
      final Map<String, StepNodes> nodes = stepNodes(_talk(), talk);
      final StepNodes line = nodes[_main(<Object>[0]).key]!;
      expect((line.main, line.sound), (r'$.routines.main.steps[0]', r'$.routines.main.steps[1]'));
      expect(nodes[_main(<Object>[1]).key]!.main, r'$.routines.main.steps[2]');
      expect(nodes[_main(<Object>[2, 'then', 1]).key]!.main, r'$.routines.main.steps[3].then.steps[1]');
      expect(nodes[_main(<Object>[2, 'else', 0]).key]!.main, r'$.routines.main.steps[3].else');
    });
  });

  group('moving steps of a script', () {
    test('should move a line down in its list, counted in its old place', () {
      final StepList yes = (talk.blocks['main']!.steps[2] as ConversationBranch).then;
      expect(moveStepTo(talk, _main(<Object>[2, 'then', 0]), _main(<Object>[2, 'then', 2])), isTrue);
      expect(_lines(yes), <String>['You.', 'Again!']);
    });

    test('should do nothing when a step is dropped on its own place', () {
      expect(moveStepTo(talk, _main(<Object>[0]), _main(<Object>[0])), isFalse);
      expect(moveStepTo(talk, _main(<Object>[0]), _main(<Object>[1])), isFalse);
    });

    test('should refuse to move an If into itself', () {
      expect(stepFits(talk, _main(<Object>[2]), _main(<Object>[2, 'then', 0])), isFalse);
      expect(stepFits(talk, _main(<Object>[0]), _main(<Object>[2, 'then', 0])), isTrue);
    });

    test('should keep a Go to at the end and nothing behind it', () {
      const StepAt goTo = StepAt('bread', <Object>[1]);
      expect(stepFits(talk, goTo, _main(<Object>[0])), isFalse);
      expect(stepFits(talk, goTo, _main(<Object>[3])), isTrue);
      expect(stepFits(talk, _main(<Object>[0]), const StepAt('bread', <Object>[2])), isFalse);
      expect(stepFits(talk, _main(<Object>[0]), const StepAt('bread', <Object>[1])), isTrue);
    });
  });

  group('answers and lines', () {
    test('should give an answer the id of its words until something follows it', () {
      writeAnswer(talk, _main(<Object>[1]), 2, 'See you');
      writeAnswer(talk, _main(<Object>[1]), 0, 'Two loaves');
      final List<ConversationOption> options = (talk.blocks['main']!.steps[1] as ConversationChoices).options;
      expect(<String>[for (final ConversationOption each in options) each.id], <String>['bread', 'more', 'see-you']);
    });

    test('should add no ninth answer', () {
      for (int at = 0; at < 9; at++) {
        addAnswer(talk, _main(<Object>[1]), 3);
      }
      expect((talk.blocks['main']!.steps[1] as ConversationChoices).options, hasLength(8));
    });

    test('should make a line of the script of each pasted line', () {
      writeLines(talk, _main(<Object>[0]), <String>['One.', 'Two.', 'Three.']);
      expect(_lines(talk.blocks['main']!), <String>['One.', 'Two.', 'Three.']);
    });

    test('should say that a sound right after a line belongs to that line', () {
      expect(foldedInto(talk, _main(<Object>[1]), 'animus:play-sound'), isNull, reason: 'it has a sound already');
      expect(foldedInto(talk, _main(<Object>[1]), 'animus:play-animation'), 'animation');
      expect(foldedInto(talk, _main(<Object>[2]), 'animus:play-sound'), isNull, reason: 'a question stands before it');
    });
  });

  group('what an If asks', () {
    test('should keep the name of the flag as the name of the quest', () {
      final ConversationBranch branch = talk.blocks['main']!.steps[2] as ConversationBranch;
      expect(CheckKind.of(branch), CheckKind.flag);
      CheckKind.quest.ask(branch);
      expect(branch.capability, questCheck);
      expect(branch.arguments, <String, Object?>{'name': 'met', 'atLeast': 1});
      CheckKind.item.ask(branch);
      expect((CheckKind.of(branch), branch.capability), (CheckKind.item, null));
    });
  });

  group('a part whose last step is gone', () {
    test('should stay while two answers lead there, and go with the last one', () {
      talk.blocks['bread']!.steps.clear();
      dropEmptyPart(talk, 'bread');
      expect(talk.blocks, contains('bread'));
      removeAnswer(talk, _main(<Object>[1]), 1);
      dropEmptyPart(talk, 'bread');
      expect(talk.blocks, isNot(contains('bread')));
      expect((talk.blocks['main']!.steps[1] as ConversationChoices).options.first.next, isNull);
    });
  });
}
