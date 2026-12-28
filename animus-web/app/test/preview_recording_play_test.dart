import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/recording/recording_edit.dart' show recordingMaximumSpeed, recordingMinimumSpeed;
import 'package:animus_editor/logic/recording/recording_model.dart';
import 'package:animus_editor/logic/recording/recording_play.dart';
import 'package:animus_editor/mc/npc/npc_look.dart' show NpcPose;
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _now(RecordingPlayback playback, List<RecordingEvent> due) {
  final RecordingPose pose = playback.pose;
  return <String, Object?>{
    'at': playback.cursor,
    if (playback.backward) 'back': true,
    'pose': <num>[pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.flags],
    if (due.isNotEmpty)
      'due': <Object?>[
        for (final RecordingEvent event in due)
          <String, Object?>{
            'tick': event.tick,
            'type': event.type,
            if (event.type == 'equipment') ...<String, Object?>{'slot': event.slot, 'item': event.item},
            if (event.type == 'use') 'block': event.block,
          },
      ],
    if (playback.finished) 'finished': true,
  };
}

Object? _play(PreviewCase entry) {
  final Recording recording = Recording.parse(entry.input['recording'])!;
  RecordingPlayback playback = RecordingPlayback(
    recording,
    mode: RecordingMode.values.byName(entry.input['mode']! as String),
    start: entry.integer('start'),
    end: entry.input['end'] == null ? null : entry.integer('end'),
  );
  final List<Object?> ticks = <Object?>[_now(playback, const <RecordingEvent>[])];
  for (final Object? raw in entry.input['orders']! as List<Object?>) {
    final Map<String, Object?> order = raw! as Map<String, Object?>;
    if (order['skip'] case final num ticks) playback.skip(ticks.toInt());
    if (order['resume'] == true) playback = playback.resumed();
    for (int tick = 0; tick < (order['advance'] as num? ?? 0); tick++) {
      playback.advance();
      ticks.add(_now(playback, playback.due()));
    }
  }
  return ticks;
}

Object? _look(PreviewCase entry) {
  final ({NpcPose pose, bool sneaking, bool sprinting, bool gliding}) look = recordingLook(
    entry.integer('flags'),
    NpcPose.values.byName(entry.input['declared']! as String),
    player: entry.flag('player'),
  );
  return <String, Object?>{'pose': look.pose.name, 'sneaking': look.sneaking, 'sprinting': look.sprinting, 'gliding': look.gliding};
}

void main() {
  test('should play a recording as the plugin does', () {
    comparePreview(
      'recording-play',
      (PreviewCase entry) => switch (entry.input['do']) {
        'play' => _play(entry),
        'look' => _look(entry),
        'mode' => RecordingMode.of(entry.input['asked'], entry.input['own']).name,
        _ => <String, Object?>{
          'eventsPerTick': recordingEventsPerTick,
          'slowest': recordingMinimumSpeed,
          'fastest': recordingMaximumSpeed,
          'walkIn': recordingWalkSpeed,
          'arrived': recordingArrived,
          'longestStep': recordingLongestStep,
          'catchUpTicks': recordingCatchUpTicks,
          'flags': <String, Object?>{for (final (int bit, String name) in recordingFlags) name: bit},
        },
      },
    );
  });

  group('RecordingShow', () {
    final JsonMap json = previewCases('recording-play').first.input['recording']! as JsonMap;
    Recording at(double speed) => Recording.parse(<String, Object?>{...json, 'speed': speed})!;
    final Recording recording = at(1);

    test('should dress the body and give the items back on the way back', () {
      final RecordingShow show = RecordingShow(recording, mode: RecordingMode.pingpong);
      expect(show.at(0).equipment, isEmpty);
      expect(show.at(1).equipment['main_hand']!['id'], 'minecraft:iron_sword');
      expect(show.at(5).equipment, <String, Object?>{
        'main_hand': null,
        'off_hand': <String, Object?>{'id': 'minecraft:shield'},
      });
      expect(show.at(8).equipment['off_hand'], isNull);
      expect(show.at(12).equipment['off_hand'], <String, Object?>{
        'id': 'minecraft:shield',
      }, reason: 'the shield is not taken off again: nothing was recorded before it');
      expect(show.at(14).equipment['main_hand']!['id'], 'minecraft:iron_sword');
      expect(show.at(5).equipment['main_hand'], isNull);
    });

    test('should swing for six ticks', () {
      final RecordingShow show = RecordingShow(recording);
      expect(show.at(2).swungAt, 2);
      expect(show.swingAt(5)!.share, .5);
      expect(show.swingAt(7.99)!.share, closeTo(.998, .001));
      expect(show.swingAt(8.5)!.share, closeTo(.5 / 6, 1e-9));
    });

    test('should glide between ticks and jump to the start', () {
      final RecordingShow show = RecordingShow(recording);
      expect(show.poseAt(1.5).x, (show.at(1).pose.x + show.at(2).pose.x) / 2);
      expect(show.at(8).cursor, 8);
      expect(show.at(9).cursor, 0);
      expect(show.poseAt(8.5).x, show.at(8).pose.x);
    });

    test('should show the same after a jump back', () {
      final RecordingShow show = RecordingShow(at(1.25), mode: RecordingMode.pingpong);
      final List<int> once = <int>[for (int tick = 0; tick < 200; tick++) show.at(tick).cursor];
      expect(<int>[for (int tick = 199; tick >= 0; tick--) show.at(tick).cursor], once.reversed);
    });
  });
}
