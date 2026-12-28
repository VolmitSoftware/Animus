import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

extension on TestPage {
  List<Object?> triggersOf(String id) => asList(asMap(json(DocumentKind.behavior, id))['triggers']);
}

/// A guard who asks in one routine and has an answer lead to another, so it
/// stays a behavior with steps.
JsonMap _asking() => behavior(
      'town:asking',
      steps: <Object?>[
        ask('pass', 'Do you have a pass?', <JsonMap>[option('yes', 'Yes'), option('no', 'No')]),
        <String, Object?>{'type': 'wait', 'ticks': 20},
        say('Well?'),
      ],
      routines: <String, Object?>{'let-in': steps(<Object?>[say('Go on.'), <String, Object?>{'type': 'repeat', 'count': 2, 'body': say('Next!')}])},
      triggers: <Object?>[
        <String, Object?>{'id': 'near', 'event': 'proximity', 'radius': 5},
        answerTo('pass', 'yes', 'let-in'),
      ],
    );

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('triggers at $width px', () {
      late TestPage page;

      Future<void> show(String id) async => page = await TestPage.open(
            files: filesOf(<String, Object?>{'behaviors/town/guard.json': guard(), 'behaviors/town/asking.json': _asking()}),
            at: '/behavior/${Uri.encodeComponent(id)}',
            width: width,
            advanced: true,
          );

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should add a trigger that is ready to use when an event is picked', () async {
        await show('town:guard');
        await page.pick('Add trigger', 'Player nearby');
        final JsonMap added = asMap(page.triggersOf('town:guard').last);
        expect((added['event'], added['id']), ('proximity', 'proximity'));
        expect(page.editor.open.context!.report.errors, 0);
        page.driver.field('Radius').edit('8');
        page.driver.press('Enter');
        await page.settle();
        expect(asMap(page.triggersOf('town:guard').last)['radius'], 8);
      });

      test('should say what is gone when the event changes', () async {
        await show('town:asking');
        page.driver.button(RegExp('^Player nearby|^When a player|^Player within')).first.tap();
        await page.settle();
        await page.pick(RegExp('^Event, '), 'On click');
        expect(page.triggersOf('town:asking').first, <String, Object?>{'id': 'near', 'event': 'interaction'});
        page.driver.text(RegExp('Radius is gone')).mustExist();
      });

      test('should start another routine when Runs is changed, and the first again when it is cleared', () async {
        await show('town:guard');
        page.driver.button(RegExp('^On right-click runs Main')).first.tap();
        await page.settle();
        await page.pick(RegExp('^Runs, '), 'Alarm');
        expect(asMap(page.triggersOf('town:guard').first)['routine'], 'alarm');
        page.driver.button(RegExp('^On right-click runs Alarm')).first.mustExist();
        page.driver.button('Clear Runs').tap();
        await page.settle();
        expect(asMap(page.triggersOf('town:guard').first).containsKey('routine'), isFalse);
      });

      test('should write the click only when it is another than a right click', () async {
        await show('town:guard');
        page.driver.button(RegExp('^On right-click runs')).first.tap();
        await page.settle();
        await page.pick(RegExp('^Click, '), 'Left-click');
        expect(asMap(page.triggersOf('town:guard').first)['action'], 'attack');
        await page.pick(RegExp('^Click, '), 'Right-click');
        expect(asMap(page.triggersOf('town:guard').first).containsKey('action'), isFalse);
      });

      test('should offer the answers of the question that the behavior asks', () async {
        await show('town:asking');
        page.driver.button(RegExp('Yes')).first.tap();
        await page.settle();
        await page.pick(RegExp('^Answer, '), RegExp(r'No$'));
        expect(asMap(page.triggersOf('town:asking').last)['choice'], 'no');
      });

      test('should take a trigger out and bring it back', () async {
        await show('town:asking');
        page.driver.button(RegExp('^Remove ')).first.tap();
        await page.settle();
        expect(page.triggersOf('town:asking'), hasLength(1));
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect(page.triggersOf('town:asking'), hasLength(2));
      });
    });
  }
}
