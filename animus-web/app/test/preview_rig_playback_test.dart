import 'package:animus_editor/logic/motion/bone_transform.dart';
import 'package:animus_editor/logic/motion/rig_playback.dart';
import 'package:animus_editor/logic/motion/seat.dart';
import 'package:animus_editor/logic/rig_sampler.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Map<String, Clip> _clips(Object? json) => <String, Clip>{
  for (final MapEntry<String, Object?> clip in (json! as Map<String, Object?>).entries) clip.key: Clip.fromJson(clip.value! as Map<String, Object?>),
};

void _follow(RigPlayback playback, Map<String, Object?> order, int tick) {
  final int? layer = (order['layer'] as num?)?.toInt();
  if (order['play'] case final String animation) {
    playback.play(
      animation,
      tick,
      speed: (order['speed']! as num).toDouble(),
      loop: order['loop'] == null ? null : LoopMode.values.byName(order['loop']! as String),
      layer: layer!,
    );
  } else if (order['stop'] == true) {
    playback.stop(tick, layer: layer, fadeTicks: (order['fadeTicks']! as num).toInt());
  } else if (order['walking'] case final bool walking) {
    playback.moving(walking, tick);
  } else {
    final Map<String, Clip> clips = _clips(order['reload']);
    playback.clips((String id) => clips[id], tick);
  }
}

Map<String, Object?> _play(PreviewCase entry) {
  final Map<String, Clip> clips = _clips(entry.input['clips']);
  final List<double> seat = vector(entry.input['seat']);
  final RigPlayback playback = RigPlayback(
    Rig.fromJson(entry.input['rig']! as Map<String, Object?>),
    (String id) => clips[id],
    seat: Seat(seat[0], seat[1], seat[2]),
    scale: entry.number('scale'),
  );
  final int from = entry.integer('from');
  final List<Object?> happened = <Object?>[];
  for (int tick = from; tick <= entry.integer('until'); tick += entry.integer('every')) {
    for (final Object? order in entry.input['orders']! as List<Object?>) {
      if ((order! as Map<String, Object?>)['tick'] == tick) _follow(playback, order as Map<String, Object?>, tick);
    }
    final List<FiredClipEvent> fired = playback.events(tick);
    final List<FinishedClip> finished = playback.drainFinished(tick);
    final RigFrame? frame = playback.plan(tick, entry.number('yaw') + entry.number('turn') * (tick - from), sampleTicks: entry.integer('sampleTicks'));
    if (fired.isEmpty && finished.isEmpty && frame == null) continue;
    happened.add(<String, Object?>{
      'tick': tick,
      if (fired.isNotEmpty)
        'fired': <Object?>[
          for (final FiredClipEvent event in fired)
            <String, Object?>{
              'animation': event.animation,
              'layer': event.layer,
              'tick': event.event.tick,
              'capability': event.event.capability,
              'arguments': event.event.arguments,
            },
        ],
      if (finished.isNotEmpty)
        'finished': <Object?>[
          for (final FinishedClip clip in finished) <String, Object?>{'animation': clip.animation, 'layer': clip.layer},
        ],
      if (frame != null)
        'frame': <String, Object?>{
          'start': frame.start,
          'ticks': frame.ticks,
          'durations': frame.durations,
          'revisions': frame.revisions,
          'at': <Object?>[for (final BoneTransform target in frame.targets) target.matrix.m],
        },
    });
  }
  return <String, Object?>{'happened': happened, 'status': _status(playback)};
}

String _status(RigPlayback playback) => <String>[
  'rig=${playback.rig.id}',
  for (int layer = 0; layer < rigLayers; layer++)
    if (playback.playing(layer) case final ({String animation, bool ambient, bool fading}) playing)
      'layer$layer=${playing.animation}${playing.ambient ? ' (ambient)' : ''}${playing.fading ? ' fading' : ''}',
].join('; ');

Map<String, Object?> _transform(PreviewCase entry) {
  final BoneTransform sent = BoneTransform.of(
    Affine(<double>[for (final Object? value in entry.input['matrix']! as List<Object?>) (value! as num).toDouble()]),
  );
  return <String, Object?>{'translation': sent.translation, 'left': sent.left, 'scale': sent.scale, 'right': sent.right};
}

void main() {
  test('should play a rig as the plugin does', () {
    comparePreview('rig-playback', (PreviewCase entry) => entry.input['do'] == 'transform' ? _transform(entry) : _play(entry));
  });
}
