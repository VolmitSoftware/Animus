import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String welcome = '/hologram/town%3Awelcome';

/// With values that Simple does not show.
const Map<String, Object?> _rich = <String, Object?>{
  'schemaVersion': 3,
  'revision': 1,
  'anchor': <String, Object?>{'world': 'world', 'position': <Object?>[12.5, 66, -4.5]},
  'lines': <Object?>[
    <String, Object?>{'text': 'Welcome to town', 'scale': 2, 'show': 'viewer.level > 5'},
    'Second',
  ],
  'style': <String, Object?>{'textOpacity': 200},
  'hitbox': <String, Object?>{'width': 1.5, 'height': 0.4},
};

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json([String id = 'town:welcome']) => page.json(DocumentKind.hologram, id)! as JsonMap;
  List<Object?> lines() => asList(json()['lines']);
  Future<void> open({String at = welcome, bool advanced = true, double width = 1440, Map<String, Object?> more = const <String, Object?>{}}) async => page = await TestPage.open(at: at, files: townFiles(more), advanced: advanced, width: width);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  /// Opens the first line, whose text is the name of the file as well.
  Future<void> first() async {
    page.driver.button(RegExp('^Welcome to town')).last.tap();
    await page.settle();
  }

  Future<void> item(Pattern name) async {
    page.driver.menuItem(name).tap();
    await page.settle();
  }

  Future<void> edit(Pattern field, String text) async {
    page.driver.field(field).edit(text);
    await page.settle();
  }

  test('should list the lines as they read, and write one while it is typed', () async {
    await open();
    page.driver.text('Welcome to town').mustExist();
    page.driver.button('Emerald').mustExist();
    page.driver.button('Oak log').mustExist();
    await first();
    await edit('Line 1', '&aHarbor');
    expect(lines().first, '&aHarbor');
    page.driver.button(RegExp('^Undo:')).tap();
    await page.settle();
    expect(lines().first, '&6&lWelcome to town');
    page.driver.mustBeSound();
  });

  test('should add lines of every kind, copy, and remove one with a way back', () async {
    await open();
    await tap('Add line');
    expect(lines(), hasLength(6));
    expect(lines().last, isA<String>());
    await tap('Add another kind of line');
    await item('Player head');
    expect(asMap(lines().last)['head'], isNotNull);
    page.driver.field('Player').mustExist();
    await tap(RegExp(r'^Remove .*Emerald'));
    expect(lines(), hasLength(6));
    page.driver.button(RegExp('^Undo:')).tap();
    await page.settle();
    expect(lines(), hasLength(7));
  });

  test('should offer only text and items in Simple', () async {
    await open(advanced: false);
    await tap('Add another kind of line');
    page.driver.menuItem('Item').mustExist();
    page.driver.menuItem('Entity').mustBeGone();
    page.driver.tab('Style').mustBeGone();
  });

  test('should keep in Simple what only Advanced shows', () async {
    await open(advanced: false, more: <String, Object?>{'gui/holograms/town/welcome.json': _rich});
    page.driver.text(RegExp('advanced settings? (is|are) set')).mustBeGone();
    page.driver.tab('Where').tap();
    await page.settle();
    page.driver.text(RegExp('advanced settings? (is|are) set')).mustExist();
    page.driver.tab('Lines').tap();
    await page.settle();
    await first();
    await edit('Line 1', 'Harbor');
    await tap(RegExp('^More, .*Harbor'));
    await item('Move down');
    expect(json(), <String, Object?>{
      ..._rich,
      'lines': <Object?>[
        'Second',
        <String, Object?>{'text': 'Harbor', 'scale': 2, 'show': 'viewer.level > 5'},
      ],
      'revision': json()['revision'],
    });
  });

  test('should keep the text of a line that gets a size and a condition', () async {
    await open();
    await first();
    await edit('Scale', '2');
    expect(lines().first, <String, Object?>{'text': '&6&lWelcome to town', 'scale': 2});
    await edit('Show when', 'viewer.level > 5');
    expect(asMap(lines().first)['show'], 'viewer.level > 5');
    page.driver.field('Scale').clear();
    page.driver.field('Show when').clear();
    await page.settle();
    expect(lines().first, <String, Object?>{'text': '&6&lWelcome to town'});
  });

  test('should change the kind of a line', () async {
    await open();
    await first();
    page.driver.field('Kind').choose('Block');
    await page.settle();
    expect(asMap(lines().first)['block'], isNotNull);
  });

  test('should give the lines to the first page and edit each page by itself', () async {
    await open();
    await tap(RegExp('^Pages'));
    await tap('Add page');
    expect(json().containsKey('lines'), isFalse);
    expect(asMap(asList(json()['pages']).single)['id'], 'page1');
    expect(asList(asMap(asList(json()['pages']).single)['lines']), hasLength(5));
    await tap('Add page');
    page.driver.text('Page 2').mustExist();
    await tap(RegExp('^Page 2'));
    await edit('Line 1', 'Second');
    expect(asMap(asList(json()['pages'])[1])['lines'], <Object?>['Second']);
    await tap('Show the lines of page1');
    page.driver.text('Welcome to town').mustExist();
    page.driver.mustBeSound();
  });

  test('should take the clicks along that turn to a renamed page', () async {
    await open(
      at: '/hologram/town%3Aturning',
      more: <String, Object?>{
        'gui/holograms/town/turning.json': <String, Object?>{
          'anchor': <String, Object?>{'world': 'world', 'position': <double>[0, 64, 0]},
          'pages': <Object?>[
            <String, Object?>{'id': 'news', 'lines': <String>['News']},
            <String, Object?>{'id': 'rules', 'lines': <String>['Rules']},
          ],
          'actions': <Object?>[<String, Object?>{'type': 'navigate', 'target': 'rules'}],
        },
      },
    );
    await tap(RegExp('^rules'));
    page.driver.field('Name').edit('news');
    page.driver.field('Name').press('Enter');
    await page.settle();
    page.driver.text('"news" is taken').mustExist();
    page.driver.field('Name').edit('law');
    page.driver.field('Name').press('Enter');
    await page.settle();
    expect(asMap(asList(json('town:turning')['pages'])[1])['id'], 'law');
    expect(asMap(asList(json('town:turning')['actions']).single)['target'], 'law');
  });

  test('should add a variant that shows other lines while its condition holds', () async {
    await open();
    await tap(RegExp('^Variants'));
    await tap('Add variant');
    final JsonMap variant = asMap(asList(json()['variants']).single);
    expect(variant['id'], 'variant1');
    expect(asMap(variant['presentation'])['lines'], lines());
    await first();
    await edit('Line 1', 'Good night');
    expect(asList(asMap(asMap(asList(json()['variants']).single)['presentation'])['lines']).first, 'Good night');
    expect(lines().first, '&6&lWelcome to town');
  });

  test('should hang over an NPC once and say which one', () async {
    await open(at: '$welcome?tab=where');
    await tap(RegExp('^Above NPC'));
    page.driver.option(RegExp('^Greeter')).last.tap();
    await page.settle();
    expect(asList(asMap(json()['anchor'])['position']), hasLength(3));
    expect(asList(asMap(json()['anchor'])['position'])[1], isNot(66));
    await edit('Position X', '3');
    expect(asList(asMap(json()['anchor'])['position'])[0], 3);
    page.driver.button('Above NPC, Pick an NPC').mustExist();
  });

  test('should write turn, distance and refresh, and drop an empty refresh', () async {
    await open(at: '$welcome?tab=where');
    await edit('Turn', '45');
    await edit('Seen from', '32');
    expect(json()['yaw'], 45);
    expect(json()['viewDistance'], 32);
    await tap(RegExp('^Refresh'));
    page.driver.text('Not used yet').mustBeGone();
    await edit('Content', '20');
    expect(json()['refresh'], <String, Object?>{'contentTicks': 20});
    page.driver.field('Content').clear();
    await page.settle();
    expect(json().containsKey('refresh'), isFalse);
  });

  test('should write the style and the click box, and drop them with the last value', () async {
    await open(at: '$welcome?tab=style');
    await edit('Text opacity', '100');
    expect(json()['style'], <String, Object?>{'textOpacity': 100});
    page.driver.field('Text opacity').clear();
    await page.settle();
    expect(json().containsKey('style'), isFalse);
    page.driver.tab('Clicks').tap();
    await page.settle();
    page.driver.field('Width').clear();
    page.driver.field('Line height').clear();
    await page.settle();
    expect(json().containsKey('hitbox'), isFalse);
    page.driver.flip('One box a line');
    await page.settle();
    expect(asMap(json()['hitbox']), hasLength(1));
    page.driver.mustBeSound();
  });

  test('should lead with the picture on a phone', () async {
    await open(width: 390);
    expect(page.driver.tab('Preview').isSelected, isTrue);
    page.driver.tab('Lines').tap();
    await page.settle();
    await first();
    page.driver.mustBeSound();
  });
}
