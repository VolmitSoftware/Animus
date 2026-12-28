import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/play/animation_round.dart';
import 'package:test/test.dart';

JsonMap _json(String mode, {int every = 100, int frames = 3}) => <String, Object?>{
  'mode': mode,
  'frameIntervalMs': every,
  'frames': <Object?>[for (int i = 0; i < frames; i++) 'f$i'],
};

List<int> _shown(AnimationRound round) => <int>[for (int i = 0; i < round.steps; i++) round.frameAt(round.startOf(i))];

void main() {
  test('should show each frame once in a round, in the order of the document', () {
    final AnimationRound up = AnimationRound('t:a', _json('ascend')), down = AnimationRound('t:a', _json('descend'));
    expect(up.length, 6, reason: 'three frames of two ticks');
    expect(_shown(up), <int>[0, 1, 2]);
    expect(_shown(down), <int>[2, 1, 0]);
  });

  test('should go there and back in one round', () => expect(_shown(AnimationRound('t:a', _json('ascend_descend'))), <int>[0, 1, 2, 2, 1, 0]));

  test('should roll other frames with another seed, and the same with the same', () {
    List<int> rolled(int seed) => _shown(AnimationRound('t:a', _json('random', frames: 8), seed: seed));
    expect(rolled(1), rolled(1));
    expect(rolled(1), isNot(rolled(2)));
    expect(rolled(1), hasLength(32));
  });

  test('should change frames between two ticks when the interval does', () {
    final AnimationRound round = AnimationRound('t:a', _json('ascend', every: 75));
    expect(round.length, closeTo(4.5, 1e-9));
    expect(round.frameAt(1.4), 0);
    expect(round.frameAt(1.5), 1);
    expect(_shown(round), <int>[0, 1, 2], reason: 'the start of a frame belongs to it');
    expect(round.frameAt(4.5), 2, reason: 'the end of the round is still its last frame');
  });

  test('should rest when there is nothing to change to', () {
    expect(AnimationRound('t:a', _json('ascend', frames: 1)).length, 0);
    expect(AnimationRound('t:a', const <String, Object?>{}).length, 0);
    expect(AnimationRound('t:a', const <String, Object?>{}).frameAt(3), 0);
  });
}
