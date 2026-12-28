import 'dart:convert';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String hub = '/menu/town%3Ahub';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  JsonMap json() => page.json(DocumentKind.menu, 'town:hub')! as JsonMap;
  JsonMap part(int at) => asMap(asList(json()['components'])[at]);
  Future<void> open({String at = hub, double width = 1440, Map<String, Object?> more = const <String, Object?>{}}) async => page = await TestPage.open(at: at, files: townFiles(more), advanced: true, width: width);
  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Future<void> enter(String field, String text) async {
    page.driver.field(field).first.edit(text);
    page.driver.field(field).first.press('Enter');
    await page.settle();
  }

  Future<void> edit(String field, String text) async {
    page.driver.field(field).edit(text);
    await page.settle();
  }

  test('should list what each part is and where it stands', () async {
    await open();
    page.driver.text('Button, Emerald').mustExist();
    page.driver.text('Decoration, Town hub').mustExist();
    page.driver.text('Button, Head of the viewer').mustExist();
    page.driver.text('-0.8, 0.4, 0').mustExist();
    page.driver.mustBeSound();
  });

  test('should place, rename and hide a part', () async {
    await open();
    await tap(RegExp('^market'));
    await enter('Name', 'shop');
    expect(part(1)['id'], 'shop');
    await enter('Name', 'stone');
    page.driver.text('"stone" is taken').mustExist();
    page.driver.field('Position Y').edit('0.75');
    await page.settle();
    expect(part(1)['offset'], <Object?>[-0.8, 0.75, 0]);
    await edit('Show when', 'viewer.level > 5');
    expect(part(1)['show'], 'viewer.level > 5');
    page.driver.field('Show when').clear();
    await page.settle();
    expect(part(1).containsKey('show'), isFalse);
  });

  test('should leave out what a floating icon does nothing with, but for what the file has', () async {
    await open();
    await tap(RegExp('^market'));
    for (final String name in <String>['Lore', 'Skin refresh', 'Refresh']) {
      page.driver.field(name).mustBeGone();
    }
    await page.close();
    final JsonMap hub = asMap(jsonDecode(utf8.decode(townFiles()['gui/menus/town/hub.json']!)));
    final List<Object?> parts = <Object?>[...asList(hub['components'])];
    final JsonMap data = asMap(asMap(parts[1])['data']);
    parts[1] = <String, Object?>{...asMap(parts[1]), 'data': <String, Object?>{...data, 'icon': <String, Object?>{'type': 'text', 'text': 'Market', 'refreshTicks': 5}}};
    await open(more: <String, Object?>{'gui/menus/town/hub.json': <String, Object?>{...hub, 'components': parts}});
    await tap(RegExp('^market'));
    page.driver.field('Refresh').mustExist();
    page.driver.text('Not used in a menu').mustExist();
  });

  test('should write a motion as numbers and drop it with its last value', () async {
    await open();
    await tap(RegExp('^market'));
    await tap(RegExp('^Motion'));
    await edit('Shift Y', '-0.5');
    await edit('Time', '8');
    expect(part(1)['motion'], <String, Object?>{'y': -0.5, 'ticks': 8});
    page.driver.field('Shift Y').clear();
    page.driver.field('Time').clear();
    await page.settle();
    expect(part(1).containsKey('motion'), isFalse);
  });

  test('should take an expression for a part of the motion', () async {
    await open();
    await tap(RegExp('^market'));
    await tap(RegExp('^Motion'));
    await tap('Scale from an expression');
    await edit('Scale', '1 + viewer.level / 10');
    expect(part(1)['motion'], <String, Object?>{'scale': '1 + viewer.level / 10'});
    await tap('Scale as a number');
    expect(part(1).containsKey('motion'), isFalse);
    await tap('Shift from an expression');
    await edit('Shift Y', 'viewer.y');
    expect(asMap(part(1)['motion'])['y'], 'viewer.y');
  });

  test('should drop a motion that is reset with several values', () async {
    await open();
    await tap(RegExp('^market'));
    await tap(RegExp('^Motion'));
    await edit('Shift X', '1');
    await edit('Shift Y', '2');
    expect(part(1)['motion'], <String, Object?>{'x': 1, 'y': 2});
    await tap(RegExp('^Reset Shift'));
    expect(part(1).containsKey('motion'), isFalse);
  });

  test('should add a part of the kind that is picked, copy and remove it', () async {
    await open();
    await tap('Add component');
    page.driver.menuItem(RegExp('^Slider')).tap();
    await page.settle();
    expect(part(6)['id'], 'slider7');
    page.driver.field('Variable').mustExist();
    await tap('More, slider7');
    page.driver.menuItem('Duplicate').tap();
    await page.settle();
    expect(part(7)['id'], 'slider7_copy');
    await tap('Remove slider7');
    page.driver.text('Removed slider7').mustExist();
    expect(asList(json()['components']), hasLength(7));
  });

  test('should take a renamed list along in the actions that turn its pages', () async {
    await open(
      at: '/menu/town%3Apaged',
      more: <String, Object?>{
        'gui/menus/town/paged.json': <String, Object?>{
          'offset': <double>[0, 1.6, 2.5],
          'components': <Object?>[
            <String, Object?>{
              'id': 'players',
              'offset': <double>[0, 0, 0],
              'data': <String, Object?>{'type': 'list', 'var': 'entry', 'source': "['a']", 'template': <String, Object?>{'type': 'decoration', 'icon': <String, Object?>{'type': 'text', 'text': '{{ entry }}'}}},
            },
            <String, Object?>{
              'id': 'next',
              'offset': <double>[1, 0, 0],
              'data': <String, Object?>{'type': 'button', 'icon': <String, Object?>{'type': 'text', 'text': 'Next'}, 'actions': <Object?>[<String, Object?>{'type': 'navigate', 'mode': 'page', 'target': 'next', 'list': 'players'}]},
            },
          ],
        },
      },
    );
    await tap(RegExp('^players'));
    await enter('Name', 'people');
    final JsonMap next = asMap(asList((page.json(DocumentKind.menu, 'town:paged')! as JsonMap)['components'])[1]);
    expect(asMap(asList(asMap(next['data'])['actions']).single)['list'], 'people');
  });

  test('should write where the menu opens and what closes it', () async {
    await open(at: '$hub?tab=menu');
    page.driver.field('Opens at Y').edit('2');
    await page.settle();
    expect(json()['offset'], <Object?>[0, 2, 2.5]);
    page.driver.flip('Close on death');
    page.driver.flip('Close on teleport');
    await page.settle();
    expect(json()['closeOnDeath'], isTrue);
    expect(json()['closeOnTeleport'], isNot(true));
    await edit('Closes after', '12');
    expect(json()['maxDistance'], 12);
    page.driver.mustBeSound();
  });

  test('should name constants and lists of actions', () async {
    await open(at: '$hub?tab=menu');
    await tap(RegExp('^Constants'));
    await tap('Add constant');
    expect(json()['vars'], <String, Object?>{'value1': '0'});
    await enter('Name', 'Not So');
    page.driver.text('Use a-z, 0-9 and _, with a letter first').mustExist();
    await enter('Name', 'limit');
    await edit('Value', '5');
    expect(json()['vars'], <String, Object?>{'limit': '5'});
    page.driver.mustBeSound();
    await tap('Remove limit');
    expect(json().containsKey('vars'), isFalse);
    await tap(RegExp('^Named actions'));
    await tap('Add list');
    expect(json()['actions'], <String, Object?>{'list1': <Object?>[]});
    page.driver.mustBeSound();
  });

  test('should lead with the picture on a phone', () async {
    await open(width: 390);
    expect(page.driver.tab('Preview').isSelected, isTrue);
    page.driver.tab('Components').tap();
    await page.settle();
    await tap(RegExp('^market'));
    page.driver.mustBeSound();
  });
}
