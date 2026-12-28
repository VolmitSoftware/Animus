import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/gui/action_names.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

void main() {
  group('withActionTarget', () {
    test('should rename the target wherever an action names it', () {
      final JsonMap json = <String, Object?>{
        'actions': <Object?>[
          <String, Object?>{'type': 'navigate', 'target': 'news'},
          <String, Object?>{
            'type': 'if',
            'then': <Object?>[
              <String, Object?>{'type': 'navigate', 'target': 'news', 'mode': 'push'}
            ],
          },
        ],
      };
      expect(withActionTarget(json, 'navigate', 'target', 'news', 'harbor'), <String, Object?>{
        'actions': <Object?>[
          <String, Object?>{'type': 'navigate', 'target': 'harbor'},
          <String, Object?>{
            'type': 'if',
            'then': <Object?>[
              <String, Object?>{'type': 'navigate', 'target': 'harbor', 'mode': 'push'}
            ],
          },
        ],
      });
    });

    test('should leave other actions, fields and names alone', () {
      final JsonMap json = <String, Object?>{
        'target': 'news',
        'actions': <Object?>[
          <String, Object?>{'type': 'message', 'target': 'news'},
          <String, Object?>{'type': 'navigate', 'list': 'news', 'target': 'other'},
        ],
      };
      expect(withActionTarget(json, 'navigate', 'target', 'news', 'harbor'), json);
    });
  });

  group('the actions of a click', () {
    late TestPage page;
    const String clicks = '/hologram/town%3Awelcome?tab=clicks';

    tearDown(() => page.close());

    Future<void> open([List<Object?>? actions]) async => page = await TestPage.open(
          at: clicks,
          advanced: true,
          files: townFiles(<String, Object?>{
            if (actions != null)
              'gui/holograms/town/welcome.json': <String, Object?>{
                'schemaVersion': 3,
                'revision': 1,
                'anchor': <String, Object?>{'world': 'world', 'position': <Object?>[0, 66, 0]},
                'lines': <Object?>['Hello'],
                'actions': actions,
              },
          }),
        );
    List<Object?> actions() => asList(asMap(page.json(DocumentKind.hologram, 'town:welcome'))['actions']);
    Future<void> tap(Pattern button) async {
      page.driver.button(button).tap();
      await page.settle();
    }

    Future<void> take(Pattern row) async {
      page.driver.option(row).tap();
      await page.settle();
    }

    test('should add an action of the kind that is picked, and fill it in', () async {
      await open();
      await tap('Add action');
      await take(RegExp('^Play a sound'));
      expect(actions(), hasLength(2));
      expect(asMap(actions().last)['type'], 'sound');
      await tap(RegExp(r'^Remove Play a sound'));
      expect(actions(), hasLength(1));
      await tap(RegExp('^Send a message'));
      page.driver.field('Message').edit('&aHello');
      await page.settle();
      expect(asMap(actions().single)['message'], '&aHello');
      page.driver.mustBeSound();
    });

    test('should turn an action into another kind, and say which actions that drops', () async {
      await open(<Object?>[
        <String, Object?>{
          'type': 'if',
          'when': 'viewer.level > 5',
          'then': <Object?>[
            <String, Object?>{'type': 'close'}
          ],
        },
      ]);
      await tap(RegExp('^If'));
      await tap(RegExp('^Does, '));
      await take(RegExp('^Send a message'));
      expect(asMap(actions().single)['type'], 'message');
      expect(asMap(actions().single).containsKey('then'), isFalse);
      page.driver.text(RegExp('^Changed to "Send a message", without the actions')).mustExist();
      await tap('Undo');
      expect(asMap(actions().single)['type'], 'if');
    });

    test('should keep an action of an unknown kind and say so at its row', () async {
      await open(<Object?>[
        <String, Object?>{'type': 'fireworks', 'height': 3},
        <String, Object?>{'type': 'close'},
      ]);
      await tap(RegExp('^fireworks'));
      page.driver.text(RegExp("Unknown action 'fireworks'")).mustExist();
      expect(actions().first, <String, Object?>{'type': 'fireworks', 'height': 3});
      page.driver.role('img', '1 problem').first.mustExist();
    });

    test('should move an action with Alt and the arrow keys', () async {
      await open(<Object?>[
        <String, Object?>{'type': 'message', 'message': 'One'},
        <String, Object?>{'type': 'close'},
      ]);
      page.driver.button(RegExp('^Close')).last.press('Alt+ArrowUp');
      await page.settle();
      expect(<Object?>[for (final Object? each in actions()) asMap(each)['type']], <String>['close', 'message']);
    });
  });
}
