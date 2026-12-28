import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

Future<TestPage> openRecording({JsonMap more = const <String, Object?>{}, JsonMap files = const <String, Object?>{}, bool advanced = false, double width = 1440}) async {
  final TestPage page = await TestPage.open(
    files: filesOf(<String, Object?>{'recordings/loop.json': recordingOf('loop', more: more), ...files}),
    at: '/recording/loop',
    advanced: advanced,
    width: width,
  );
  await page.placeMap('recording-map');
  return page;
}

JsonMap recording(TestPage page) => asMap(page.json(DocumentKind.recording, 'loop'));

PageFind scrub(TestPage page) => page.driver.role('slider', 'Scrub');

Future<void> key(TestPage page, String key) async {
  scrub(page).press(key);
  await page.settle();
}

void main() {
  test('the arrows step a tick, with Shift a second, and Home and End jump', () async {
    final TestPage page = await openRecording();
    page.driver.text('0.0 s of 4.0 s').mustExist();
    await key(page, 'ArrowRight');
    page.driver.text('0.1 s of 4.0 s').mustExist();
    await key(page, 'Shift+ArrowRight');
    page.driver.text('1.1 s of 4.0 s').mustExist();
    await key(page, 'End');
    page.driver.text('4.0 s of 4.0 s').mustExist();
    await key(page, 'Shift+ArrowLeft');
    expect(scrub(page).value, startsWith('3.0 s of 4.0 s'));
    await key(page, 'Home');
    page.driver.text('0.0 s of 4.0 s').mustExist();
    await page.close();
  });

  test('Space plays from the scrub, and the button pauses', () async {
    final TestPage page = await openRecording();
    await key(page, ' ');
    page.driver.button('Pause').mustExist();
    await page.press('Pause');
    page.driver.button('Play').mustExist();
    await page.close();
  });

  test('a press on the line jumps there', () async {
    final TestPage page = await openRecording();
    page.driver.place('recording-scrub', const BoxArea(0, 0, 214, 28));
    scrub(page).drag(50, 0);
    await page.settle();
    expect(scrub(page).value, startsWith('3.0 s'));
    await page.close();
  });

  test('a trim keeps the part between two frames, and Undo brings the rest back', () async {
    final TestPage page = await openRecording();
    final JsonMap before = recording(page);
    expect(page.driver.button('Trim').isDisabled, isTrue);
    expect(page.driver.button('Set start').isDisabled, isTrue);
    expect(page.driver.button('Set end').isDisabled, isTrue);
    await key(page, 'Shift+ArrowRight');
    await page.press('Set start');
    page.driver.text('Keep 1.0 s to 4.0 s').mustExist();
    await key(page, 'End');
    await key(page, 'Shift+ArrowLeft');
    await page.press('Set end');
    page.driver.text('Keep 1.0 s to 3.0 s').mustExist();
    await page.press('Trim');
    page.driver.text('Trimmed to 2 s').mustExist();
    expect(recording(page)['durationTicks'], 40);
    expect(asList(recording(page)['frames']).length, 3);
    page.driver.text('0.0 s of 2.0 s').mustExist();
    page.driver.text('Undo').first.tap();
    await page.settle();
    expect(recording(page), before);
    await page.close();
  });

  test('Reset keeps everything', () async {
    final TestPage page = await openRecording();
    await key(page, 'Shift+ArrowRight');
    await page.press('Set start');
    await page.press('Reset');
    page.driver.text('Keep 0.0 s to 4.0 s').mustExist();
    expect(page.driver.button('Trim').isDisabled, isTrue);
    await page.close();
  });

  test('the description counts and refuses what is too long', () async {
    final TestPage page = await openRecording(files: <String, Object?>{'recordings/dance.json': recordingOf('dance')});
    page.driver.field('Description').edit('Walks past the well');
    await page.settle();
    expect(recording(page)['description'], 'Walks past the well');
    page.driver.text('19 of 256').mustExist();
    page.driver.field('Description').edit('x' * 257);
    await page.settle();
    page.driver.text('Use at most 256 characters').mustExist();
    expect(recording(page)['description'], 'Walks past the well');
    scrub(page).focus();
    await page.settle();
    page.driver.text('Use at most 256 characters').mustExist();
    expect(page.driver.field('Description').value, 'x' * 257, reason: 'nobody typed that for nothing');
    page.driver.field('Description').edit('x' * 256);
    await page.settle();
    expect(recording(page)['description'], 'x' * 256);
    await page.go('/recording/dance');
    page.driver.field('Description').edit('y' * 300);
    await page.go('/recording/loop');
    expect(page.driver.field('Description').value, 'x' * 256);
    await page.close();
  });

  test('tags, playback and speed leave with their defaults', () async {
    final TestPage page = await openRecording();
    final JsonMap before = recording(page);
    page.driver.button(RegExp('^Add tag')).tap();
    await page.settle();
    page.driver.dialog().field(RegExp('.')).edit('Market');
    await page.settle();
    page.driver.dialog().option(RegExp('market', caseSensitive: false)).first.tap();
    await page.settle();
    expect(recording(page)['tags'], <Object?>['market']);
    await page.press('Remove market');
    page.driver.role('radiogroup', 'Playback').choose('Back and forth');
    await page.settle();
    expect(recording(page)['playback'], 'pingpong');
    page.driver.role('radiogroup', 'Playback').choose('Loop');
    await page.settle();
    page.driver.field('Speed')
      ..edit('2')
      ..press('Enter');
    await page.settle();
    expect(recording(page)['speed'], 2);
    page.driver.field('Speed')
      ..edit('')
      ..press('Enter');
    await page.settle();
    expect(recording(page), before);
    await page.close();
  });

  test('Make route asks for a name, refuses one that is taken and opens it', () async {
    final TestPage page = await openRecording(files: <String, Object?>{'routes/loop.json': routeOf(2)});
    page.driver.button('Make route').first.tap();
    await page.settle();
    final PageFind dialog = page.driver.dialog('Make route');
    dialog.button('Make route').tap();
    await page.settle();
    page.driver.text(RegExp('loop is taken')).mustExist();
    dialog.field('Name').edit('market-loop');
    await page.settle();
    dialog.button('Make route').tap();
    await page.settle();
    expect(page.address, startsWith('/route/market-loop'));
    expect(asList(asMap(page.json(DocumentKind.route, 'market-loop'))['points']).length, greaterThan(2));
    await page.close();
  });

  test('an event goes to its time', () async {
    final TestPage page = await openRecording();
    page.driver.role('group', 'Events').button(RegExp('Iron [Ss]word')).tap();
    await page.settle();
    page.driver.text('1.0 s of 4.0 s').mustExist();
    await page.close();
  });

  test('everybody who plays it is named and opens', () async {
    final TestPage page = await openRecording(files: <String, Object?>{
      'npcs/town/porter.json': npcOf('Porter', modules: <String, Object?>{
        'animus:navigation': <String, Object?>{'enabled': true, 'recording': 'loop'},
      }),
      'routes/market.json': <String, Object?>{
        ...routeOf(2),
        'points': <Object?>[
          pointAt(0, 64, 0),
          <String, Object?>{'recording': 'loop'},
        ],
      },
    });
    page.driver.button(RegExp('Market')).first.mustExist();
    await page.press('Porter');
    expect(page.address, startsWith('/npc/town%2Fporter?tab=movement'));
    await page.close();
  });

  test('facts say more in Advanced', () async {
    final TestPage page = await openRecording();
    page.driver.button(RegExp('^Facts')).tap();
    await page.settle();
    page.driver.text('Length').mustExist();
    page.driver.text('Frame gap').mustBeGone();
    page.driver.role('radiogroup', 'Mode').choose('Advanced');
    await page.settle();
    page.driver.text('Frame gap').mustExist();
    page.driver.mustBeSound();
    await page.close();
  });

  test('a recording without frames says so', () async {
    final TestPage page = await openRecording(more: <String, Object?>{'frames': <Object?>[]});
    page.driver.text('No readable frames to draw').mustExist();
    expect(page.driver.button('Play').isDisabled, isTrue);
    page.driver.button('Trim').mustBeGone();
    page.driver.mustBeSound();
    await page.close();
  });

  for (final double width in <double>[1440, 390]) {
    test('every control has a name at ${width.round()} px', () async {
      final TestPage page = await openRecording(width: width);
      page.driver.mustBeSound();
      await page.close();
    });
  }
}
