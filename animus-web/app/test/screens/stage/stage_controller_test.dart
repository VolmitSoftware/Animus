import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:block_stage/block_stage.dart' show Eye;
import 'package:test/test.dart';

import '../../support/page.dart';
import '../../support/pictures.dart';
import 'stage_page.dart';

const String _walker = 'Preview of Walker';

void main() {
  late DrawnStages drawn;

  Future<TestPage> open({double width = 1440}) async {
    drawn = DrawnStages();
    final TestPage page = await TestPage.open(files: townOf('terrain_view'), at: '/npc/town%2Fwalker', width: width, slots: drawn.slots);
    if (width < 760) {
      page.driver.tab('Preview').tap();
      await page.settle();
    }
    await drawn.measure(page, _walker);
    return page;
  }

  test('The arrow keys turn the view, Shift moves it, + and - zoom and 0 goes back', () async {
    final TestPage page = await open();
    final StageController stage = drawn.stage(_walker);
    final PageFind picture = page.driver.role('img', _walker)..focus();
    final Eye home = stage.camera.eye;
    for (final String key in <String>['ArrowLeft', 'ArrowUp', 'Shift+ArrowRight', '+', '-']) {
      final Eye before = stage.camera.eye;
      picture.press(key);
      expect(stage.camera.eye, isNot(sameView(before)), reason: key);
    }
    picture.press('0');
    await page.settle(const Duration(seconds: 1));
    expect(stage.camera.eye, sameView(home));
    await page.close();
  });

  for (final double width in <double>[1440, 390]) {
    test('The view stays when the route is hidden, at ${width.round()} px', () async {
      final TestPage page = await open(width: width);
      final StageController stage = drawn.stage(_walker);
      final Eye home = stage.camera.eye;
      page.driver.run(() => stage.key('ArrowLeft'));
      final Eye turned = stage.camera.eye;
      final int things = stage.stage.things.length;
      await page.openMenu('More for the view');
      await page.pick('Route');
      expect(stage.stage.things.length, lessThan(things));
      expect(stage.camera.eye, sameView(turned));
      await page.press('Reset view');
      await page.settle(const Duration(seconds: 1));
      expect(stage.camera.eye, sameView(home));
      page.driver.mustBeSound();
      await page.close();
    });
  }

  test('Another NPC gets a view of its own, and a value leaves it alone', () async {
    final TestPage page = await open();
    final StageController stage = drawn.stage(_walker);
    page.driver.run(() => stage.key('ArrowLeft'));
    final Eye turned = stage.camera.eye;
    page.driver.field('Name').edit('Runner');
    await page.settle();
    expect(drawn.stage('Preview of Runner').camera.eye, sameView(turned));
    await page.go('/npc/town%2Frambler');
    final StageController other = drawn.stage('Preview of Rambler');
    expect(other.touched, isFalse);
    await page.close();
  });
}
