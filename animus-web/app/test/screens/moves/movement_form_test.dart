import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

const String navigation = 'animus:navigation', map = 'route-map-npc';

Future<TestPage> openNpc({JsonMap modules = const <String, Object?>{}, JsonMap more = const <String, Object?>{}, JsonMap files = const <String, Object?>{}, bool advanced = false, double width = 1440}) async {
  final TestPage page = await TestPage.open(
    files: filesOf(<String, Object?>{'npcs/town/baker.json': npcOf('Baker', modules: modules, more: more), ...files}),
    at: '/npc/town%2Fbaker?tab=movement',
    advanced: advanced,
    width: width,
  );
  await page.placeMap(map, width: 640, height: 360);
  return page;
}

JsonMap npc(TestPage page) => asMap(page.json(DocumentKind.npc, 'town/baker'));
Object? module(TestPage page, String name) => asMap(npc(page)['modules'])[name];
JsonMap walk(TestPage page) => asMap(module(page, navigation));

const JsonMap ownPoints = <String, Object?>{
  navigation: <String, Object?>{
    'enabled': true,
    'speed': 3,
    'points': <Object?>[
      <String, Object?>{'x': 10, 'y': 64, 'z': 20},
      <String, Object?>{'x': 14, 'y': 64, 'z': 20},
    ],
  },
};

Future<void> choose(TestPage page, String group, String option) async {
  page.driver.role('radiogroup', group).choose(option);
  await page.settle();
}

