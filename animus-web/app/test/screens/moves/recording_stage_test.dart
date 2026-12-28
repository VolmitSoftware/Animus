import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/parts/map/map_view.dart' show MapView;
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/screens/recording/recording_scene.dart';
import 'package:block_stage/block_stage.dart' show Figure, ScreenPoint, Vector3;
import 'package:test/test.dart';

import '../../support/page.dart';
import '../stage/stage_page.dart' show DrawnStages;
import 'moves.dart';

void main() {
  late DrawnStages drawn;
  setUp(() => drawn = DrawnStages());

  Future<TestPage> open({JsonMap files = const <String, Object?>{}, double width = 1440}) async {
    final TestPage page = await TestPage.open(
      files: filesOf(<String, Object?>{'recordings/loop.json': recordingOf('loop'), ...files}),
      at: '/recording/loop',
      width: width,
      slots: drawn.slots,
    );
    page.driver.run(() => drawn.stage('Recording in 3D').resize(800, 500));
    await page.settle();
    return page;
  }

  StageController stage() => drawn.stage('Recording in 3D');
  Vector3 player() {
    stage().frame;
    return (stage().stage['npc']! as Figure).place.translation;
  }

  Future<void> second(TestPage page, int at) async {
    page.driver.role('slider', 'Scrub').press('Home');
    for (int each = 0; each < at; each++) {
      page.driver.role('slider', 'Scrub').press('Shift+ArrowRight');
    }
    await page.settle();
  }

  test('somebody plays it in 3D first, and the map is one press away', () async {
    final TestPage page = await open();
    final Vector3 before = player();
    await second(page, 2);
    expect((player() - before).length, greaterThan(1));
    expect(page.driver.widgets<MapView>(), isEmpty);
    page.driver.role('radiogroup', 'View').choose('Map');
    await page.settle();
    expect(page.driver.widgets<MapView>(), hasLength(1));
    page.driver.role('radiogroup', 'View').choose('3D');
    await page.settle();
    page.driver.mustBeSound();
    await page.close();
  });

  test('a press on the way plays from there', () async {
    final TestPage page = await open();
    await second(page, 2);
    final Vector3 last = player();
    page.driver.role('slider', 'Scrub').press('Home');
    await page.settle();
    final ScreenPoint at = stage().locate(last)!;
    expect(drawn.view('Recording in 3D').onPoint!(StagePoint(at.x, at.y)), isTrue);
    drawn.view('Recording in 3D').onPick!(StagePoint(at.x, at.y));
    await page.settle();
    final Vector3 there = player();
    expect((there - last).length, lessThan(1));
    await page.settle(const Duration(seconds: 1));
    expect((player() - there).length, greaterThan(.2), reason: 'it goes on');
    await page.close();
  });

  test('the one who plays it has it in the file, the route or a behavior', () async {
    final JsonMap route = routeOf(1);
    asList(route['points']).add(<String, Object?>{'recording': 'loop'});
    for (final (String name, JsonMap npc, JsonMap more) in <(String, JsonMap, JsonMap)>[
      (
        'file',
        npcOf(
          'Porter',
          modules: <String, Object?>{
            'animus:navigation': <String, Object?>{'recording': 'loop'},
          },
        ),
        const <String, Object?>{},
      ),
      (
        'route',
        npcOf(
          'Porter',
          modules: <String, Object?>{
            'animus:navigation': <String, Object?>{'route': 'market'},
          },
        ),
        <String, Object?>{'routes/market.json': route},
      ),
      ('nobody', npcOf('Porter'), const <String, Object?>{}),
    ]) {
      final TestPage page = await open(files: <String, Object?>{'npcs/town/porter.json': npc, ...more});
      final NpcLook look = recordingPlayer(page.editor.store.workspace, 'loop').look;
      expect(look.nameplateVisible, name != 'nobody', reason: name);
      await page.close();
    }
  });
}
