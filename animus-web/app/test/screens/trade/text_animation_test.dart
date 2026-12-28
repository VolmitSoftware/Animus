import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String wave = '/text-animation/town%3Awave';

Map<String, Object?> _wave(List<String> frames, {Map<String, Object?> more = const <String, Object?>{}}) => <String, Object?>{
      'gui/text-animations/town/wave.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'mode': 'ascend', 'frameIntervalMs': 1000, 'frames': frames, ...more},
    };

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json([String id = 'town:wave']) => page.json(DocumentKind.textAnimation, id)! as JsonMap;
  List<Object?> frames() => asList(json()['frames']);
  Future<void> open(List<String> frames, {String at = wave, double width = 1440, Map<String, Object?> more = const <String, Object?>{}}) async =>
      page = await TestPage.open(at: at, files: townFiles(_wave(frames, more: more)), advanced: true, width: width);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> edit(Pattern field, String text) async {
    page.driver.field(field).edit(text);
    await page.settle();
  }

  test('should write a frame while it is typed and go on with Enter', () async {
    await open(<String>['&eHello', '&6Hello']);
    await edit('Text of frame 1', '&aHi');
    expect(frames(), <String>['&aHi', '&6Hello']);
    page.driver.field('Text of frame 1').press('Enter');
    await page.settle();
    expect(page.driver.field('Text of frame 2').isFocused, isTrue);
    page.driver.field('Text of frame 2').press('Enter');
    await page.settle();
    expect(frames(), <String>['&aHi', '&6Hello', '']);
    expect(page.driver.field('Text of frame 3').isFocused, isTrue);
    // An empty last frame is one that waits for its text.
    page.driver.field('Text of frame 3').press('Enter');
    await page.settle();
    expect(frames(), hasLength(3));
    page.driver.mustBeSound();
  });

  test('should add, copy, move and remove frames', () async {
    await open(<String>['One', 'Two']);
    await tap('Add frame');
    await edit('Text of frame 3', 'Three');
    await tap('More, Frame 1');
    page.driver.menuItem('Duplicate').tap();
    await page.settle();
    expect(frames(), <String>['One', 'One', 'Two', 'Three']);
    await tap('Remove Frame 1');
    await tap('More, Frame 3');
    page.driver.menuItem('Move up').tap();
    await page.settle();
    expect(frames(), <String>['One', 'Three', 'Two']);
  });

  test('should show thirty frames a page and turn with Enter', () async {
    await open(<String>[for (int at = 1; at <= 65; at++) 'Frame text $at']);
    page.driver.text('1 to 30 of 65').mustExist();
    page.driver.field('Text of frame 30').press('Enter');
    await page.settle();
    page.driver.text('31 to 60 of 65').mustExist();
    expect(page.driver.field('Text of frame 31').isFocused, isTrue);
  });

  test('should stop adding at 256 frames', () async {
    await open(<String>[for (int at = 1; at <= 256; at++) 'Text $at']);
    expect(page.driver.button(RegExp('^Add frame')).isDisabled, isTrue);
  });

  test('should show colors as squares, with one stop for Tab', () async {
    await open(<String>['&c', '&6', '&e']);
    page.driver.button('Frame 2, #FFAA00').tap();
    await page.settle();
    await edit('Text of frame 2', '&a');
    expect(frames(), <String>['&c', '&a', '&e']);
    page.driver.button(RegExp('^Frame 2, ')).press('Alt+ArrowRight');
    await page.settle();
    expect(frames(), <String>['&c', '&e', '&a']);
    page.driver.button(RegExp('^Frame 3, ')).press('ArrowLeft');
    await page.settle();
    expect(page.driver.button(RegExp('^Frame 2, ')).isPressed, isTrue);
    expect(page.driver.button(RegExp('^Frame 2, ')).isFocused, isTrue);
    await tap('More for frame 2');
    page.driver.menuItem('Remove').tap();
    await page.settle();
    expect(frames(), <String>['&c', '&a']);
    await tap('Add frame');
    expect(frames(), <String>['&c', '&a', '&a']);
    page.driver.mustBeSound();
  });

  test('should keep the squares while the color of one is typed', () async {
    await open(<String>['&c', '&6']);
    await edit('Text of frame 1', 'Red');
    page.driver.button(RegExp('^Frame 1, ')).mustExist();
    await tap('Add frame');
    page.driver.button(RegExp('^Frame 1, ')).mustBeGone();
    page.driver.field('Text of frame 3').mustExist();
  });

  test('should write order, speed and who sees it', () async {
    await open(<String>['One', 'Two']);
    page.driver.field('Order').choose('Back and forth');
    await page.settle();
    await edit('Each frame', '250');
    await edit('Show when', 'viewer.level > 5');
    expect(json()['mode'], 'ascend_descend');
    expect(json()['frameIntervalMs'], 250);
    expect(json()['show'], 'viewer.level > 5');
  });

  test('should play, hold and step through the frames', () async {
    await open(<String>['One', 'Two', 'Three']);
    await tap('Pause');
    await tap('Next frame');
    page.driver.button('Play').mustExist();
    final String at = page.driver.text(RegExp(r'^Frame \d of 3$')).words;
    await tap('Previous frame');
    expect(page.driver.text(RegExp(r'^Frame \d of 3$')).words, isNot(at));
    page.driver.text(RegExp(r'^\d+ / \d+ ticks$')).mustExist();
    page.driver.button('New roll').mustBeGone();
    page.driver.text('|animation.town:wave|').mustExist();
    await tap('Copy the token');
    page.driver.text('Copied |animation.town:wave|').mustExist();
  });

  test('should roll an order that is random anew', () async {
    await open(<String>['One', 'Two', 'Three'], more: <String, Object?>{'mode': 'random'});
    await tap('New roll');
    page.driver.button('Pause').mustExist();
    page.driver.mustBeSound();
  });

  test('should say when the sample viewer sees nothing', () async {
    await open(<String>['One'], more: <String, Object?>{'show': 'viewer.level > 9000'});
    page.driver.text('Hidden for the sample viewer').mustExist();
    page.driver.button('Play').mustBeGone();
  });

  test('should copy the values of a preset in', () async {
    await open(const <String>['One'], at: '/text-animation/town%3Asparkle');
    await tap('Copy fields in');
    expect(json('town:sparkle').containsKey('preset'), isFalse);
    expect(json('town:sparkle')['mode'], 'ascend_descend');
    expect(json('town:sparkle')['frameIntervalMs'], 300);
  });

  test('should lead with the running text on a phone', () async {
    await open(<String>['&6One', 'Two'], width: 390);
    expect(page.driver.tab('Preview').isSelected, isTrue);
    page.driver.tab('Frames').tap();
    await page.settle();
    await edit('Text of frame 1', 'First');
    expect(frames().first, 'First');
    page.driver.mustBeSound();
  });
}
