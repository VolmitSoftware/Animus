import 'dart:math' as math;

import 'package:animus_editor/logic/motion/bone_transform.dart';
import 'package:animus_editor/logic/motion/rig_playback.dart';
import 'package:animus_editor/logic/motion/rig_show.dart';
import 'package:animus_editor/logic/rig_sampler.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

final Rig golem = Rig.fromJson(readFixture('animation/rigs/golem.json')! as Map<String, Object?>);

Clip _golden(String name) => Clip.fromJson(readFixture('animation/clips/golem-$name.json')! as Map<String, Object?>);

final Map<String, Clip> clips = <String, Clip>{
  for (final String name in <String>['walk', 'wave', 'bow']) 'town:golem/$name': _golden(name),
  'town:golem/idle': const Clip('town:golem/idle', 40, LoopMode.loop, <Track>[], rig: 'town:golem'),
  'town:golem/swell': const Clip('town:golem/swell', 12, LoopMode.loop, <Track>[
    Track('torso', TrackTarget.scale, Blend.replace, <Keyframe>[
      Keyframe(0, <double>[1, 1, 1], null, Easing.linear),
      Keyframe(6, <double>[.8, 1.4, 1], null, Easing.linear),
      Keyframe(12, <double>[1, 1, 1], null, Easing.linear),
    ]),
    Track('torso', TrackTarget.rotation, Blend.replace, <Keyframe>[
      Keyframe(0, <double>[0, 0, 0], null, Easing.linear),
      Keyframe(12, <double>[0, 40, 0], null, Easing.linear),
    ]),
  ], rig: 'town:golem'),
};

double _off(Affine a, Affine b) {
  double most = 0;
  for (int at = 0; at < 12; at++) {
    most = math.max(most, (a.m[at] - b.m[at]).abs());
  }
  return most;
}

void main() {
  test('should keep each bone near its clip between two frames', () {
    // The wave jumps and hides its head, which no frame follows.
    for (final String id in clips.keys.where((String id) => !id.endsWith('wave'))) {
      for (final double yaw in <double>[0, 37, 90]) {
        final RigShow show = RigShow(
          golem,
          (String id) => clips[id],
          yaw: (int tick) => yaw,
          orders: <RigOrder>[(tick: 0, give: (RigPlayback playback) => playback.play(id, 0, loop: LoopMode.pingpong))],
        );
        double worst = 0;
        for (double tick = 1; tick < 200; tick += .25) {
          final Map<String, BonePose> shown = show.posesAt(tick);
          final Map<String, BonePose> exact = sampleRig(golem, <Layer>[Layer(clips[id]!, loop: LoopMode.pingpong)], yaw, tick);
          for (final String bone in shown.keys) {
            if (shown[bone]!.visual case final Affine visual) worst = math.max(worst, _off(visual, exact[bone]!.visual!));
          }
        }
        expect(worst, lessThan(.08), reason: '$id at yaw $yaw');
      }
    }
  });

  test('should show the same tick again after a jump back', () {
    final RigShow show = RigShow(golem, (String id) => clips[id], walking: (int tick) => tick > 90 && tick < 150, yaw: (int tick) => tick * 3);
    final Affine once = show.posesAt(130.5)['head']!.visual!;
    final RigTick told = show.tickAt(131);
    show.posesAt(260);
    show.posesAt(12);
    expect(_off(show.posesAt(130.5)['head']!.visual!, once), 0);
    expect(show.tickAt(131).layers.single.clip.id, told.layers.single.clip.id);
    expect(show.tickAt(20).layers.single.clip.id, 'town:golem/idle');
  });

  test('should turn a bone of equal scales the short way', () {
    for (final double size in <double>[1, .8, 3]) {
      for (double start = 0; start < 360; start += 2) {
        Affine at(double degrees) => Affine.euler(<double>[start * .2 + degrees * .3, start + degrees, 10]) * Affine.scale(<double>[size, size, size]);
        final BoneTransform from = BoneTransform.of(at(0));
        expect(_off(from.toward(BoneTransform.of(at(6)).alongside(from), .5).matrix, at(3)), lessThan(.01), reason: '$size at $start degrees');
      }
    }
  });

  test('should stretch a bone without turning it over', () {
    for (final double yaw in <double>[0, 30, 200]) {
      final Affine turn = Affine.euler(<double>[0, yaw, 0]);
      for (final List<double> scale in <List<double>>[
        <double>[1, 1.4, 1],
        <double>[.8, 1.4, .8],
        <double>[1.2, .7, 1.2],
        <double>[1, 1, 1.3],
        <double>[.9, 1.4, 1],
        <double>[-1, 1, 1],
      ]) {
        final BoneTransform from = BoneTransform.of(turn), to = BoneTransform.of(turn * Affine.scale(scale)), kept = to.alongside(from);
        expect(_off(kept.matrix, to.matrix), lessThan(1e-6), reason: '$scale at $yaw');
        final Affine half = turn * Affine.scale(<double>[for (final double part in scale) (1 + part) / 2]);
        if (scale[0] > 0) expect(_off(from.toward(kept, .5).matrix, half), lessThan(1e-3), reason: '$scale at $yaw');
      }
    }
  });
}