void main() {
  test('Route starts with a point where the NPC stands', () async {
    final TestPage page = await openNpc();
    await choose(page, 'Moves', 'Route');
    expect(walk(page), <String, Object?>{
      'enabled': true,
      'points': <Object?>[pointAt(10, 64, 20)],
    });
    page.driver.button('Point 1').mustExist();
    await page.close();
  });

  test('Stands still takes the route away, and Undo brings it back', () async {
    final TestPage page = await openNpc(modules: ownPoints);
    await choose(page, 'Moves', 'Stands still');
    expect(npc(page).containsKey('modules'), isFalse);
    page.driver.text('Took the points off Baker').mustExist();
    page.driver.text('Undo').first.tap();
    await page.settle();
    expect(walk(page), ownPoints[navigation]);
    await page.close();
  });

  test('a point opens under its row, and the preview stays', () async {
    final TestPage page = await openNpc(modules: ownPoints);
    page.driver.role('group', 'Points').button(RegExp('^Point 2')).tap();
    await page.settle();
    page.driver.field('Position X')
      ..edit('18')
      ..press('Enter');
    await page.settle();
    expect(asList(walk(page)['points']).last, pointAt(18, 64, 20));
    expect(page.driver.tab('Preview').isSelected, isTrue);
    await page.close();
  });

  test('Route takes a saved route, shows it and opens it', () async {
    final TestPage page = await openNpc(modules: ownPoints, files: <String, Object?>{'routes/market.json': routeOf(3)});
    page.driver.button(RegExp('^Route, ')).tap();
    await page.settle();
    page.driver.dialog().option(RegExp('^Market')).tap();
    await page.settle();
    expect(walk(page), <String, Object?>{'enabled': true, 'route': 'market'});
    page.driver.byId('route-map-route-points-2').mustExist();
    await page.press('Open Market');
    expect(page.address, startsWith('/route/market'));
    await page.close();
  });

  test('Copy for this NPC makes a route of its own in one step', () async {
    final TestPage page = await openNpc(modules: <String, Object?>{
      navigation: <String, Object?>{'enabled': true, 'route': 'market'}
    }, files: <String, Object?>{'routes/market.json': routeOf(3)});
    await page.press('Copy for this NPC');
    final String made = walk(page)['route']! as String;
    expect(made, isNot('market'));
    expect(asList(asMap(page.json(DocumentKind.route, made))['points']), hasLength(3));
    page.driver.press('Mod+z');
    await page.settle();
    expect(walk(page)['route'], 'market');
    expect(page.json(DocumentKind.route, made), isNull);
    await page.close();
  });

  test('a route that is not here says so', () async {
    final TestPage page = await openNpc(modules: <String, Object?>{
      navigation: <String, Object?>{'enabled': true, 'route': 'harbor'}
    });
    page.driver.text(RegExp('ot in this workspace')).mustExist();
    await page.close();
  });

  for (final (String kind, String button, String key) in const <(String, String, String)>[('Route', 'Route', 'route'), ('Recording', 'Recording', 'recording')]) {
    test('$kind takes an id that only the server has in Advanced, and says so', () async {
      for (final bool advanced in const <bool>[true, false]) {
        final TestPage page = await openNpc(files: <String, Object?>{'routes/market.json': routeOf(3), 'recordings/dance.json': recordingOf('dance')}, advanced: advanced);
        await choose(page, 'Moves', kind);
        page.driver.button(RegExp('^$button, ')).tap();
        await page.settle();
        if (advanced) {
          page.driver.focused.edit('harbor');
          await page.settle();
          page.driver.focused.press('Enter');
          await page.settle();
          expect(walk(page)[key], 'harbor');
          page.driver.text(RegExp('ot in this workspace')).mustExist();
        } else {
          page.driver.dialog().role('combobox').mustBeGone();
        }
        await page.close();
      }
    });
  }

  test('Recording plays one of the workspace', () async {
    final TestPage page = await openNpc(files: <String, Object?>{'recordings/dance.json': recordingOf('dance')});
    await choose(page, 'Moves', 'Recording');
    expect(walk(page)['recording'], 'dance');
    page.driver.text('4.0 s').mustExist();
    await choose(page, 'Playback', 'Once');
    expect(walk(page)['playback'], 'once');
    await choose(page, 'Playback', "Recording's");
    expect(walk(page).containsKey('playback'), isFalse);
    await page.close();
  });

  test('pauses are typed in seconds and leave nothing behind', () async {
    final TestPage page = await openNpc(modules: ownPoints);
    page.driver.button(RegExp('^Pauses')).tap();
    await page.settle();
    page.driver.field('For')
      ..edit('2.5')
      ..press('Enter');
    await page.settle();
    expect(walk(page)['pause'], <String, Object?>{'ticks': 50});
    page.driver.field('For')
      ..clear()
      ..press('Enter');
    await page.settle();
    expect(walk(page).containsKey('pause'), isFalse);
    await page.close();
  });

  test('Looks at players is added and taken out', () async {
    final TestPage page = await openNpc();
    await page.press('Add Looks at players');
    expect(module(page, 'animus:look-close'), isNotNull);
    page.driver.button('More for Looks at players').choose('Remove');
    await page.settle();
    expect(npc(page).containsKey('modules'), isFalse);
    await page.close();
  });

  test('a schedule starts with the place of the NPC', () async {
    final TestPage page = await openNpc();
    await page.press('Add Schedule');
    final JsonMap place = asMap(asList(asMap(module(page, 'animus:schedule'))['locations']).single);
    expect((place['x'], place['y'], place['z']), (10, 64, 20));
    await page.close();
  });

  test('riding another NPC is written once that NPC is picked', () async {
    final TestPage page = await openNpc(files: <String, Object?>{'npcs/town/horse.json': npcOf('Horse')}, advanced: true);
    page.driver.button(RegExp('^Rides on')).tap();
    await page.settle();
    await choose(page, 'Vehicle', 'An NPC');
    expect(module(page, 'animus:mount'), isNull);
    page.driver.button(RegExp('^NPC')).tap();
    await page.settle();
    expect(page.driver.dialog().button(RegExp('Baker')).exists, isFalse);
    page.driver.dialog().option(RegExp('^Horse')).tap();
    await page.settle();
    expect(module(page, 'animus:mount'), <String, Object?>{'vehicle': 'horse'});
    page.driver.flip('Rides now');
    await page.settle();
    expect(asMap(module(page, 'animus:mount'))['enabled'], isFalse);
    await page.close();
  });

  test('a seat beside riding takes the sneak click, and says when both want the same', () async {
    final TestPage page = await openNpc(modules: <String, Object?>{
      'animus:riding': <String, Object?>{'enabled': true}
    }, advanced: true);
    page.driver.button(RegExp('^Seat for players')).tap();
    await page.settle();
    page.driver.flip('Players sit');
    await page.settle();
    expect(asMap(module(page, 'animus:seat'))['click'], 'sneak-right');
    await choose(page, 'Click', 'Right-click');
    page.driver.text('Right-click already rides this NPC, so nobody can sit').mustExist();
    await page.close();
  });

  test('walking numbers stand in Advanced only', () async {
    final TestPage page = await openNpc(modules: ownPoints);
    expect(page.driver.button(RegExp('^Walking')).exists, isFalse);
    page.driver.role('radiogroup', 'Mode').choose('Advanced');
    await page.settle();
    page.driver.button(RegExp('^Walking')).tap();
    await page.settle();
    page.driver.flip('Moving');
    await page.settle();
    expect(walk(page)['enabled'], isFalse);
    await page.close();
  });

  test('a trait group gives the route, and Set here copies it', () async {
    final TestPage page = await openNpc(more: <String, Object?>{
      'groups': <Object?>['watch']
    }, files: <String, Object?>{
      'groups/watch.json': <String, Object?>{
        'schemaVersion': 2,
        'revision': 1,
        'id': 'watch',
        'values': <String, Object?>{
          'modules': <String, Object?>{
            navigation: <String, Object?>{'enabled': true, 'route': 'market'}
          }
        },
      },
      'routes/market.json': routeOf(3),
    });
    page.driver.text(RegExp('Taken from watch', caseSensitive: false)).mustExist();
    await page.press('Set Moves here');
    expect(walk(page)['route'], 'market');
    await page.close();
  });

  test('should show a module that a trait group gives, and copy it with Set here', () async {
    final TestPage page = await openNpc(more: <String, Object?>{
      'groups': <Object?>['watch']
    }, files: <String, Object?>{
      'groups/watch.json': <String, Object?>{
        'schemaVersion': 2,
        'revision': 1,
        'id': 'watch',
        'values': <String, Object?>{
          'modules': <String, Object?>{
            'animus:look-close': <String, Object?>{'enabled': true, 'range': 8}
          }
        },
      },
    });
    page.driver.button('Add Looks at players').mustBeGone();
    expect(page.driver.isOn('Looks at players'), isTrue);
    expect(page.driver.state('Looks at players', 'Off').isDisabled, isTrue);
    page.driver.text('Taken from watch').mustExist();
    await page.press('Set Looks at players here');
    expect(module(page, 'animus:look-close'), <String, Object?>{'enabled': true, 'range': 8});
    page.driver.flip('Looks at players');
    await page.settle();
    expect(asMap(module(page, 'animus:look-close'))['enabled'], isFalse);
    await page.close();
  });

  for (final (double width, bool advanced) in <(double, bool)>[(1440, false), (1440, true), (390, false), (390, true)]) {
    test('every control has a name at ${width.round()} px${advanced ? ', advanced' : ''}', () async {
      final TestPage page = await openNpc(
        modules: <String, Object?>{
          ...ownPoints,
          'animus:look-close': <String, Object?>{'enabled': true, 'range': 8},
          'animus:schedule': <String, Object?>{
            'enabled': true,
            'locations': <Object?>[
              <String, Object?>{'time': 1000, 'x': 1, 'y': 64, 'z': 1}
            ]
          },
          'animus:seat': <String, Object?>{'enabled': true},
        },
        advanced: advanced,
        width: width,
      );
      for (final String group in <String>['Route settings', 'Pauses', if (advanced) ...<String>['Walking', 'Rides on', 'Seat for players']]) {
        page.driver.button(RegExp('^$group')).tap();
        await page.settle();
      }
      page.driver.mustBeSound();
      await page.close();
    });
  }
}
