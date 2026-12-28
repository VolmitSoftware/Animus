import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/presets/presets_tab.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const Map<String, Object?> _many = <String, Object?>{
  'gui/presets.json': <String, Object?>{
    'schemaVersion': 1,
    'revision': 1,
    'presets': <String, Object?>{
      'inventories': <String, Object?>{
        'base': <String, Object?>{'extends': null, 'values': <String, Object?>{'title': '&8Town'}},
        'shop-frame': <String, Object?>{'extends': 'base', 'values': <String, Object?>{'resolution': '9x3'}},
        'lost': <String, Object?>{'extends': 'gone', 'values': <String, Object?>{}},
      },
    },
  },
};

void main() {
  group('presetBuildsOn', () {
    test('should follow the presets over any number of others', () {
      final JsonMap named = <String, Object?>{
        'a': <String, Object?>{'extends': 'b'},
        'b': <String, Object?>{'extends': 'c'},
        'c': <String, Object?>{'extends': null},
      };
      expect(presetBuildsOn(named, 'a', 'c'), isTrue);
      expect(presetBuildsOn(named, 'c', 'a'), isFalse);
      expect(presetBuildsOn(<String, Object?>{'a': <String, Object?>{'extends': 'b'}, 'b': <String, Object?>{'extends': 'a'}}, 'a', 'x'), isFalse);
    });
  });

  group('the presets file', () {
    late TestPage page;

    tearDown(() => page.close());

    JsonMap json() => page.json(DocumentKind.presets, 'presets')! as JsonMap;
    JsonMap presets(String kind) => asMap(asMap(json()['presets'])[kind]);
    Future<void> open({Map<String, Object?> more = const <String, Object?>{}, double width = 1440}) async => page = await TestPage.open(at: '/presets/presets', files: townFiles(more), advanced: true, width: width);
    Future<void> tap(Pattern button) async {
      page.driver.button(button).tap();
      await page.settle();
    }

    Future<void> take(Pattern row) async {
      page.driver.option(row).tap();
      await page.settle();
    }

    Future<void> rename(String to) async {
      page.driver.field('Name').edit(to);
      page.driver.field('Name').press('Enter');
      await page.settle();
    }

    test('should open on the kind that is in use and turn to another', () async {
      await open();
      page.driver.button('For, Text animations').tap();
      await page.settle();
      page.driver.role('group', 'In use').mustExist();
      await take('Chest GUIs');
      page.driver.text('No presets yet').mustExist();
      await tap('Add preset');
      expect(presets('inventories'), <String, Object?>{'preset1': <String, Object?>{'extends': null, 'values': <String, Object?>{}}});
      page.driver.mustBeSound();
    });

    test('should rename a preset where others build on it', () async {
      await open(more: _many);
      await tap(RegExp('^base'));
      await rename('shop-frame');
      page.driver.text('"shop-frame" is taken').mustExist();
      await rename('a/b');
      page.driver.text(r'Without .., / and \').mustExist();
      await rename('frame');
      expect(presets('inventories').keys, <String>['frame', 'shop-frame', 'lost']);
      expect(asMap(presets('inventories')['shop-frame'])['extends'], 'frame');
    });

    test('should pick what a preset builds on, but not one that builds on it', () async {
      await open(more: _many);
      await tap(RegExp('^lost'));
      page.driver.text('There is no preset "gone"').mustExist();
      await tap('Builds on, gone');
      await take(RegExp('^shop-frame'));
      expect(asMap(presets('inventories')['lost'])['extends'], 'shop-frame');
    });

    test('should show the settings of the file that a kind fills', () async {
      await open(more: _many);
      await tap(RegExp('^base'));
      page.driver.field('Title').edit('&6Harbor');
      await page.settle();
      expect(asMap(asMap(presets('inventories')['base'])['values'])['title'], '&6Harbor');
      page.driver.field('Title').clear();
      await page.settle();
      expect(asMap(presets('inventories')['base'])['values'], <String, Object?>{});
    });

    test('should write the mask of a chest window as rows of letters', () async {
      await open(more: _many);
      await tap(RegExp('^base'));
      page.driver.field('Mask').edit('####\n#..#');
      await page.settle();
      expect(asMap(asMap(presets('inventories')['base'])['values'])['mask'], <String>['####', '#..#']);
      page.driver.field('Mask').clear();
      await page.settle();
      expect(asMap(presets('inventories')['base'])['values'], isNot(contains('mask')));
    });

    test('should drop the defaults with their last value', () async {
      await open();
      page.driver.field('Each frame').clear();
      await page.settle();
      expect(json().containsKey('defaults'), isFalse);
    });

    test('should set the order that text animations take over', () async {
      await open();
      await tap(RegExp('^glow'));
      page.driver.field('Order').last.choose('Random');
      await page.settle();
      expect(asMap(presets('animations')['glow'])['values'], <String, Object?>{'mode': 'random'});
      page.driver.field('Order').last.choose('Not set');
      await page.settle();
      expect(asMap(presets('animations')['glow'])['values'], <String, Object?>{});
    });

    test('should drop a kind with its last preset', () async {
      await open();
      await tap('Remove glow');
      expect(json().containsKey('presets'), isFalse);
      await tap('Undo');
      expect(presets('animations').keys, <String>['glow']);
    });

    test('should take names and values for a kind that only Gloss has', () async {
      await open();
      await tap('For, Text animations');
      await take(RegExp('^Damage indicators'));
      await tap(RegExp('^Defaults'));
      await tap(RegExp('^Add field'));
      expect(asMap(json()['defaults'])['damage-indicators'], isNotEmpty);
    });

    test('should fit a phone', () async {
      await open(more: _many, width: 390);
      await tap(RegExp('^shop-frame'));
      page.driver.mustBeSound();
    });
  });
}
