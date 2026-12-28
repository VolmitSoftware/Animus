import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/map/map_view.dart' show MapView;
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../../tool/fake_server/terrain.dart' show fakeSurfaceY;
import '../../support/page.dart';
import '../../support/terrain_server.dart';
import 'moves.dart';

const String map = 'route-map-route';

Future<TestPage> openRoute(JsonMap route, {JsonMap npcs = const <String, Object?>{}, bool advanced = false, double width = 1440}) async {
  final TestPage page = await TestPage.open(files: filesOf(<String, Object?>{'routes/market.json': route, ...npcs}), at: '/route/market', advanced: advanced, width: width);
  await page.placeMap(map, width: 640, height: 360);
  return page;
}

Object? pointsOf(TestPage page) => asMap(page.json(DocumentKind.route, 'market'))['points'];

void main() {
  test('a route without points starts with adding them on the map', () async {
    final TestPage page = await openRoute(routeOf(0));
    expect(page.driver.button('Add points').isPressed, isTrue);
    page.driver.text('Press the map to add the first point').mustExist();
    page.driver.byId(map).tap();
    await page.settle();
    expect(asList(pointsOf(page)), hasLength(1));
    page.driver.button('Point 1').mustExist();
    await page.close();
  });

  test('Add at end puts a point two blocks after the last one and picks it', () async {
    final TestPage page = await openRoute(routeOf(2));
    expect(page.driver.button('Select').isPressed, isTrue);
    await page.press('Add at end');
    expect(asList(pointsOf(page)).last, pointAt(12, 64, 0));
    expect(page.driver.byId('$map-points-2').isPressed, isTrue);
    expect(page.driver.field('Position X').value, '12');
    await page.close();
  });

  test('the keys of the map work after a press on it', () async {
    final TestPage page = await openRoute(<String, Object?>{'points': <Object?>[]});
    page.driver.byId(map).tap();
    await page.settle();
    expect(page.driver.focused.id, '$map-points-0');
    page.driver.press('Escape');
    await page.settle();
    page.driver.byId(map).tap();
    await page.settle();
    expect(page.driver.focused.id, map, reason: 'the press picked nothing, and the map keeps the keyboard');
    page.driver.press('a');
    await page.settle();
    page.driver.byId('$map-points-1').mustExist();
    await page.close();
  });

  test('A on the map adds a point, and Mod+z takes it back', () async {
    final TestPage page = await openRoute(routeOf(2));
    page.driver.byId('$map-points-0')
      ..focus()
      ..press('a');
    await page.settle();
    expect(asList(pointsOf(page)), hasLength(3));
    page.driver.press('Mod+z');
    await page.settle();
    expect(asList(pointsOf(page)), hasLength(2));
    await page.close();
  });

  test('the wheel zooms the map with Ctrl or while the map has the focus, and scrolls the page otherwise', () async {
    final TestPage page = await openRoute(routeOf(2));
    double scale() => page.driver.widgets<MapView>().first.camera.view.scale;
    final double before = scale();
    page.driver.byId(map).wheel(down: 300);
    await page.settle();
    expect(scale(), before);
    page.driver.byId(map).wheel(down: 300, keys: const HeldKeys(control: true));
    await page.settle();
    final double far = scale();
    expect(far, lessThan(before));
    page.driver.byId('$map-points-0').focus();
    page.driver.byId(map).wheel(down: 300);
    await page.settle();
    expect(scale(), lessThan(far));
    await page.close();
  });

  test('a place takes numbers pasted together, and Alt with an arrow moves it by a tenth', () async {
    final TestPage page = await openRoute(routeOf(2));
    page.driver.button('Point 1').first.tap();
    await page.settle();
    page.driver.field('Position Y').paste('12.5 70 -8');
    await page.settle();
    expect(asList(pointsOf(page))[0], pointAt(12.5, 70, -8));
    page.driver.field('Position X').press('Alt+ArrowUp');
    await page.settle();
    expect(asList(pointsOf(page))[0], pointAt(12.6, 70, -8));
    page.driver.field('Position X').press('ArrowUp');
    await page.settle();
    expect(asList(pointsOf(page))[0], pointAt(13.6, 70, -8));
    await page.close();
  });

  test('changing one number of a place keeps every digit of the others', () async {
    final TestPage page = await openRoute(routeOf(2, more: <String, Object?>{
      'points': <Object?>[pointAt(10.12345, 64.0625, 20.98765), pointAt(4, 64, 0)],
    }));
    page.driver.button('Point 1').first.tap();
    await page.settle();
    expect(page.driver.field('Position Z').value, '20.99');
    page.driver.field('Position X').edit('12');
    await page.settle();
    expect(asList(pointsOf(page))[0], pointAt(12, 64.0625, 20.98765));
    await page.close();
  });

  test('dragging a point moves it by whole blocks', () async {
    final TestPage page = await openRoute(routeOf(2));
    page.driver.byId('$map-points-1').drag(64, 64);
    await page.settle();
    final JsonMap moved = asMap(asList(pointsOf(page))[1]);
    expect((moved['x']! as num) > 10, isTrue);
    expect((moved['z']! as num) > 0, isTrue);
    expect(moved.values.every((Object? each) => (each! as num) % 1 == 0), isTrue);
    expect(page.driver.byId('$map-points-1').isPressed, isTrue);
    await page.close();
  });

  test('Escape during a drag leaves the point where it was', () async {
    final TestPage page = await openRoute(routeOf(2));
    page.driver.byId('$map-points-1').focus();
    final PageGrip grip = page.driver.byId('$map-points-1').grab()..moveBy(40, 40);
    page.driver.press('Escape');
    grip.release();
    await page.settle();
    expect(asList(pointsOf(page))[1], pointAt(10, 64, 0));
    await page.close();
  });

  test('arrow keys nudge the focused point and Delete removes it', () async {
    final TestPage page = await openRoute(routeOf(3));
    final PageFind point = page.driver.byId('$map-points-1')..focus();
    point
      ..press('ArrowRight')
      ..press('Shift+ArrowDown');
    await page.settle();
    expect(asList(pointsOf(page))[1], pointAt(10.25, 64, 1));
    point.press('Delete');
    await page.settle();
    expect(asList(pointsOf(page)), hasLength(2));
    expect(page.driver.focused.id, '$map-points-1');
    await page.close();
  });

  test('the order offers what fits it, and Loop goes only with a sequence', () async {
    final TestPage page = await openRoute(routeOf(3));
    page.driver.flip('Loop');
    await page.settle();
    expect(asMap(page.json(DocumentKind.route, 'market'))['loop'], isTrue);
    page.driver.field('Order').choose('Random');
    await page.settle();
    expect(asMap(page.json(DocumentKind.route, 'market'))['order'], 'random');
    expect(page.driver.role('radiogroup', 'Loop').exists, isFalse);
    page.driver.field('Order').choose('In order');
    await page.settle();
    expect(asMap(page.json(DocumentKind.route, 'market')).containsKey('order'), isFalse);
    await page.close();
  });

  test('the dock changes the picked point', () async {
    final TestPage page = await openRoute(routeOf(3));
    page.driver.byId('$map-points-0').tap();
    await page.settle();
    page.driver.field('Position Y')
      ..edit('70')
      ..press('Enter');
    await page.settle();
    expect(asList(pointsOf(page)).first, pointAt(0, 70, 0));
    page.driver.field('Wait')
      ..edit('2.5')
      ..press('Enter');
    await page.settle();
    expect(asMap(asList(pointsOf(page)).first)['waitTicks'], 50);
    page.driver.text('waits 2.5 s').mustExist();
    await page.close();
  });

  test('a point picked in the list shows in the dock and goes with Delete', () async {
    final TestPage page = await openRoute(routeOf(3));
    page.driver.role('group', 'Points').button(RegExp('^Point 3')).tap();
    await page.settle();
    page.driver.heading('Point 3').mustExist();
    page.driver.role('group', 'Points').button(RegExp('^Point 3')).press('Delete');
    await page.settle();
    expect(asList(pointsOf(page)), hasLength(2));
    page.driver.heading('Point 2').mustExist();
    await page.close();
  });

  test('the header names who walks the route and opens the movement of that NPC', () async {
    final TestPage page = await openRoute(routeOf(2), npcs: <String, Object?>{
      'npcs/town/guard.json': npcOf('Guard', modules: <String, Object?>{
        'animus:navigation': <String, Object?>{'route': 'market'}
      }),
    });
    await page.press('Used by Guard');
    expect(page.address, '/npc/town%2Fguard?tab=movement');
    await page.close();
  });

  test('a point in the ground and a leg that is too steep say so in the list and in the dock', () async {
    final TestPage page = await openRoute(
      <String, Object?>{
        ...routeOf(0, more: const <String, Object?>{'loop': false}),
        'points': <Object?>[pointAt(1.5, 60, 2.5), pointAt(12.5, fakeSurfaceY(12, 2) + 1, 2.5)],
      },
      npcs: <String, Object?>{
        'npcs/town/guard.json': npcOf('Guard', x: 2.5, z: 2.5, modules: <String, Object?>{
          'animus:navigation': <String, Object?>{'route': 'market'}
        }),
      },
    );
    final TerrainServer server = await TerrainServer.attach();
    final String words = 'Below the surface. The way to point 2 climbs ${fakeSurfaceY(5, 2) - fakeSurfaceY(4, 2)} blocks at 5, 2';
    await page.settle();
    page.driver.button('Point 1: $words').mustExist();
    page.driver.role('group', 'Points').role('img', words).mustExist();
    page.driver.button('Point 1, 1.5, 60, 2.5').tap();
    await page.settle();
    page.driver.role('tabpanel', 'Point').text(words).mustExist();
    // The 3D view knows the blocks, not only the surface.
    page.driver.role('tab', '3D').tap();
    await page.settle();
    for (int left = 200; left > 0 && page.driver.text('Loading terrain').exists; left--) {
      await page.settle();
    }
    page.driver.button('Point 1: ${words.replaceFirst('Below the surface', 'Inside a block')}').mustExist();
    await page.close();
    server.detach();
  });

  test('a row says where the NPC goes from its point and which recording plays', () async {
    final TestPage page = await openRoute(
      <String, Object?>{
        ...routeOf(0),
        'points': <Object?>[
          <String, Object?>{
            ...pointAt(0, 64, 0),
            'next': <Object?>[
              <String, Object?>{'to': 1},
              <String, Object?>{'to': 2},
              <String, Object?>{},
            ],
          },
          pointAt(10, 64, 0),
          <String, Object?>{'recording': 'round', 'fromTick': 20, 'toTick': 60},
        ],
      },
      npcs: <String, Object?>{'recordings/round.json': recordingOf('round', more: const <String, Object?>{'description': 'Past the well'})},
      advanced: true,
    );
    page.driver.text('then 2 or 3').mustExist();
    page.driver.button('Step 3, Past the well, 1 s to 3 s').mustExist();
    await page.close();
  });

  test('guides are for a random order in the advanced form', () async {
    final TestPage page = await openRoute(routeOf(3, more: <String, Object?>{'order': 'random'}), advanced: true);
    await page.press('Add guides');
    page.driver.byId(map).tap();
    await page.settle();
    expect(asList(asMap(page.json(DocumentKind.route, 'market'))['guides']), hasLength(1));
    page.driver.button('Guide 4').mustExist();
    await page.close();
  });

  for (final (double width, bool advanced) in <(double, bool)>[(1440, false), (1440, true), (390, false), (390, true)]) {
    test('every control has a name at ${width.round()} px${advanced ? ', advanced' : ''}', () async {
      final TestPage page = await openRoute(routeOf(3), advanced: advanced, width: width);
      page.driver.byId('$map-points-1').tap();
      await page.settle();
      page.driver.mustBeSound();
      await page.close();
    });
  }
}
