import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/playback.dart' show PlayMark, PlayRow, Playback;
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart' show Figure, ScreenPoint, StageThing, Vector3;
import 'package:test/test.dart';

import '../../support/page.dart';
import '../stage/stage_page.dart' show DrawnStages;
import 'moves.dart';

void main() {
  late DrawnStages drawn;
  setUp(() => drawn = DrawnStages());

  Future<TestPage> open(JsonMap route, {JsonMap npcs = const <String, Object?>{}, double width = 1440, bool stage = true}) async {
    final TestPage page = await TestPage.open(
      files: filesOf(<String, Object?>{'routes/market.json': route, ...npcs}),
      at: '/route/market${stage ? '?dock=3d' : ''}',
      width: width,
      slots: drawn.slots,
    );
    if (stage) {
      if (!page.driver.role('tab', '3D').isSelected) page.driver.role('tab', '3D').tap();
      await page.settle();
      await drawn.measure(page, 'Route in 3D');
    }
    return page;
  }

  Playback walk(TestPage page) => page.driver.widgets<PlayRow>().first.playback;
  StageController stage() => drawn.stage('Route in 3D');
  Vector3 walker() {
    stage().frame;
    return (stage().stage['npc']! as Figure).place.translation;
  }

  bool has(String key) => stage().stage.things.any((StageThing each) => each.key == key);
  StagePoint screen(double x, double y, double z) => switch (stage().locate(Vector3(x, y, z))) {
    final ScreenPoint at => StagePoint(at.x, at.y),
    null => throw StateError('not in sight'),
  };

  test('someone walks the route by itself, on the map and in 3D by the same clock', () async {
    final TestPage page = await open(routeOf(2, more: <String, Object?>{'loop': true, 'waitTicks': 0}));
    expect(walk(page).playing, isTrue);
    final Vector3 before = walker();
    await page.settle(const Duration(seconds: 2));
    expect(walker().x, greaterThan(before.x + 1));
    expect(page.driver.widgets<PlayRow>().map((PlayRow each) => each.playback).toSet(), hasLength(1));
    await page.close();
  });

  test('a route that ends has a time line with its legs, a random one goes on and can be rolled', () async {
    final TestPage page = await open(routeOf(3), stage: false);
    expect(walk(page).length, isNotNull);
    expect(walk(page).marks.map((PlayMark each) => each.words), <String>['Point 2', 'Point 3']);
    expect(page.driver.button('New roll').exists, isFalse);
    await page.close();
    final TestPage random = await open(routeOf(3, more: <String, Object?>{'order': 'random'}), stage: false);
    expect(walk(random).length, isNull);
    random.driver.button('New roll').mustExist();
    await random.close();
  });

  test('the walker is the first NPC that uses the route, and starts where it stands', () async {
    final JsonMap guard = npcOf(
      'Guard',
      x: 3.5,
      z: 4.5,
      modules: <String, Object?>{
        'animus:navigation': <String, Object?>{'route': 'market'},
      },
    );
    final TestPage page = await open(routeOf(2), npcs: <String, Object?>{'npcs/town/guard.json': guard});
    page.driver.run(() => walk(page).seek(0));
    await page.settle();
    // The corner of its block is the middle of the stage.
    expect(walker(), const Vector3(.5, 0, .5));
    expect(has('npc/name'), isTrue);
    await page.close();
  });

  test('a press on a point picks it and sends the walker there', () async {
    final TestPage page = await open(routeOf(3, more: <String, Object?>{'waitTicks': 200}));
    drawn.view('Route in 3D').onPick!(screen(20, 0, 0));
    await page.settle(const Duration(seconds: 1));
    expect(page.driver.byId('route-map-route-points-2').isPressed, isTrue);
    expect(walker().x, inInclusiveRange(10, 20));
    page.driver.run(() => walk(page).pause());
    drawn.view('Route in 3D').onPick!(screen(10, 0, 0));
    await page.settle();
    expect(walker().x, closeTo(10, .3), reason: 'while it rests it stands there at once');
    expect(walk(page).playing, isFalse);
    await page.close();
  });

  test('the picked point goes along with the pointer, as one step', () async {
    final TestPage page = await open(routeOf(2));
    page.driver.run(() => walk(page).seek(0));
    final StageView view = drawn.view('Route in 3D');
    expect(view.onPress!(screen(10, 0, 0)), isFalse, reason: 'it is not the picked one');
    view.onPick!(screen(10, 0, 0));
    await page.settle();
    final StageView picked = drawn.view('Route in 3D');
    expect(picked.onPress!(screen(10, 0, 0)), isTrue);
    picked.onDrag!(screen(8, 0, 1));
    picked.onDrag!(screen(7, 0, 3));
    picked.onRelease!(screen(7, 0, 3));
    await page.settle();
    expect(asList(asMap(page.json(DocumentKind.route, 'market'))['points'])[1], pointAt(7, 64, 3));
    page.driver.press('Mod+z');
    await page.settle();
    expect(asList(asMap(page.json(DocumentKind.route, 'market'))['points'])[1], pointAt(10, 64, 0));
    await page.close();
  });

  test('the view follows on a long route, stands still on a short one, and either way on demand', () async {
    for (final (int points, bool follows) in const <(int, bool)>[(2, false), (6, true)]) {
      final TestPage page = await open(routeOf(points, more: <String, Object?>{'waitTicks': 0}));
      expect(page.driver.button('Follow').isPressed, follows);
      Vector3 eye() => stage().rig.goal;
      Vector3 before = eye();
      await page.settle(const Duration(seconds: 2));
      walker();
      expect((eye() - before).length > .5, follows, reason: '$points points');
      await page.press('Follow');
      expect(page.driver.button('Follow').isPressed, !follows);
      before = eye();
      await page.settle(const Duration(seconds: 2));
      walker();
      expect((eye() - before).length > .5, !follows, reason: '$points points, the other way');
      await page.close();
    }
  });

  test('a click stops an NPC whose route has a pause for that', () async {
    for (final bool stops in const <bool>[true, false]) {
      final JsonMap guard = npcOf(
        'Guard',
        x: 0,
        z: 0,
        modules: <String, Object?>{
          'animus:navigation': <String, Object?>{
            'route': 'market',
            if (stops) 'pause': const <String, Object?>{'onClick': true, 'ticks': 100},
          },
        },
      );
      final TestPage page = await open(routeOf(3, more: <String, Object?>{'waitTicks': 0}), npcs: <String, Object?>{'npcs/town/guard.json': guard});
      await page.settle(const Duration(seconds: 1));
      Vector3 at = walker();
      drawn.view('Route in 3D').onPick!(screen(at.x, at.y + 1, at.z));
      await page.settle(const Duration(milliseconds: 200));
      at = walker();
      await page.settle(const Duration(seconds: 2));
      expect((walker() - at).length < .2, stops);
      await page.close();
    }
  });

  test('says which recording is missing', () async {
    final JsonMap route = routeOf(1, more: <String, Object?>{'loop': true});
    asList(route['points']).add(<String, Object?>{'recording': 'dance'});
    final TestPage page = await open(route);
    page.driver.text('No recording "dance"').mustExist();
    await page.close();
  });

  test('a page that is left asks for no more frames', () async {
    final TestPage page = await open(routeOf(3, more: <String, Object?>{'loop': true}));
    final Playback playback = walk(page);
    await page.go('');
    final double then = playback.tick;
    await page.settle(const Duration(seconds: 1));
    expect(playback.tick, then);
    await page.close();
  });
}
