import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String _at = '/behavior/town%3Aguard';

extension on TestPage {
  JsonMap get guard => asMap(json(DocumentKind.behavior, 'town:guard'));

  JsonMap routine([String name = 'main']) => asMap(asMap(guard['routines'])[name]);

  List<Object?> steps([String name = 'main']) => asList(routine(name)['steps']);

  /// The row of a step.
  PageFind row(Pattern name) => driver.button(name);

  /// Opens the menu [button] and takes [name].
  Future<void> choose(Pattern button, Pattern name) async {
    driver.button(button).first.tap();
    await settle();
    driver.menuItem(name).tap();
    await settle();
  }
}

/// What a step is, in a word: its type, or what it does.
List<String?> _kinds(List<Object?> steps) => <String?>[for (final Object? each in steps) asString(asMap(each)['capability'])?.substring('animus:'.length) ?? asString(asMap(each)['type'])];

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('the steps of a behavior at $width px', () {
      late TestPage page;

      Future<void> show({bool advanced = true}) async => page = await TestPage.open(files: guardFiles(), at: _at, width: width, advanced: advanced);

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should have no problem and change nothing when it is only read', () async {
        await show();
        expect(page.editor.open.context!.report.problems, isEmpty);
        expect(_kinds(page.steps()), <String>['say', 'wait', 'flag-state', 'repeat']);
      });

      test('should open the settings of a step and write what is typed', () async {
        await show();
        page.driver.field('Text').mustBeGone();
        page.driver.button('Say: Halt!').first.tap();
        await page.settle();
        page.driver.field('Text').edit('Stop!');
        await page.settle();
        expect(asMap(page.steps().first)['arguments'], <String, Object?>{'text': 'Stop!'});
        page.driver.button('Say: Stop!').first.tap();
        await page.settle();
        page.driver.field('Text').mustBeGone();
      });

      test('should take the id of a file that only the server has', () async {
        await show();
        page.driver.button('Add step').at(3).tap();
        await page.settle();
        page.driver.focused.edit('open shop');
        await page.settle();
        page.driver.focused.press('Enter');
        await page.settle();
        expect(asMap(page.steps().last)['capability'], 'animus:open-shop');
        await page.pick(RegExp('^Shop, '), 'Use town:forge', search: 'town:forge');
        expect(asMap(page.steps().last)['arguments'], <String, Object?>{'shop': 'town:forge'});
        page.driver.text(RegExp('ot in this workspace')).mustExist();
      });

      test('should add a step at the end and wait in its first field', () async {
        await show();
        // The first two belong to the If, the third to the loop.
        page.driver.button('Add step').at(3).tap();
        await page.settle();
        page.driver.dialog().option('Say').tap();
        await page.settle();
        expect(page.driver.field('Text').isFocused, isTrue);
        page.driver.type('Move along.');
        await page.settle();
        expect(asMap(page.steps().last)['arguments'], <String, Object?>{'text': 'Move along.'});
      });

      test('should add a step to the Yes of an If when its own list is used', () async {
        await show();
        page.driver.button('Add step').first.tap();
        await page.settle();
        page.driver.dialog().option('Set flag').tap();
        await page.settle();
        expect(_kinds(asList(asMap(asMap(page.steps()[2])['then'])['steps'])), <String>['say', 'set-flag']);
      });

      test('should make a list of the No when a second step is added to it', () async {
        await show();
        page.driver.button('Add step').at(1).tap();
        await page.settle();
        page.driver.dialog().option('Wait').tap();
        await page.settle();
        final JsonMap no = asMap(asMap(page.steps()[2])['else']);
        expect(no['type'], 'sequence');
        expect(_kinds(asList(no['steps'])), <String>['say', 'wait']);
      });

      test('should copy a step with the keys and paste it into another routine', () async {
        await show();
        page.row('Repeat 2 times').focus();
        page.driver.press('Control+c');
        await page.settle();
        page.row('Say: Alarm!').focus();
        page.driver.press('Control+v');
        await page.settle();
        expect(_kinds(page.steps('alarm')), <String>['say', 'repeat']);
        expect(_kinds(page.steps()), <String>['say', 'wait', 'flag-state', 'repeat']);
      });

      test('should duplicate and delete with the keys, and bring it back with Undo', () async {
        await show();
        page.row('Say: Halt!').focus();
        page.driver.press('Control+d');
        await page.settle();
        expect(_kinds(page.steps()).take(2), <String>['say', 'say']);
        page.row(RegExp('^If flag')).focus();
        page.driver.press('Delete');
        await page.settle();
        expect(_kinds(page.steps()), <String>['say', 'say', 'wait', 'repeat']);
        page.driver.text(RegExp('and the 2 steps in it')).mustExist();
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect(_kinds(page.steps()), contains('flag-state'));
      });

      test('should move a step with Alt and an arrow and keep the focus', () async {
        await show();
        page.row('Say: Halt!').focus();
        page.driver.press('Alt+ArrowDown');
        await page.settle();
        expect(_kinds(page.steps()).take(2), <String>['wait', 'say']);
        expect(page.row('Say: Halt!').isFocused, isTrue);
      });

      test('should walk the rows and fold a loop with the arrows', () async {
        await show();
        page.row('Repeat 2 times').focus();
        page.driver.press('ArrowLeft');
        await page.settle();
        page.driver.button('Say: Hm.').mustBeGone();
        page.driver.press('ArrowRight');
        await page.settle();
        page.driver.button('Say: Hm.').first.mustExist();
      });

      test('should keep the text when Say turns into another action with one', () async {
        await show();
        page.driver.button('Say: Halt!').first.tap();
        await page.settle();
        await page.pick(RegExp('^Step, '), 'Title');
        expect(asMap(page.steps().first)['capability'], 'animus:title');
        await page.pick(RegExp('^Step, '), 'Wait');
        expect(page.steps().first, <String, Object?>{'type': 'wait', 'ticks': 1});
      });

      test('should read a time in words and say how long the ticks are', () async {
        await show();
        page.driver.button(RegExp('^Wait 40')).first.tap();
        await page.settle();
        page.driver.field('Time').edit('3 seconds');
        await page.settle();
        expect(asMap(page.steps()[1])['ticks'], 60);
        page.driver.text('60 ticks').mustExist();
        page.driver.field('Time').edit('soon');
        await page.settle();
        expect(asMap(page.steps()[1])['ticks'], 60);
        page.driver.text(RegExp('^Type ticks or a time')).mustExist();
      });

      test('should take the text from a variable when that source is picked', () async {
        await show();
        page.driver.button('Say: Halt!').first.tap();
        await page.settle();
        await page.choose('Fill Text from', 'From a variable');
        await page.pick(RegExp('^Text, '), RegExp('^title'));
        expect(asMap(asMap(page.steps().first)['bindings'])['/text'], <String, Object?>{'variable': 'title'});
      });

      test('should add a routine, name it at once, and rename what runs it', () async {
        await show();
        page.driver.button('Add routine').tap();
        await page.settle();
        page.driver.field(RegExp('^Name of')).edit('chase');
        page.driver.press('Enter');
        await page.settle();
        expect(asMap(page.guard['routines']).keys, <String>['main', 'alarm', 'chase']);
        await page.choose('More, Main', 'Rename');
        page.driver.field('Name of Main').edit('watch');
        page.driver.press('Enter');
        await page.settle();
        expect(page.guard['entry'], 'watch');
        expect(asMap(page.guard['routines']).keys, <String>['watch', 'alarm', 'chase']);
      });

      test('should refuse the name of another routine', () async {
        await show();
        await page.choose('More, Alarm', 'Rename');
        page.driver.field('Name of Alarm').edit('main');
        page.driver.press('Enter');
        await page.settle();
        expect(asMap(page.guard['routines']).keys, <String>['main', 'alarm']);
        page.driver.press('Escape');
        await page.settle();
        page.driver.field('Name of Alarm').mustBeGone();
      });

      test('should delete a routine with its step and say so', () async {
        await show();
        await page.choose('More, Alarm', 'Delete routine');
        expect(asMap(page.guard['routines']).keys, <String>['main']);
        page.driver.text('Deleted Alarm and its step').mustExist();
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect(asMap(page.guard['routines']).keys, <String>['main', 'alarm']);
      });

      test('should open the way to a setting deep inside when something leads there', () async {
        await show();
        page.driver.button(RegExp('^Main')).first.tap();
        await page.settle();
        page.driver.button('Say: Pass, friend.').mustBeGone();
        page.driver.run(() => page.editor.actions.openAt(DocumentKind.behavior, 'town:guard', r'$.routines.main.steps[2].then.steps[0].arguments.text'));
        await page.settle();
        expect(page.driver.field('Text').value, 'Pass, friend.');
        expect(page.driver.field('Text').isFocused, isTrue);
      });

      test('should read as sentences in Simple, and lead to its steps', () async {
        await show(advanced: false);
        page.driver.button('Add step').mustBeGone();
        page.driver.text(RegExp('Halt!')).first.mustExist();
        page.driver.text(RegExp('Alarm!')).first.mustExist();
        page.driver.button('Edit in Advanced').tap();
        await page.settle();
        page.driver.button('Add step').first.mustExist();
      });
    });
  }
}
