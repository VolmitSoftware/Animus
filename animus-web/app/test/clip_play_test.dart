import 'package:animus_editor/logic/rig_sampler.dart' hide Vector3;
import 'package:animus_editor/mc/rig/clip_show.dart';
import 'package:animus_editor/parts/stage/clip_play.dart';
import 'package:animus_editor/parts/stage/playback.dart';
import 'package:arcane_ui/arcane_ui.dart' show PageWindow, VoidCallback;
import 'package:block_stage/block_stage.dart' show StageThing, Vector3;
import 'package:test/test.dart';

import 'fixtures.dart';

final Rig golem = Rig.fromJson(readFixture('animation/rigs/golem.json')! as Map<String, Object?>);
final Clip walk = Clip.fromJson(readFixture('animation/clips/golem-walk.json')! as Map<String, Object?>);

/// A window whose frames come when the test says so.
final class _Frames implements PageWindow {
  final List<void Function(Duration now)> _due = <void Function(Duration now)>[];
  int _micros = 0;

  @override
  VoidCallback everyFrame(void Function(Duration now) paint) {
    _due.add(paint);
    paint(Duration(microseconds: _micros));
    return () => _due.remove(paint);
  }

  void pass(double ticks) {
    _micros += (ticks * 50000).round();
    for (final void Function(Duration now) each in _due.toList()) {
      each(Duration(microseconds: _micros));
    }
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<double> head(Map<String, BonePose> poses) => poses['head']!.visual!.m;

void main() {
  test('should stand where the file has it and play as a player sees it', () {
    final _Frames window = _Frames();
    final Playback player = Playback(length: walk.durationTicks, loops: true);
    final ClipPlay play = ClipPlay(player);
    player.seek(7.5);
    expect(head(play.poses(golem, walk)), head(sampleRig(golem, <Layer>[Layer(walk)], 0, 7.5)));
    player.play(window);
    window.pass(1);
    expect(player.tick, closeTo(8.5, 1e-9));
    expect(head(play.poses(golem, walk)), head(ClipShow(golem, walk).at(8.5)));
    player.pause();
    expect(head(play.poses(golem, walk)), head(sampleRig(golem, <Layer>[Layer(walk)], 0, 8.5)));
    player.dispose();
  });

  test('should take the idle clip over from the one that ended', () {
    final _Frames window = _Frames();
    final Playback player = Playback(length: walk.durationTicks, loops: true);
    final ClipPlay play = ClipPlay(player);
    const Clip bow = Clip('town:golem/bow', 10, LoopMode.once, <Track>[
      Track('head', TrackTarget.rotation, Blend.replace, <Keyframe>[
        Keyframe(0, <double>[0, 0, 0], null, Easing.linear),
        Keyframe(10, <double>[80, 0, 0], null, Easing.linear),
      ]),
    ], rig: 'town:golem');
    player.play(window);
    final ClipShow ends = ClipShow(golem, bow, idle: walk);
    expect(head(play.poses(golem, walk, before: bow)), head(ends.after(0)));
    window.pass(1);
    expect(head(play.poses(golem, walk, before: bow)), head(ends.after(1)));
    window.pass(19.5);
    expect(head(play.poses(golem, walk, before: bow)), head(ClipShow(golem, walk).at(.5)));
    player.dispose();
  });

  test('should leave what the events make at the body for a while', () {
    final _Frames window = _Frames();
    final Playback player = Playback(length: 20, loops: true);
    final ClipPlay play = ClipPlay(player);
    const Clip told = Clip('town:golem/told', 20, LoopMode.loop, <Track>[], rig: 'town:golem', events: <ClipEvent>[
      ClipEvent(4, 'animus:spawn-particle', <String, Object?>{'particle': 'minecraft:flame', 'count': 3}),
      ClipEvent(9, 'animus:play-sound', <String, Object?>{'sound': 'minecraft:entity.iron_golem.step'}),
    ]);
    List<StageThing> at(double now) {
      play.poses(golem, told);
      play.pass(now, feet: const Vector3(1, 0, 0), tall: 1.8);
      return play.left(now);
    }

    player.play(window);
    expect(at(100), isEmpty);
    window.pass(5);
    expect(at(105).map((StageThing each) => each.key), <String>['events/0']);
    window.pass(5);
    expect(at(110), hasLength(2));
    window.pass(8);
    expect(at(131), hasLength(1), reason: 'the note has gone');
    player.pause();
    expect(at(131), hasLength(1));
    expect(at(240), isEmpty);
    player.dispose();
  });
}
