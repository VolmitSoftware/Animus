import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/live_page.dart';
import '../../support/page.dart';
import '../../support/terrain_server.dart';
import 'cast.dart';

final String _skin = 'a' * 64;

/// A trait group as a file has it.
JsonMap groupOf(JsonMap values) => <String, Object?>{'schemaVersion': 1, 'revision': 1, 'values': values};

void main() {
  late TestPage page;

  tearDown(() => page.close());

  test('should rename with color codes, and show the plain name in the title', () async {
    page = await openGuard();
    await page.typeIn('Name', '&6Night &lWatch');
    expect(page.guard['name'], '&6Night &lWatch');
    page.driver.heading('Night Watch').mustExist();
    page.cast.link('Night Watch').mustExist();
    page.driver.mustBeSound();
  });

  test('should keep two quick edits as two steps', () async {
    page = await openGuard();
    page.driver.field('Name').edit('Captain');
    page.driver.field('Facing')
      ..edit('90')
      ..press('Enter');
    await page.settle();
    expect(page.guard['name'], 'Captain');
    expect(asMap(page.guard['position'])['yaw'], 90);
    page.driver.text('West').mustExist();
    await page.undo();
    expect(asMap(page.guard['position'])['yaw'], 0);
    expect(page.guard['name'], 'Captain');
    await page.undo();
    expect(page.guard['name'], 'Guard');
  });

  test('should turn into a horse at once, keep the skin and offer to remove what is left over', () async {
    page = await openGuard(more: <String, Object?>{'skin': _skin, 'pose': 'sleeping'});
    page.driver.button('Change the skin').mustExist();
    await page.pick(RegExp('^Body, '), 'horse');
    expect(page.guard['type'], 'minecraft:horse');
    expect(page.guard['skin'], _skin);
    page.driver.button('Change the skin').mustBeGone();
    page.driver.text('Horse bodies wear no skin. It stays in the file').mustExist();
    page.driver.text('Left over from another body: skin, pose').mustExist();
    await page.press('Remove what is left over');
    expect(page.guard.keys, isNot(anyOf(contains('skin'), contains('pose'))));
    page.driver.text(RegExp('^Left over')).mustBeGone();
    await page.undo();
    await page.undo();
    expect(page.guard['type'], 'minecraft:player');
    expect(page.guard['pose'], 'sleeping');
  });

  test('should take a skin off the trait group that gives it to a horse', () async {
    page = await openGuard(
      type: 'minecraft:horse',
      more: <String, Object?>{'groups': <Object?>['watch']},
      files: <String, Object?>{'groups/watch.json': groupOf(<String, Object?>{'skin': _skin, 'glowing': true})},
    );
    page.driver.text('watch gives it a skin, and only player bodies wear one').mustExist();
    await page.press('Take the skin off watch');
    expect(asMap(page.json(DocumentKind.group, 'watch'))['values'], <String, Object?>{'glowing': true});
  });

  test('should take a body by its id in Advanced only', () async {
    page = await openGuard(advanced: true);
    await page.pick(RegExp('^Body, '), 'mymod:dragon');
    expect(page.guard['type'], 'mymod:dragon');
    await page.close();
    page = await openGuard();
    await page.pick(RegExp('^Body, '), 'mymod:dragon');
    expect(page.guard['type'], 'minecraft:player');
  });

  test('should move by one number and leave the others as they are written', () async {
    page = await openGuard(more: <String, Object?>{'position': <String, Object?>{'world': 'world', 'x': 10.123456, 'y': 64, 'z': 20.5, 'yaw': 0, 'pitch': 0}});
    expect(page.driver.field('Position X').value, '10.12');
    await page.typeIn('Position Y', '70.5');
    expect(page.guard['position'], <String, Object?>{'world': 'world', 'x': 10.123456, 'y': 70.5, 'z': 20.5, 'yaw': 0, 'pitch': 0});
    await page.typeIn('Position X', 'far');
    expect(asMap(page.guard['position'])['x'], 10.123456);
    page.driver.text(RegExp('number', caseSensitive: false)).mustExist();
    await page.pick(RegExp('^World, '), 'world_nether');
    expect(asMap(page.guard['position'])['world'], 'world_nether');
  });

  test('should tilt the head in Advanced, within a quarter turn', () async {
    page = await openGuard(advanced: true);
    await page.typeIn('Head tilt', '-20');
    expect(asMap(page.guard['position'])['pitch'], -20);
    await page.settle(const Duration(seconds: 1));
    await page.typeIn('Head tilt', '200');
    expect(asMap(page.guard['position'])['pitch'], -20);
    page.driver.text(RegExp('90')).mustExist();
    await page.close();
    page = await openGuard();
    page.driver.field('Head tilt').mustBeGone();
  });

  test('should despawn in the file, and say on a server that it waits for Apply', () async {
    final LivePage live = await LivePage.open(at: '/npc/town%2Fguard?tab=basics');
    page = live.page;
    page.driver.text('Not applied yet').mustBeGone();
    await page.turn('Spawned');
    expect(page.guard['spawned'], isFalse);
    page.driver.text('Not applied yet').mustExist();
    page.cast.text('Despawned').mustExist();
  });

  test('should say when the feet are in the ground, and stand on it', () async {
    page = await openGuard(more: <String, Object?>{'position': <String, Object?>{'world': 'world', 'x': 2.5, 'y': 20, 'z': 2.5, 'yaw': 0, 'pitch': 0}});
    final TerrainServer server = await TerrainServer.attach();
    addTearDown(server.detach);
    await page.waitFor(() => page.driver.button('Stand on the ground').exists);
    page.driver.text(RegExp(r'^Its feet are inside a block\. The ground here is at Y \d+$')).mustExist();
    await page.press('Stand on the ground');
    final num y = asMap(page.guard['position'])['y']! as num;
    expect(y, greaterThan(40));
    await page.waitFor(() => !page.driver.button('Stand on the ground').exists);
    page.driver.text(RegExp('The ground here')).mustBeGone();
  });

  test('should add trait groups in their order and show what comes from them', () async {
    page = await openGuard(advanced: true, more: <String, Object?>{'groups': <Object?>['watch']}, files: <String, Object?>{
      'groups/watch.json': groupOf(<String, Object?>{'glowing': true, 'tags': <Object?>['armed']}),
      'groups/night.json': groupOf(<String, Object?>{'glowing': false}),
    });
    await page.pick('Add trait group', 'night');
    expect(page.guard['groups'], <String>['watch', 'night']);
    await page.group('From trait groups');
    page.driver.button('Open night, which sets glowing').mustExist();
    page.driver.text('armed taken from watch').mustExist();
    page.driver.role('group', 'Trait groups').role('group', 'Night').press('Alt+ArrowUp');
    await page.settle();
    expect(page.guard['groups'], <String>['night', 'watch']);
    page.driver.button('Open watch, which sets glowing').mustExist();
    await page.press('Remove Watch');
    expect(page.guard['groups'], <String>['night']);
    await page.press('Open Night');
    expect(page.address, startsWith('/group/night'));
  });

  test('should add tags as typed words and as ones that others have', () async {
    page = await openGuard(advanced: true, more: <String, Object?>{'tags': <Object?>['armed']}, files: <String, Object?>{
      'npcs/town/baker.json': npcOf('baker', more: <String, Object?>{'tags': <Object?>['merchant']}),
    });
    await page.pick('Add tag', 'Night Shift');
    await page.pick('Add tag', 'merchant');
    expect(page.guard['tags'], <String>['armed', 'night-shift', 'merchant']);
    for (final String tag in <String>['armed', 'night-shift', 'merchant']) {
      await page.press('Remove $tag');
    }
    expect(page.guard.containsKey('tags'), isFalse);
  });

  test('should copy the UUID and name facings and anchors', () async {
    page = await openGuard(advanced: true);
    await page.group('Identity');
    await page.press('Copy the UUID');
    expect(page.driver.window.clipboard, page.guard['uuid']);
    await page.group('Named places');
    await page.press('Add facing');
    await page.press('Add anchor');
    expect(asMap(page.guard['poses']), hasLength(1));
    final JsonMap anchors = asMap(page.guard['anchors']);
    expect(anchors.values.single, <String, Object?>{'x': 10.5, 'y': 64, 'z': 20.5});
  });

  test('should fit a phone', () async {
    page = await openGuard(width: 390, advanced: true);
    page.driver.field('Name').mustExist();
    await page.typeIn('Position X', '12');
    expect(asMap(page.guard['position'])['x'], 12);
    page.driver.mustBeSound();
  });
}
