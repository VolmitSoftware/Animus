import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

List<Object?> _joins(String id) => <Object?>[<String, Object?>{'id': 'join', 'event': 'player_join'}];

JsonMap _greets(String id) => behavior(id, server: true, triggers: _joins(id), steps: <Object?>[say('Welcome!')]);

extension on TestPage {
  List<Object?> get listed => asList(asMap(json(DocumentKind.serverBehaviors, DocumentKind.serverBehaviorsId))['behaviors']);

  bool runsOnServer(String id) => asMap(json(DocumentKind.behavior, id))['server'] == true;
}

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('the server behaviors at $width px', () {
      late TestPage page;

      Future<void> show({List<String> listed = const <String>['town:welcome', 'town:rules'], int more = 0}) async {
        page = await TestPage.open(
          files: filesOf(<String, Object?>{
            'behaviors/town/welcome.json': _greets('town:welcome'),
            'behaviors/town/rules.json': _greets('town:rules'),
            'behaviors/town/bell.json': behavior('town:bell', server: true, triggers: <Object?>[
              ..._joins('town:bell'),
              <String, Object?>{'id': 'hour', 'event': 'timer', 'intervalTicks': 72000},
            ], steps: <Object?>[
              say('Ding'),
            ]),
            'behaviors/town/guard.json': guard(),
            for (int at = 0; at < more; at++) 'behaviors/more/b$at.json': _greets('more:b$at'),
            'server-behaviors.json': <String, Object?>{'schemaVersion': 1, 'behaviors': <String>[...listed, for (int at = 0; at < more; at++) 'more:b$at']},
          }),
          at: '/server-behaviors/server-behaviors',
          width: width,
          advanced: true,
        );
      }

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should add a behavior that runs on the server, and offer no other', () async {
        await show();
        page.driver.button('Add a behavior').tap();
        await page.settle();
        page.driver.dialog().button(RegExp('Guard')).mustBeGone();
        page.driver.dialog().button(RegExp('Rules')).mustBeGone();
        page.driver.dialog().option(RegExp('Bell')).first.tap();
        await page.settle();
        expect(page.listed, <String>['town:welcome', 'town:rules', 'town:bell']);
      });

      test('should say what starts each', () async {
        await show(listed: const <String>['town:bell', 'town:rules']);
        expect(page.driver.button(RegExp('^1 Bell')).first.name, contains(width == 390 ? 'Player joins +1' : 'Player joins, Every hour'));
        expect(page.driver.button(RegExp('^2 Rules')).first.name, contains('Player joins'));
      });

      test('should change the order with the keys', () async {
        await show();
        page.driver.button(RegExp('^2 Rules')).first.focus();
        page.driver.press('Alt+ArrowUp');
        await page.settle();
        expect(page.listed, <String>['town:rules', 'town:welcome']);
      });

      test('should open the behavior when its row is pressed', () async {
        await show();
        page.driver.button(RegExp('^2 Rules')).first.tap();
        await page.settle();
        expect(page.address, startsWith('/behavior/town%3Arules'));
      });

      test('should take one off the list, keep the file, and bring it back', () async {
        await show();
        page.driver.button('Remove Welcome').tap();
        await page.settle();
        expect(page.listed, <String>['town:rules']);
        expect(page.json(DocumentKind.behavior, 'town:welcome'), isNotNull);
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect(page.listed, <String>['town:welcome', 'town:rules']);
      });

      test('should say what does not run, and turn it on', () async {
        await show(listed: <String>['town:guard', 'town:gone']);
        page.driver.text('Not in this workspace').first.mustExist();
        page.driver.text('Runs on NPCs').first.mustExist();
        page.driver.button('More, Guard').tap();
        await page.settle();
        page.driver.menuItem('Run on the server').tap();
        await page.settle();
        expect(page.runsOnServer('town:guard'), isTrue);
        expect(page.listed, <String>['town:guard', 'town:gone']);
      });

      test('should offer no more when the list is full', () async {
        await show(more: 254);
        expect(page.listed, hasLength(256));
        page.driver.button('Add a behavior').mustBeGone();
        page.driver.text('List full. Remove one to add another').mustExist();
      });

      test('should be left by a behavior that goes back to NPCs', () async {
        await show();
        await page.go('/behavior/town%3Awelcome');
        page.driver.button(RegExp('^Settings')).first.tap();
        await page.settle();
        page.driver.flip('Run on the server');
        await page.settle();
        expect(page.runsOnServer('town:welcome'), isFalse);
        expect(page.listed, <String>['town:rules']);
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect((page.runsOnServer('town:welcome'), page.listed.length), (true, 2));
      });
    });
  }
}
