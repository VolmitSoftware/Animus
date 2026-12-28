import 'package:animus_editor/frame/file/file_editor.dart';
import 'package:animus_editor/logic/conversation/conversation_model.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/conversation/script_scope.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String _at = '/behavior/town%3Abaker-talk';

extension on TestPage {
  /// Opens the menu of the row [name], which waits for a mouse.
  void menuOf(String name) {
    if (driver.window.hovers) driver.role('group', name).last.hover();
    driver.button('More, $name').tap();
  }

  JsonMap get talk => asMap(json(DocumentKind.behavior, 'town:baker-talk'));

  List<Object?> steps([String routine = 'main']) => asList(asMap(asMap(talk['routines'])[routine])['steps']);

  List<Object?> get options => asList(asMap(asMap(steps()[1])['arguments'])['options']);

  List<String?> get answers => <String?>[for (final Object? each in options) asString(asMap(each)['text'])];
}

/// The texts that the NPC says in [steps].
List<String?> _said(List<Object?> steps) => <String?>[for (final Object? each in steps) if (asMap(each)['capability'] == 'animus:say') asString(asMap(asMap(each)['arguments'])['text'])];

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('a conversation at $width px', () {
      late TestPage page;

      Future<void> show({bool advanced = false}) async => page = await TestPage.open(files: bakerFiles(), at: _at, width: width, advanced: advanced);

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should have no problem when nothing was changed', () async {
        await show();
        expect(<String>[for (final Diagnostic each in page.editor.open.context!.report.problems) '${each.path} ${each.message}'], isEmpty);
      });

      test('should write the words of a line when somebody types into it', () async {
        await show();
        page.driver.field('Line').first.edit('Good morning.');
        await page.settle();
        expect(_said(page.steps()), <String>['Good morning.']);
        expect(page.steps(), hasLength(2));
      });

      test('should start a new line that takes the next words when Enter is pressed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver
          ..press('Enter')
          ..type('Fresh bread today!');
        await page.settle();
        expect(_said(page.steps()), <String>['Hello, {player_name}.', 'Fresh bread today!']);
      });

      test('should keep each line apart when somebody types faster than the page draws', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Enter');
        await page.settle();
        final FileContext file = page.editor.open.context!;
        final String row = file.state.lists.nameAt(r'$.routines.main.steps', 1)!;
        // Both before the page is drawn again.
        final ScriptScope scope = ScriptScope(file.latest, ScriptDesk(page.driver.window, () {}));
        scope
          ..edit('change a line', (Conversation c) => (c.blocks['main']!.steps[1] as ConversationLine).text = 'Fresh bread today!')
          ..edit('add Say', (Conversation c) => c.blocks['main']!.steps.insert(2, ConversationLine('And cake.')));
        await page.settle();
        expect(_said(page.steps()), <String>['Hello, {player_name}.', 'Fresh bread today!', 'And cake.']);
        expect(file.state.lists.nameAt(r'$.routines.main.steps', 1), row);
      });

      test('should wait with the problem of an empty line until somebody leaves it', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Enter');
        await page.settle();
        page.driver.text('Empty line').mustBeGone();
        page.driver.field('Question').tap();
        await page.settle();
        page.driver.text('Empty line').mustExist();
      });

      test('should remove an empty line and write on in the one above when Backspace is pressed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Enter');
        await page.settle();
        page.driver.press('Backspace');
        await page.settle();
        expect(page.steps(), hasLength(2));
        expect(page.driver.field('Line').first.isFocused, isTrue);
      });

      test('should make a question when /ask is typed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver
          ..press('Enter')
          ..type('/ask')
          ..press('Enter');
        await page.settle();
        expect(asMap(page.steps()[1])['capability'], 'animus:choices');
        expect(page.driver.field('Question').first.isFocused, isTrue);
      });

      for (final (String typed, String word) in const <(String, String)>[('/if', 'If'), ('/condition', 'If'), ('/do', 'Do'), ('/action', 'Do')]) {
        test('should make the step $word when $typed is typed', () async {
          await show();
          page.driver.field('Line').first.tap();
          page.driver
            ..press('Enter')
            ..type(typed)
            ..press('Enter');
          await page.settle();
          page.driver.text(word).mustExist();
          expect(asMap(page.steps()[1])['type'], word == 'If' ? 'condition' : 'action');
        });
      }

      for (final (String typed, String word) in const <(String, String)>[('/goto', 'Go to'), ('/end', 'End')]) {
        test('should make the last step $word when $typed is typed there', () async {
          await show();
          page.driver.field('Line').last.tap();
          page.driver
            ..press('Enter')
            ..type(typed)
            ..press('Enter');
          await page.settle();
          page.driver.text(word).mustExist();
          expect(page.steps('bread'), hasLength(3));
        });

        test('should keep the line when $typed is typed above others', () async {
          await show();
          page.driver.field('Line').first.tap();
          page.driver
            ..press('Enter')
            ..type(typed)
            ..press('Enter');
          await page.settle();
          expect(_said(page.steps()).last, typed);
          page.driver.text(RegExp('works only as the last step here')).mustExist();
        });
      }

      test('should do nothing on Enter when a word after a slash is unknown', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver
          ..press('Enter')
          ..type('/dance')
          ..press('Enter');
        await page.settle();
        expect(_said(page.steps()), <String>['Hello, {player_name}.', '/dance']);
      });

      test('should turn a line with [answers] into a question when Enter is pressed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver
          ..press('Enter')
          ..type('Hungry? [Yes] [No]')
          ..press('Enter');
        await page.settle();
        final JsonMap asked = asMap(asMap(page.steps()[1])['arguments']);
        expect(asked['prompt'], 'Hungry?');
        expect(<Object?>[for (final Object? each in asList(asked['options'])) asMap(each)['text']], <String>['Yes', 'No']);
      });

      test('should make a line of each when several lines are pasted', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Enter');
        page.driver
          ..window.clipboard = 'One.\nTwo.\n\nThree.'
          ..press('Control+v');
        await page.settle();
        expect(_said(page.steps()), <String>['Hello, {player_name}.', 'One.', 'Two.', 'Three.']);
      });

      test('should go to the first answer when Enter is pressed in a question', () async {
        await show();
        page.driver.field('Question').tap();
        page.driver.press('Enter');
        await page.settle();
        expect(page.driver.field('Answer a').isFocused, isTrue);
      });

      test('should add an answer below when Enter is pressed in one, up to eight', () async {
        await show();
        page.driver.field('Answer b').tap();
        for (int at = 0; at < 8; at++) {
          page.driver
            ..press('Enter')
            ..type('More $at');
          await page.settle();
        }
        expect(page.options, hasLength(8));
        page.driver.button('Add answer').mustBeGone();
      });

      test('should give an answer without anything after it the id of its words', () async {
        await show();
        page.driver.field('Answer b').edit('A job');
        page.driver.field('Answer a').edit('Fresh bread');
        await page.settle();
        expect(<Object?>[for (final Object? each in page.options) asMap(each)['id']], <String>['bread', 'a-job']);
      });

      test('should add what follows an answer and write there when Mod+Enter is pressed', () async {
        await show();
        page.driver.field('Answer b').tap();
        page.driver
          ..press('Control+Enter')
          ..type('We need flour.');
        await page.settle();
        final JsonMap trigger = asMap(asList(page.talk['triggers']).last);
        expect((trigger['event'], trigger['choice']), ('dialogue_choice', 'work'));
        expect(_said(page.steps('${trigger['routine']}')), <String>['We need flour.']);
      });

      test('should move the step and keep the focus when Alt and an arrow are pressed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Alt+ArrowDown');
        await page.settle();
        expect(asMap(page.steps().first)['capability'], 'animus:choices');
        expect(page.driver.field('Line').last.value, 'Hello, {player_name}.');
        expect(page.driver.field('Line').last.isFocused, isTrue);
      });

      test('should duplicate a line and an answer when Mod+D is pressed', () async {
        await show();
        page.driver.field('Line').first.tap();
        page.driver.press('Control+d');
        await page.settle();
        expect(_said(page.steps()), <String>['Hello, {player_name}.', 'Hello, {player_name}.']);
        page.driver.field('Answer b').tap();
        page.driver.press('Control+d');
        await page.settle();
        expect(asList(asMap(asMap(page.steps().last)['arguments'])['options']), hasLength(3));
      });

      test('should say how many steps are left when an answer is deleted, and bring it back', () async {
        await show();
        page.menuOf('Bread');
        page.driver.menuItem('Delete').tap();
        await page.settle();
        expect(page.answers, <String>['Work']);
        page.driver.text(RegExp(r'^Answer removed\. 2 steps after it are under Not reached')).mustExist();
        page.driver.heading('Not reached').mustExist();
        page.driver.button('Undo').tap();
        await page.settle();
        expect(page.answers, <String>['Bread', 'Work']);
        page.driver.heading('Not reached').mustBeGone();
      });

      test('should take out a part that nothing reaches when its Delete is pressed', () async {
        await show();
        page.menuOf('Bread');
        page.driver.menuItem('Delete').tap();
        await page.settle();
        page.driver.button(RegExp('^Delete ')).tap();
        await page.settle();
        expect(asMap(page.talk['routines']).keys, <String>['main']);
      });

      test('should show a set delay beside the line when its settings are closed', () async {
        await show();
        page.menuOf('Hello, {player_name}.');
        page.driver.menuItem('Line settings').tap();
        await page.settle();
        page.driver.field('Delay').edit('2 seconds');
        await page.settle();
        expect(asMap(page.steps().first), containsPair('ticks', 40));
        page.driver.button('Line settings, 2 s').tap();
        await page.settle();
        page.driver.field('Delay').mustBeGone();
        page.driver.text('2 s').mustExist();
      });

      test('should set the color and the style of an answer', () async {
        await show();
        page.menuOf('Work');
        page.driver.menuItem('Answer settings').tap();
        await page.settle();
        await page.pick(RegExp('^Color'), 'Gold');
        page.driver.field('Hover text').edit('Ask for a job');
        await page.settle();
        expect(asMap(page.options[1]), allOf(containsPair('color', 'gold'), containsPair('hover', 'Ask for a job')));
        page.driver.button('Answer settings, Hover text').mustExist();
      });

      test('should lead an answer to another part and back to nothing', () async {
        await show();
        page.menuOf('Work');
        page.driver.menuItem('Answer settings').tap();
        await page.settle();
        await page.pick(RegExp('^Leads to'), RegExp('Bread'));
        expect(asMap(asList(page.talk['triggers']).last), allOf(containsPair('choice', 'work'), containsPair('routine', 'bread')));
        page.driver.button(RegExp('^goes to')).tap();
        await page.settle();
        expect(page.driver.field('Line').at(1).isFocused, isTrue);
      });

      test('should ask for a flag first when an If is added', () async {
        await show();
        page.driver.button('Add step').last.tap();
        page.driver.menuItem(RegExp('^If')).tap();
        await page.settle();
        page.driver.type('met_baker');
        await page.settle();
        expect(asMap(page.steps().last), allOf(containsPair('type', 'condition'), containsPair('capability', 'animus:flag-state')));
        expect(asMap(asMap(page.steps().last)['arguments'])['name'], 'met_baker');
      });

      test('should check another thing and keep the name when the check is changed', () async {
        await show();
        page.driver.button('Add step').last.tap();
        page.driver.menuItem(RegExp('^If')).tap();
        await page.settle();
        page.driver.type('cargo');
        await page.settle();
        page.driver.field('Check').choose('Quest stage');
        await page.settle();
        expect(asMap(page.steps().last), allOf(containsPair('capability', 'animus:quest-state'), containsPair('arguments', <String, Object?>{'name': 'cargo', 'atLeast': 1})));
        page.driver.field('At most').tap();
        await page.settle();
        expect(asMap(page.steps().last)['arguments'], <String, Object?>{'name': 'cargo', 'atMost': 1});
      });

      test('should start a quest when that action is picked', () async {
        await show();
        page.driver.button('Add step').last.tap();
        page.driver.menuItem(RegExp('^Do')).tap();
        await page.settle();
        await page.pick(RegExp('^Action'), 'Start quest');
        page.driver.type('cargo');
        await page.settle();
        expect(asMap(page.steps().last), allOf(containsPair('capability', 'animus:set-quest-state'), containsPair('arguments', <String, Object?>{'name': 'cargo', 'value': 1})));
      });

      test('should start another way and keep the trigger when Starts is changed', () async {
        await show();
        await page.pick(RegExp('^Starts'), RegExp('^Player nearby'));
        expect(asMap(asList(page.talk['triggers']).first), allOf(containsPair('id', 'click'), containsPair('event', 'proximity'), containsPair('radius', 6)));
        page.driver.field('Radius').edit('9');
        page.driver.press('Enter');
        await page.settle();
        expect(asMap(asList(page.talk['triggers']).first)['radius'], 9);
      });

      test('should show the command when only that starts it', () async {
        await show(advanced: true);
        await page.pick(RegExp('^Starts'), RegExp('^By command'));
        page.driver.text('/animus behaviors run town/baker town:baker-talk').mustExist();
        page.driver.button('Copy command').mustExist();
      });

      test('should let another NPC say it, and take one off', () async {
        await show();
        await page.pick('Add NPC', RegExp('Smith'));
        expect(asMap(page.json(DocumentKind.npc, 'town/smith'))['behaviors'], <String>['town:baker-talk']);
        page.driver.button('Remove Baker').tap();
        await page.settle();
        expect(asMap(page.json(DocumentKind.npc, 'town/baker')).containsKey('behaviors'), isFalse);
      });
    });
  }
}
