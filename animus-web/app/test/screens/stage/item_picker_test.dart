import 'package:animus_editor/logic/gui/gui_json.dart' show asMap;
import 'package:animus_editor/logic/rig_edit.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

/// The item of the arm of the golem, through its picker.
Future<TestPage> _open({double width = 1440, bool advanced = false}) async {
  final TestPage page = await TestPage.open(files: townOf('rig_editor'), at: '/rig/town:golem', width: width, advanced: advanced);
  page.driver.tab(RegExp('^Bones')).tap();
  await page.settle();
  page.driver.byId('rig-bone-arm').tap();
  await page.settle();
  page.driver.tab(RegExp(r'^Bone$')).tap();
  await page.driver.until(() => page.editor.names.itemIds.isNotEmpty);
  await page.settle();
  return page;
}

String _arm(TestPage page) => '${asMap(asMap(boneById(page.json(DocumentKind.rig, 'town:golem')! as JsonMap, 'arm')!['visual'])['item'])['id']}';

final RegExp _item = RegExp('^Item,');

void main() {
  for (final (String name, double width, bool advanced) in pages) {
    test('An item is found by its name and written as its id, at $name', () async {
      final TestPage page = await _open(width: width, advanced: advanced);
      page.driver.button(_item).tap();
      await page.settle();
      page.driver.focused.edit('diamond sword');
      await page.settle();
      page.driver.option(RegExp('^Diamond sword')).mustExist();
      page.driver.mustBeSound();
      page.driver.focused.press('Enter');
      await page.settle();
      expect(_arm(page), 'minecraft:diamond_sword');
      page.driver.button('Item, Diamond sword').mustExist();
      page.driver.press('Mod+z');
      await page.settle();
      expect(_arm(page), 'minecraft:stick');
      await page.close();
    });
  }

  test('An id that nobody knows is kept with a warning', () async {
    final TestPage page = await _open(advanced: true);
    page.driver.button(_item).tap();
    await page.settle();
    page.driver.focused.edit('minecraft:dimond');
    await page.settle();
    page.driver.focused.press('Enter');
    await page.settle();
    expect(_arm(page), 'minecraft:dimond');
    page.driver.text('Dimond is not a Minecraft item').mustExist();
    await page.close();
  });

  test('Simple takes no half typed name for an id', () async {
    final TestPage page = await _open();
    page.driver.button(_item).tap();
    await page.settle();
    page.driver.focused.edit('zzz');
    await page.settle();
    page.driver.text('No item is called that').mustExist();
    page.driver.focused.press('Enter');
    await page.settle();
    expect(_arm(page), 'minecraft:stick');
    await page.close();
  });
}
