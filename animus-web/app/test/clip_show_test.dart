import 'dart:math' as math;

import 'package:animus_editor/logic/motion/rig_playback.dart';
import 'package:animus_editor/logic/motion/rig_show.dart';
import 'package:animus_editor/logic/rig_sampler.dart';
import 'package:animus_editor/mc/rig/clip_show.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

final Rig golem = Rig.fromJson(readFixture('animation/rigs/golem.json')! as Map<String, Object?>);
final Clip walk = Clip.fromJson(readFixture('animation/clips/golem-walk.json')! as Map<String, Object?>);
final Clip bow = Clip.fromJson(readFixture('animation/clips/golem-bow.json')! as Map<String, Object?>);

Clip nods(LoopMode loop, {double length = 20}) => Clip('town:golem/nod', length, loop, <Track>[
      Track('head', TrackTarget.rotation, Blend.replace, <Keyframe>[
        const Keyframe(0, <double>[0, 0, 0], null, Easing.linear),
        Keyframe(length / 2, const <double>[60, 0, 0], null, Easing.linear),
        Keyframe(length, const <double>[10, 0, 0], null, Easing.linear),
      ]),
    ], rig: 'town:golem');

/// How far the visuals of [a] are from those of [b].
double off(Map<String, BonePose> a, Map<String, BonePose> b) {
  double most = 0;
  for (final MapEntry<String, BonePose> each in a.entries) {
    if (each.value.visual case final Affine one) {
      for (int at = 0; at < 12; at++) {
        most = math.max(most, (one.m[at] - b[each.key]!.visual!.m[at]).abs());
      }
    }
  }
  return most;
}

Map<String, BonePose> exact(Clip clip, double tick, {double yaw = 0}) => sampleRig(golem, <Layer>[Layer(clip)], yaw, tick);

void main() {
  test('should run through the end of a loop without a jump', () {
    for (final Clip clip in <Clip>[walk, nods(LoopMode.loop, length: 6), nods(LoopMode.loop, length: 90)]) {
      final ClipShow show = ClipShow(golem, clip);
      expect(off(show.at(clip.durationTicks - 1e-6), show.at(0)), lessThan(1e-5), reason: '${clip.durationTicks}');
    }
  });

  test('should show the frames of the server and not the curve between them', () {
    final ClipShow show = ClipShow(golem, walk);
    double most = 0;
    // Over the last frame it goes to the start already.
    for (double tick = 0; tick <= walk.durationTicks - rigSampleTicks; tick += .25) {
      most = math.max(most, off(show.at(tick), exact(walk, tick)));
    }
    expect(most, inExclusiveRange(1e-4, .08));
  });

  test('should come back along the way it went', () {
    final Clip clip = nods(LoopMode.pingpong);
    final ClipShow show = ClipShow(golem, clip);
    for (double tick = 1; tick < 19; tick++) {
      expect(off(show.at(tick), exact(clip, tick)), lessThan(.08), reason: 'there at $tick');
      expect(off(show.at(tick, backwards: true), exact(clip, tick)), lessThan(.08), reason: 'back at $tick');
    }
    expect(off(show.at(20), show.at(20, backwards: true)), lessThan(1e-9));
  });

  test('should start and end a clip that plays once in the idle one', () {
    final Clip once = nods(LoopMode.once), idle = Clip('town:golem/idle', 40, LoopMode.loop, walk.tracks, rig: 'town:golem');
    final ClipShow show = ClipShow(golem, once, idle: idle);
    expect(off(show.at(2), exact(once, 2)), lessThan(.01));
    expect(off(show.at(20), exact(once, 20)), lessThan(.01));
    expect(off(show.after(0), show.at(20)), lessThan(1e-9));
    expect(off(show.after(6), exact(idle, 6)), lessThan(.08));
  });

  group('events', () {
    Clip told(LoopMode loop) => Clip('town:golem/told', 20, loop, const <Track>[], rig: 'town:golem', events: const <ClipEvent>[
          ClipEvent(0, 'start', <String, Object?>{}),
          ClipEvent(12, 'step', <String, Object?>{}),
        ]);
    List<String> run(LoopMode loop, List<ClipMoment> moments) {
      final ClipShow show = ClipShow(golem, told(loop));
      return <String>[
        for (int at = 1; at < moments.length; at++)
          for (final ClipEvent each in show.fires(moments[at - 1], moments[at], starts: at == 1)) '${each.capability} by ${moments[at].tick}',
      ];
    }

    ClipMoment on(double tick) => (tick: tick, backwards: false);
    ClipMoment back(double tick) => (tick: tick, backwards: true);

    test('should fire once in each round', () {
      expect(run(LoopMode.loop, <ClipMoment>[on(0), on(5), on(11.5), on(12.2), on(12.9), on(19.8), on(.4), on(12)]), <String>['start by 5.0', 'step by 12.2', 'start by 0.4', 'step by 12.0']);
      expect(run(LoopMode.once, <ClipMoment>[on(0), on(12), on(20)]), <String>['start by 12.0', 'step by 12.0']);
    });

    test('should fire on the way back as well', () {
      expect(run(LoopMode.pingpong, <ClipMoment>[on(3), on(13), on(19.9), back(19.5), back(11), back(.5), on(.5)]), <String>['step by 13.0', 'step by 11.0', 'start by 0.5']);
    });

    test('should fire what is under a playhead that starts', () {
      expect(run(LoopMode.loop, <ClipMoment>[on(12), on(12.5), on(13)]), <String>['step by 12.5']);
      expect(run(LoopMode.loop, <ClipMoment>[on(12.5), on(13)]), isEmpty);
    });
  });

  test('should turn with the body as the server turns it', () {
    for (final double yaw in <double>[0, 35, 200]) {
      final RigShow there = RigShow(golem, (String _) => walk, yaw: (int _) => yaw, orders: <RigOrder>[(tick: 2, give: (RigPlayback playback) => playback.play(walk.id, 2))]);
      final double lead = walk.durationTicks;
      for (double tick = 0; tick < lead; tick += 1.5) {
        expect(off(turnedPoses(ClipShow(golem, walk).at(tick), yaw), there.posesAt(2 + lead + tick)), lessThan(1e-3), reason: '$yaw at $tick');
      }
    }
  });
}
