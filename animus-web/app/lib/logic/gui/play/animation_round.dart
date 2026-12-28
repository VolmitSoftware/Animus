import 'dart:math' as math;

import '../gui_json.dart';
import '../text_animation.dart';

/// One round of a text animation on a clock of ticks.
final class AnimationRound {
  AnimationRound(this.id, this.json, {this._seed = 1});

  final String id;
  final JsonMap json;
  final int _seed;

  /// The order of `random` never comes around, so a round is a stretch of it.
  static const int _randomRounds = 4;

  int get frames => asList(json['frames']).length;

  bool get rolls => json['mode'] == 'random';

  /// How long a frame stays in milliseconds, as the server reads it.
  int get interval => switch (json['frameIntervalMs']) {
    final num every when every >= 1 => every.toInt(),
    _ => 1000,
  };

  /// How many frames show in a round, one after the other.
  int get steps => frames < 2
      ? frames
      : switch (json['mode']) {
          'ascend_descend' => frames * 2,
          'random' => frames * _randomRounds,
          _ => frames,
        };

  /// In ticks. 0 when nothing ever changes.
  double get length => frames < 2 ? 0 : startOf(steps);

  double startOf(int step) => step * interval / 50;

  int stepAt(double tick) => math.max(0, math.min(steps - 1, (tick * 50 / interval + 1e-6).floor()));

  /// The frame that shows at [tick].
  int frameAt(double tick) => textAnimationFrameIndex(id, json, ((rolls ? (_seed - 1) * steps : 0) + stepAt(tick)) * interval);
}
