import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

Future<TestPage> openPack({JsonMap? modules, double width = 1440}) => TestPage.open(
      files: filesOf(<String, Object?>{
        'packs/forge/pack.json': <String, Object?>{
          'schemaVersion': 1,
          'id': 'forge',
          'name': 'Forge',
          'version': '1.2.0',
          'modules': ?modules,
        },
      }),
      at: '/pack/forge',
      advanced: true,
      width: width,
    );

JsonMap packOf(TestPage page) => asMap(page.json(DocumentKind.pack, 'forge'));
JsonMap modulesOf(TestPage page) => asMap(packOf(page)['modules']);

Future<void> openRow(TestPage page, Pattern name) async {
  final PageFind row = page.driver.button(name).first;
  if (!row.isExpanded) row.tap();
  await page.settle();
}

void main() {
  for (final double width in <double>[1440, 390]) {
    test('the form is sound at ${width.round()} px', () async {
      final TestPage page = await openPack(width: width, modules: <String, Object?>{
        'smithy': <String, Object?>{'required': false, 'configuration': <String, Object?>{'fuel': 'coal', 'heat': 3}},
      });
      await openRow(page, RegExp('^smithy'));
      page.driver.mustBeSound();
      await page.close();
    });
  }

  test('the version is typed and emptied', () async {
    final TestPage page = await openPack();
    page.driver.field('Version').edit('1.3.0');
    await page.settle();
    expect(packOf(page)['version'], '1.3.0');
    page.driver.field('Version').edit('');
    await page.settle();
    expect(packOf(page).containsKey('version'), isFalse);
    await page.close();
  });

  test('a module is added, named, made optional and removed', () async {
    final TestPage page = await openPack();
    page.driver.text('No modules').mustExist();
    await page.press('Add module');
    expect(modulesOf(page), <String, Object?>{'module': <String, Object?>{}});
    // The first Name is the one of the pack.
    page.driver.field('Name').at(1)
      ..edit('animus')
      ..press('Enter');
    await page.settle();
    page.driver.text(RegExp('animus is built in')).mustExist();
    expect(modulesOf(page).keys, <String>['module']);
    page.driver.field('Name').at(1)
      ..edit('smithy')
      ..press('Enter');
    await page.settle();
    expect(modulesOf(page).keys, <String>['smithy']);
    page.driver.flip('Required');
    await page.settle();
    expect(modulesOf(page)['smithy'], <String, Object?>{'required': false});
    page.driver.flip('Required');
    await page.settle();
    expect(modulesOf(page)['smithy'], isEmpty);
    await page.press('Remove smithy');
    expect(packOf(page).containsKey('modules'), isFalse);
    await page.close();
  });

  test('its configuration has values of any kind, and leaves with the last', () async {
    final TestPage page = await openPack(modules: <String, Object?>{'smithy': <String, Object?>{}});
    await openRow(page, RegExp('^smithy'));
    await openRow(page, RegExp('^Configuration'));
    await page.press('Add value to Configuration');
    final JsonMap made = asMap(asMap(modulesOf(page)['smithy'])['configuration']);
    expect(made, hasLength(1));
    page.driver.button(RegExp('^Remove ${made.keys.single}')).tap();
    await page.settle();
    expect(modulesOf(page)['smithy'], isEmpty);
    await page.close();
  });

  test('a configuration that is no object stays as it is written', () async {
    final TestPage page = await openPack(modules: <String, Object?>{
      'smithy': <String, Object?>{'configuration': <Object?>[1, 2]},
    });
    await openRow(page, RegExp('^smithy'));
    page.driver.field('Configuration').mustExist();
    expect(asMap(modulesOf(page)['smithy'])['configuration'], <Object?>[1, 2]);
    await page.close();
  });
}
