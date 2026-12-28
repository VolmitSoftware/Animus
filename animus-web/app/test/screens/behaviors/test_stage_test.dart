import 'dart:typed_data';

import 'package:animus_editor/host/slots.dart' show StagePoint, StageView;
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/parts/gui/tried_window.dart';
import 'package:animus_editor/parts/gui/world_stage_view.dart';
import 'package:animus_editor/parts/stage/stage.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/screens/test/test_stage.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart' show PageFind;
import 'package:block_stage/block_stage.dart' hide Stage, StageFrame;

import 'package:test/test.dart';

import '../../support/page.dart';
import '../trade/town.dart' as trade;
import 'town.dart';

JsonMap _act(String capability, [JsonMap arguments = const <String, Object?>{}]) => <String, Object?>{
  'type': 'action',
  'capability': 'animus:$capability',
  'arguments': arguments,
};

const JsonMap _wait = <String, Object?>{'type': 'wait', 'ticks': 40};

void main() {
  late TestPage page;

  tearDown(() async {
    expect(page.driver.faults, isEmpty);
    await page.close();
  });

  StageView view() => page.driver.widgets<Stage>().first.view;
  StageController stage() => view().controller;

  Future<void> show(
    List<Object?> steps, {
    bool server = false,
    bool still = false,
    List<Object?>? triggers,
    Map<String, Object?> more = const <String, Object?>{},
    String? npcName = 'Baker',
  }) async {
    page = await TestPage.open(
      files: <String, Uint8List>{
        ...trade.townFiles(),
        ...filesOf(<String, Object?>{
          'behaviors/town/deal.json': behavior('town:deal', steps: steps, server: server, triggers: triggers),
          if (npcName != null) 'npcs/town/baker.json': npc('baker', npcName, behaviors: <String>['town:deal']),
          ...more,
        }),
      },
      at: '/behavior/town%3Adeal',
      advanced: true,
    );
    if (still) page.host.page.report(reducedMotion: true);
    // The canvas of a browser does this.
    await page.editor.models.load();
    await page.settle();
  }

  Future<void> tap(Pattern button) async {
    page.driver.button(button).tap();
    await page.settle();
  }

  Vector3 feet() {
    stage().frame;
    return (stage().stage.things.firstWhere((StageThing each) => each.key == TestStage.key) as Figure).place.translation;
  }

  PageFind chat(Pattern words) => page.driver.role('list', 'Chat').text(words);

  test('should bring the lines when their steps run', () async {
    await show(<Object?>[say('First.'), _wait, say('Second.')]);
    await tap('Run');
    chat('First.').mustExist();
    chat('Second.').mustBeGone();
    page.driver.role('img', 'Running').mustExist();
    await page.settle(const Duration(seconds: 3));
    chat('Second.').mustExist();
    chat('End').mustExist();
    page.driver.role('img', 'Running').mustBeGone();
  });

  test('should ring how near somebody has to come', () async {
    await show(
      <Object?>[say('Hello.')],
      triggers: <Object?>[
        <String, Object?>{'id': 'near', 'event': 'proximity', 'radius': 5, 'routine': 'main'},
      ],
    );
    feet();
    final StageLines ring = stage().stage.things.whereType<StageLines>().firstWhere((StageThing each) => each.key == 'circle');
    expect(Vector3(ring.ends[0], 0, ring.ends[2]).length, closeTo(5, 1e-6));
  });

  test('should show all of it at once to somebody who wants less motion', () async {
    await show(<Object?>[say('First.'), _wait, say('Second.')], still: true);
    await tap('Run');
    chat('Second.').mustExist();
    page.driver.button('Play').first.mustExist();
  });

  test('should begin when the player clicks the NPC, and go on with the next click', () async {
    await show(<Object?>[say('Hello.')]);
    stage().frame;
    final ScreenPoint middle = stage().locate(const Vector3(0, 1, 0))!;
    final StagePoint at = StagePoint(middle.x, middle.y);
    expect(page.driver.run(() => view().onPoint!(at)), isTrue);
    page.driver.run(() => view().onPick!(at));
    await page.settle();
    chat('Hello.').mustExist();
    page.driver.run(() => view().onPick!(at));
    await page.settle();
    expect(chat('Hello.').count, 2);
  });

  test('should walk where it is sent, and back when the time goes back', () async {
    await show(<Object?>[
      _act('navigate', const <String, Object?>{'x': 12.5, 'y': 64, 'z': 20.5, 'speed': 4}),
    ]);
    expect(feet(), Vector3.zero);
    await tap('Run');
    await page.settle(const Duration(seconds: 2));
    expect(feet().x, closeTo(2, 1e-6));
    page.driver.role('slider', 'Time').press('Home');
    await page.settle();
    expect(feet(), Vector3.zero);
  });

  test('should spread the particles of a step however long the stage was open', () async {
    await show(<Object?>[_wait, _act('spawn-particle', const <String, Object?>{'particle': 'minecraft:flame', 'count': 20, 'spread': .5}), _wait]);
    stage().clock.advance(60);
    await tap('Run');
    expect(stage().frame.particles, isEmpty);
    await page.settle(const Duration(milliseconds: 2500));
    expect(stage().frame.particles, isNotEmpty);
    await page.settle(const Duration(seconds: 6));
    stage().clock.advance(6);
    expect(stage().frame.particles, isEmpty);
  });

  test('should open a shop over the stage that can be used and closed', () async {
    await show(<Object?>[
      _act('open-shop', const <String, Object?>{'shop': 'town:market'}),
    ]);
    page.driver.role('dialog', 'Window').mustBeGone();
    await tap('Run');
    page.driver.role('dialog', 'Window').mustExist();
    page.driver.role('dialog', 'Window').press('Escape');
    await page.settle();
    page.driver.role('dialog', 'Window').mustBeGone();
    expect(page.driver.button('Run').isFocused, isTrue);
    await tap('Again');
    page.driver.role('dialog', 'Window').mustExist();
  });

  test('should say that a window is not here', () async {
    await show(<Object?>[
      _act('open-gui', const <String, Object?>{'gui': 'town:gone'}),
    ]);
    await tap('Run');
    page.driver.text(RegExp('is not here')).mustExist();
    expect(page.driver.widgets<OverWindow>(), isEmpty);
  });

  test('should put a floating menu in the place of the NPC until it is closed', () async {
    await show(
      <Object?>[
        _act('open-gui', const <String, Object?>{'gui': 'town:board', 'kind': 'menu'}),
      ],
      more: <String, Object?>{
        'gui/menus/town/board.json': const <String, Object?>{
          'components': <Object?>[
            <String, Object?>{
              'id': 'title',
              'offset': <double>[0, 0, 0],
              'data': <String, Object?>{
                'type': 'decoration',
                'icon': <String, Object?>{'type': 'text', 'text': 'Hello'},
              },
            },
          ],
        },
      },
    );
    await tap('Run');
    expect(page.driver.widgets<WorldStageView>(), hasLength(1));
    await tap('Close');
    expect(page.driver.widgets<WorldStageView>(), isEmpty);
  });

  test('should let what only a server knows go either way', () async {
    const Map<String, JsonMap> asks = <String, JsonMap>{
      'can-afford': <String, Object?>{'money': 5},
      'commands-allowed': <String, Object?>{},
      'quest-status': <String, Object?>{'quest': 'town:herbs', 'status': 'active'},
    };
    await show(<Object?>[
      for (final MapEntry<String, JsonMap> each in asks.entries)
        <String, Object?>{
          'type': 'condition',
          'capability': 'animus:${each.key}',
          'arguments': each.value,
          'then': _act('say', <String, Object?>{'text': 'Yes to ${each.key}'}),
          'else': _act('say', <String, Object?>{'text': 'No to ${each.key}'}),
        },
    ]);
    await tap('Run');
    for (final MapEntry<String, String> each in const <String, String>{
      'can-afford': 'can pay 5 money',
      'commands-allowed': 'run commands',
      'quest-status': 'Herbs is active',
    }.entries) {
      final bool held = chat(RegExp('^Yes to ${each.key}')).exists;
      page.driver.flip(RegExp(each.value));
      await page.settle();
      chat(RegExp('^${held ? 'No' : 'Yes'} to ${each.key}')).mustExist();
      chat(RegExp('^${held ? 'Yes' : 'No'} to ${each.key}')).mustBeGone();
    }
  });

  test('should offer a new roll where something is random', () async {
    await show(<Object?>[
      <String, Object?>{
        ..._act('say', const <String, Object?>{'text': null}),
        'templates': <String, Object?>{'/text': 'Roll {{ random(1, 1000) }}'},
      },
    ]);
    await tap('Run');
    String line() => page.driver.role('list', 'Chat').text(RegExp(r'^Roll \d+$')).words;
    final String first = line();
    await tap('Again');
    expect(line(), first);
    await tap('New roll');
    expect(line(), isNot(first));
  });

  test('should show the player where a behavior of the server has no NPC', () async {
    await show(
      <Object?>[
        _act('title', const <String, Object?>{'title': 'Welcome'}),
      ],
      server: true,
      npcName: null,
      triggers: <Object?>[
        <String, Object?>{'id': 'join', 'event': 'player_join'},
      ],
    );
    expect(feet(), Vector3.zero);
    await tap('Run');
    page.driver.role('list', 'Chat').text('Title').mustExist();
  });
}
