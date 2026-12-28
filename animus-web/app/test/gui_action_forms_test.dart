import 'package:animus_editor/logic/gui/action_targets.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/schema_fields.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

void main() {
  group('inventory args', () {
    test('should accept the names the server accepts', () {
      expect(argumentNameProblem('page'), isNull);
      expect(argumentNameProblem('pageCount_2'), isNull);
      expect(argumentNameProblem('Page'), isNotNull);
      expect(argumentNameProblem('2page'), isNotNull);
      expect(argumentNameProblem('my-page'), isNotNull);
    });
  });

  group('action targets', () {
    test('should find the list components of a menu', () {
      final JsonMap menu = <String, Object?>{
        'components': <Object?>[
          <String, Object?>{'id': 'shop', 'data': <String, Object?>{'type': 'list'}},
          <String, Object?>{'id': 'title', 'data': <String, Object?>{'type': 'decoration'}},
          <String, Object?>{'id': 'more', 'data': <String, Object?>{'type': 'list'}},
          <String, Object?>{'data': <String, Object?>{'type': 'list'}},
          'junk',
        ],
      };
      expect(menuListIds(menu), <String>['shop', 'more']);
      expect(menuListIds(const <String, Object?>{}), isEmpty);
    });

    test('should offer page steps for mode page and documents otherwise', () {
      List<String> labels(String? mode) => <String>[
            for (final FieldOption option in navigateTargetOptions(mode: mode, ids: const <String>['town:hub'])) option.label,
          ];
      expect(labels('page'), <String>['next', 'prev']);
      expect(labels('push'), <String>['town:hub']);
      expect(labels(null), <String>['town:hub']);
      expect(labels('back'), isEmpty);
    });

    test('should name the document kind an action field refers to', () {
      expect(actionReference('inventory', 'id', DocumentKind.menu), DocumentKind.inventory);
      expect(actionReference('animus:open-shop', 'shop', DocumentKind.inventory), DocumentKind.shop);
      expect(actionReference('navigate', 'target', DocumentKind.menu), DocumentKind.menu);
      expect(actionReference('navigate', 'target', DocumentKind.inventory), DocumentKind.inventory);
      expect(actionReference('navigate', 'target', DocumentKind.shop), DocumentKind.inventory);
      expect(actionReference('message', 'message', DocumentKind.menu), isNull);
    });
  });
}
