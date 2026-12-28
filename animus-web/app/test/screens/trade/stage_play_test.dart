import 'dart:math' show max, min;

import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/gui/world_stage_view.dart';
import 'package:animus_editor/parts/stage/stage.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart' hide Stage, StageFrame;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  StageView view() => page.driver.widgets<Stage>().single.view;
  StageController stage() => view().controller;

  Future<void> open(String at, {double width = 1440, Map<String, Object?> more = const <String, Object?>{}}) async {
    page = await TestPage.open(at: at, files: townFiles(more), advanced: true, width: width);
    // The canvas of a browser does this.
    await page.editor.models.load();
    stage().frame;
    await page.settle();
  }

  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  WorldStageView shown() => page.driver.widgets<WorldStageView>().single;

  /// What stands on the stage right now, by key.
  Map<String, StageThing> things() {
    stage().frame;
    return <String, StageThing>{for (final StageThing each in stage().stage.things) each.key: each};
  }

  String text(String key) => (things()[key]! as WorldText).text;

  StagePoint at(Vector3 place) {
    final ScreenPoint point = stage().locate(place)!;
    return StagePoint(point.x, point.y);
  }

  Vector3 placeOf(String key) => switch (things()[key]) {
    final Figure figure => figure.place.translation,
    final WorldText words => words.place + const Vector3(0, .1, 0),
    _ => fail('$key is not on the stage'),
  };

  Future<void> press(String key) async {
    final StagePoint to = at(placeOf(key));
    page.driver.run(() => view().onPoint!(to));
    page.driver.run(() => view().onPick!(to));
    await page.settle();
  }

  JsonMap sign(Map<String, Object?> more) => <String, Object?>{
    'schemaVersion': 3,
    'revision': 1,
    'anchor': <String, Object?>{
      'world': 'world',
      'position': <double>[100, 70, 100],
    },
    ...more,
  };

  group('a hologram', () {
    const String welcome = '/hologram/town%3Awelcome';

    test('should hang two blocks over the ground with a player beside it', () async {
      await open(welcome);
      final Map<String, StageThing> on = things();
      expect((on['visit/text']! as WorldText).place.y, 2);
      expect(on.keys, containsAll(<String>['visit/line:0', 'visit/line:1', 'visit/hitbox', 'player']));
      final Figure player = on['player']! as Figure;
      expect(player.place.translation.y, 0);
      expect(((on['visit/text']! as WorldText).place - player.place.translation).length, greaterThan(1));
    });

    test('should hang over the NPC that shows it, without a player', () async {
      final Object npc = <String, Object?>{
        'schemaVersion': 1,
        'id': 'town:clerk',
        'type': 'minecraft:player',
        'name': 'Clerk',
        'position': <String, Object?>{'world': 'world', 'x': 4.5, 'y': 70, 'z': 8.5},
        'modules': <String, Object?>{
          'animus:gui': <String, Object?>{
            'hologram': <String, Object?>{'id': 'town:welcome'},
          },
        },
      };
      await open(welcome, more: <String, Object?>{'npcs/town/clerk.json': npc});
      final Map<String, StageThing> on = things();
      expect(on.keys, contains('npc'));
      expect(on.keys, isNot(contains('player')));
      expect((on['npc']! as Figure).place.translation.y, 0);
      expect((on['visit/text']! as WorldText).place.y, closeTo(2.4, 1e-9), reason: '0.6 over 1.8 blocks');
    });

    test('should run its actions for a press, mark the sound and say what happened', () async {
      await open(
        '/hologram/town%3Asign',
        more: <String, Object?>{
          'gui/holograms/town/sign.json': sign(<String, Object?>{
            'lines': <Object?>['Press me'],
            'actions': <Object?>[
              <String, Object?>{'type': 'sound', 'sound': 'minecraft:ui.button.click'},
              <String, Object?>{'type': 'message', 'message': '&aHello {{ viewer.name }}'},
            ],
          }),
        },
      );
      final StagePoint middle = at(placeOf('visit/text'));
      expect(page.driver.run(() => view().onPoint!(middle)), isTrue);
      expect(things()['press'], isA<StageLines>());
      expect(page.driver.run(() => view().onPoint!(const StagePoint(2, 470))), isFalse);
      expect(things().keys, isNot(contains('press')));
      page.driver.run(() => view().onPick!(middle));
      page.driver.pump(const Duration(milliseconds: 100));
      expect(things().values.whereType<ParticleSource>().single.type, 'note');
      await page.settle();
      page.driver.text('Hello Steve').mustExist();
      await tap('Again');
      page.driver.text('Hello Steve').mustBeGone();
      page.driver.mustBeSound();
    });

    test('should tell the second button and Shift from a plain press', () async {
      JsonMap says(String trigger) => <String, Object?>{'type': 'message', 'trigger': trigger, 'message': 'Heard $trigger'};
      await open(
        '/hologram/town%3Asign',
        more: <String, Object?>{
          'gui/holograms/town/sign.json': sign(<String, Object?>{
            'lines': <Object?>['Press me'],
            'actions': <Object?>[says('right_click'), says('shift_right_click')],
          }),
        },
      );
      final StagePoint middle = at(placeOf('visit/text'));
      Future<void> second({bool shift = false}) async {
        page.driver.run(() => view().onSecond!(StagePoint(middle.x, middle.y, shift: shift)));
        await page.settle();
      }

      page.driver.run(() => view().onPick!(middle));
      await page.settle();
      page.driver.text(RegExp('^Heard')).mustBeGone();
      await second();
      page.driver.text('Heard right_click').mustExist();
      page.driver.text('Heard shift_right_click').mustBeGone();
      await second(shift: true);
      page.driver.text('Heard shift_right_click').mustExist();
    });

    test('should turn its pages by a press and by the keyboard', () async {
      await open(
        '/hologram/town%3Abook',
        more: <String, Object?>{
          'gui/holograms/town/book.json': sign(<String, Object?>{
            'pages': <Object?>[
              <String, Object?>{
                'id': 'news',
                'lines': <String>['News'],
              },
              <String, Object?>{
                'id': 'rules',
                'lines': <String>['Rules'],
              },
            ],
            'actions': <Object?>[
              <String, Object?>{'type': 'navigate', 'mode': 'page', 'target': 'next'},
            ],
          }),
        },
      );
      expect(text('visit/text'), 'News');
      await press('visit/text');
      expect(text('visit/text'), 'Rules');
      page.driver.byId('hologram-stage-press-hitbox').press('Enter');
      await page.settle();
      expect(text('visit/text'), 'News');
    });

    test('should follow its text animation while it plays', () async {
      await open(
        '/hologram/town%3Ashine',
        more: <String, Object?>{
          'gui/holograms/town/shine.json': sign(<String, Object?>{
            'lines': <Object?>['|animation.sparkle|Shop'],
          }),
        },
      );
      final Set<String> seen = <String>{};
      for (int at = 0; at < 8; at++) {
        await page.settle();
        seen.add(text('visit/text'));
      }
      expect(seen.length, greaterThan(1));
      await tap('Pause');
      final String held = text('visit/text');
      await page.settle(const Duration(seconds: 2));
      expect(text('visit/text'), held);
    });

    test('should open the row of the line that is pressed while it is edited', () async {
      await open(welcome);
      await tap('Play');
      await press('visit/line:0');
      page.driver.field('Scale').mustExist();
      expect(page.json(DocumentKind.hologram, 'town:welcome'), isA<JsonMap>().having((JsonMap json) => json['revision'], 'revision', 1));
    });

    test('should leave out the player who is not wanted', () async {
      await open(welcome);
      await tap('More for the view');
      page.driver.menuItem('Player beside').tap();
      await page.settle();
      expect(things().keys, isNot(contains('player')));
    });
  });

  group('a menu', () {
    const String hub = '/menu/town%3Ahub';

    test('should open before the eye of the player and show the player once the view is turned', () async {
      await open(hub);
      things();
      expect(stage().camera.eye.place.y, closeTo(1.62, 1e-9));
      expect(stage().camera.eye.fieldOfView, 70);
      expect(things().keys, isNot(contains('player')));
      page.driver.run(() => stage().turnBy(80, 0));
      things();
      page.driver.run(() => stage().camera.advance(1));
      expect(things().keys, contains('player'));
      expect(stage().camera.eye.place.z, lessThan(0), reason: 'from behind the player');
      page.driver.run(stage().reset);
      things();
      page.driver.run(() => stage().camera.advance(1));
      expect(things().keys, isNot(contains('player')));
    });

    test('should run what a press on a part does', () async {
      await open(hub);
      await press('visit/head');
      page.driver.text('That is you.').mustExist();
      expect(text('visit/sound'), 'Sound on');
      await press('visit/sound');
      expect(text('visit/sound'), 'Sound off');
      page.driver.mustBeSound();
    });

    test('should open the window of a press over the stage and leave it with Escape', () async {
      await open(hub);
      await press('visit/market');
      page.driver.role('group', RegExp('Town board')).mustExist();
      expect(things().keys.where((String key) => key.startsWith('visit/')), isEmpty, reason: 'a window takes the place of the menu');
      page.driver.byId('menu-stage-window-over').press('Escape');
      await page.settle();
      page.driver.role('group', RegExp('Town board')).mustBeGone();
      await tap('Open again');
      expect(things().keys, contains('visit/head'));
    });

    test('should come back after it was closed', () async {
      await open(hub);
      await press('visit/close');
      expect(shown().world.visit.open, isFalse);
      await tap('Open again');
      expect(shown().world.visit.open, isTrue);
    });

    test('should open the row of any part that is pressed while it is edited, and ring it', () async {
      await open(hub);
      await tap('Play');
      await press('visit/title');
      page.driver.field('Name').mustExist();
      expect(shown().rings!(), hasLength(1));
      expect(shown().world.visit.events, isEmpty);
    });

    test('should ring a part as it is now, before the stage has drawn it', () async {
      await open(hub);
      await tap('Play');
      await press('visit/title');
      double width() {
        final Iterable<double> xs = shown().rings!().single.corners.map((Vector3 each) => each.x);
        return xs.reduce(max) - xs.reduce(min);
      }

      final double before = width();
      page.driver.field('Text').edit('A title that is a good deal longer than the old one');
      await page.settle();
      expect(width(), greaterThan(before * 1.5));
    });

    test('should lead to its parts with the keyboard', () async {
      await open(hub);
      page.driver.byId('menu-stage-press-head').press('Enter');
      await page.settle();
      page.driver.text('That is you.').mustExist();
    });

    test('should hold on a phone', () async {
      await open(hub, width: 390);
      things();
      expect(stage().camera.eye.fieldOfView, greaterThanOrEqualTo(70));
      page.driver.mustBeSound();
    });
  });
}
