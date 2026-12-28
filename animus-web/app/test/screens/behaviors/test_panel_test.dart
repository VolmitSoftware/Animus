import 'package:animus_editor/host/slots.dart' show StageView;
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/parts/stage/stage.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart' hide Stage, StageFrame;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

/// Asks for bread or work, and checks a quest before work is given.
JsonMap _talk(int? bubble) => behavior(
      'town:baker-talk',
      steps: <Object?>[
        say('Hello, {player_name}.', bubble: bubble),
        ask('what', 'What brings you here?', <JsonMap>[option('bread', 'Bread'), option('work', 'Work')]),
      ],
      routines: <String, Object?>{
        'bread': steps(<Object?>[say('Coming right up.')]),
        'work': steps(<Object?>[
          <String, Object?>{
            'type': 'condition',
            'capability': 'animus:has-permission',
            'arguments': <String, Object?>{'permission': 'town.worker'},
            'then': steps(<Object?>[say('Start today.')]),
            'else': steps(<Object?>[say('Come back later.')]),
          },
        ]),
      },
      triggers: <Object?>[
        <String, Object?>{'id': 'click', 'event': 'interaction'},
        answerTo('what', 'bread', 'bread'),
        answerTo('what', 'work', 'work'),
      ],
    );

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('the test at $width px', () {
      late TestPage page;

      Future<void> show({bool advanced = false, int? bubble}) async {
        page = await TestPage.open(
          files: filesOf(<String, Object?>{
            'behaviors/town/baker-talk.json': _talk(bubble),
            'npcs/town/baker.json': npc('baker', 'Baker', behaviors: <String>['town:baker-talk']),
          }),
          at: '/behavior/town%3Abaker-talk',
          width: width,
          advanced: advanced,
        );
        if (width < 760) {
          page.driver.tab('Test').tap();
          await page.settle();
        }
      }

      StageView view() => page.driver.widgets<Stage>().first.view;
      StageController stage() => view().controller;

      /// The rows over the head of the NPC, from the top.
      List<String> rows() {
        stage().frame;
        final List<WorldText> texts = stage().stage.things.whereType<WorldText>().toList()..sort((WorldText a, WorldText b) => b.place.y.compareTo(a.place.y));
        return <String>[for (final WorldText each in texts) ...each.text.split('\n')];
      }

      Future<void> run() async {
        page.driver.button('Run').tap();
        await page.settle();
      }

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should say what the player reads and follow the answer that is picked', () async {
        await show();
        page.driver.text('Not run yet').mustExist();
        await run();
        page.driver.role('list', 'Chat').text(RegExp('^Hello, ')).mustExist();
        page.driver.button('Bread').tap();
        await page.settle();
        page.driver.text('Coming right up.').last.mustExist();
        page.driver.text('End').mustExist();
      });

      test('should say its words over its head while they last', () async {
        await show(bubble: 60);
        expect(rows(), <String>['Baker']);
        await run();
        expect(rows(), <String>['Hello, Steve.', 'Baker']);
        await page.settle(const Duration(seconds: 4));
        expect(rows(), <String>['Baker']);
      });

      test('should answer with a digit and run again with Mod+Enter', () async {
        await show();
        page.driver.press('Control+Enter');
        await page.settle();
        page.driver.press('2');
        await page.settle();
        page.driver.text('Start today.').last.mustExist();
        page.driver.press('Control+Enter');
        await page.settle();
        page.driver.role('list', 'Chat').text('Start today.').mustBeGone();
      });

      test('should take back the last answer', () async {
        await show();
        await run();
        page.driver.button('Bread').tap();
        await page.settle();
        page.driver.button('Take back the last answer').tap();
        await page.settle();
        page.driver.role('list', 'Chat').text('Coming right up.').mustBeGone();
        page.driver.button('Work').mustExist();
      });

      test('should go the other way when an assumption is turned over', () async {
        await show();
        await run();
        page.driver.button('Work').tap();
        await page.settle();
        page.driver.text('Start today.').last.mustExist();
        page.driver.flip(RegExp('town.worker'));
        await page.settle();
        page.driver.role('list', 'Chat').text('Come back later.').mustExist();
        page.driver.role('list', 'Chat').text('Start today.').mustBeGone();
      });

      test('should play the words as they are written now', () async {
        await show();
        await run();
        if (width < 760) {
          page.driver.tab('Conversation').tap();
          await page.settle();
        }
        page.driver.field('Line').first.edit('Good evening.');
        await page.settle();
        if (width < 760) {
          page.driver.tab('Test').tap();
          await page.settle();
        }
        page.driver.role('list', 'Chat').text('Good evening.').mustExist();
      });

      test('should lead from a line to its step', () async {
        await show();
        await run();
        page.driver.button('Bread').tap();
        await page.settle();
        page.driver.role('list', 'Chat').button(RegExp('Coming right up')).tap();
        await page.settle();
        expect(page.driver.field('Line').at(1).isFocused, isTrue);
      });
    });
  }
}
