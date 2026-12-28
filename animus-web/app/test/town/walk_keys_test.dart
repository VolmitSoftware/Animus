import 'package:animus_editor/parts/stage/walk_keys.dart';
import 'package:block_stage/block_stage.dart' show WalkInput;
import 'package:test/test.dart';

void main() {
  (double, double, bool, bool, bool) of(WalkInput now) => (now.forward, now.left, now.jump, now.sneak, now.sprint);

  test('should walk while its keys are held', () {
    final WalkKeys keys = WalkKeys();
    expect(keys.down('KeyW', 0), isTrue);
    keys.down('ArrowLeft', 10);
    expect(of(keys.input), (1.0, 1.0, false, false, false));
    keys.up('KeyW');
    keys.down('KeyD', 20);
    expect(of(keys.input), (0.0, 0.0, false, false, false), reason: 'left and right are nowhere');
    keys
      ..up('ArrowLeft')
      ..up('KeyD')
      ..down('Space', 30)
      ..down('ShiftRight', 40);
    expect(of(keys.input), (0.0, 0.0, true, true, false));
    expect(keys.down('KeyQ', 50), isFalse);
    keys.clear();
    expect(of(keys.input), of(WalkInput.none));
  });

  test('should sprint after two quick presses forward, until it is let go', () {
    final WalkKeys keys = WalkKeys()
      ..down('KeyW', 0)
      ..down('KeyW', 100);
    expect(keys.input.sprint, isFalse, reason: 'a held key repeats');
    keys
      ..up('KeyW')
      ..down('KeyW', 280);
    expect(keys.input.sprint, isTrue);
    keys.up('KeyW');
    expect(keys.input.sprint, isFalse);
    keys.down('KeyW', 900);
    expect(keys.input.sprint, isFalse);
  });

  test('should walk where a thumb has moved to', () {
    final WalkKeys keys = WalkKeys()..stick(0, -WalkKeys.reach * 2);
    expect(of(keys.input), (1.0, 0.0, false, false, false));
    keys.stick(WalkKeys.reach / 2, WalkKeys.reach / 2);
    expect(keys.input.forward, closeTo(-.5, 1e-9));
    expect(keys.input.left, closeTo(-.5, 1e-9));
    keys.stick(2, -2);
    expect(keys.input.idle, isTrue, reason: 'a thumb never rests quite still');
    keys
      ..stick(0, -40)
      ..stick(null, null);
    expect(keys.input.idle, isTrue);
  });
}
