import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

extension on TestPage {
  JsonMap get talk => asMap(json(DocumentKind.behavior, 'town:counter'));
  JsonMap get variables => asMap(talk['variables']);
}

/// Counts in a loop, so every step names the variable another way.
JsonMap _counter() => behavior(
      'town:counter',
      steps: <Object?>[
        <String, Object?>{
          'type': 'while',
          'expression': 'count < 3',
          'body': steps(<Object?>[
            <String, Object?>{'type': 'set', 'variable': 'count', 'value': <String, Object?>{'expression': 'count + 1'}},
          ]),
        },
      ],
      variables: <String, Object?>{
        'count': <String, Object?>{'type': 'integer', 'initial': 0},
      },
    );

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('variables at $width px', () {
      late TestPage page;

      setUp(() async {
        page = await TestPage.open(files: filesOf(<String, Object?>{'behaviors/town/counter.json': _counter()}), at: '/behavior/town%3Acounter', width: width, advanced: true);
        page.driver.button(RegExp('^Variables')).first.tap();
        await page.settle();
      });

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      Future<void> openCount() async {
        page.driver.button(RegExp('^count')).first.tap();
        await page.settle();
      }

      test('should add a variable of the picked type with a free name', () async {
        await page.pick('Add variable', 'Whole number');
        await page.pick('Add variable', 'Text');
        expect(page.variables.keys, <String>['count', 'count_2', 'text']);
        expect(page.variables['text'], <String, Object?>{'type': 'string', 'initial': ''});
      });

      test('should follow a new name in the steps that use the variable', () async {
        await openCount();
        page.driver.field('Name').edit('visits');
        page.driver.press('Enter');
        await page.settle();
        expect(page.variables.keys, <String>['visits']);
        final JsonMap loop = asMap(asList(asMap(asMap(page.talk['routines'])['main'])['steps']).first);
        expect(loop['expression'], 'visits < 3');
        final JsonMap set = asMap(asList(asMap(loop['body'])['steps']).first);
        expect(set['variable'], 'visits');
        expect(set['value'], <String, Object?>{'expression': 'visits + 1'});
        expect(page.editor.open.context!.report.errors, 0);
      });

      test('should start with a value of the new type when the type changes', () async {
        await openCount();
        page.driver.field('Type').choose('True or false');
        await page.settle();
        expect(page.variables['count'], <String, Object?>{'type': 'boolean', 'initial': false});
      });

      test('should say how long it is kept only when somebody shares it', () async {
        await openCount();
        page.driver.field('Kept').mustBeGone();
        page.driver.field('Shared by').choose('Each player');
        await page.settle();
        expect(page.variables['count'], <String, Object?>{'type': 'integer', 'initial': 0, 'scope': 'player', 'lifetime': 'transient'});
        page.driver.role('radio', RegExp('Saved')).tap();
        await page.settle();
        expect(asMap(page.variables['count'])['lifetime'], 'persistent');
        page.driver.field('Shared by').choose('One run');
        await page.settle();
        expect(page.variables['count'], <String, Object?>{'type': 'integer', 'initial': 0});
      });

      test('should mark the steps that miss it when the variable is removed', () async {
        page.driver.button('Remove count').tap();
        await page.settle();
        expect(page.variables, isEmpty);
        expect(page.editor.open.context!.report.errors, greaterThan(0));
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect(page.editor.open.context!.report.errors, 0);
      });
    });
  }
}
