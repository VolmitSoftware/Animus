import 'package:animus_editor/mc/scene/in_the_way.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

Bounds3 body(double x, double y, double z) => Bounds3(Vector3(x - 0.4, y, z - 0.4), Vector3(x + 0.4, y + 2, z + 0.4));

void main() {
  // Looking along +z at a body at the origin, from 8 blocks away. In that view
  // +x is to the left.
  final StageFrame view = StageFrame.empty(stage: Stage(), eye: const Eye(Vector3(0, 1, -8), yaw: 0, pitch: 0, fieldOfView: 40), time: 0, width: 400, height: 300);
  const Bounds3 subject = Bounds3(Vector3(-0.4, 0, -0.4), Vector3(0.4, 1.8, 0.4));

  Set<String> left(Map<String, Bounds3> bodies, {Bounds3? texts}) => inTheWay(view, subject: subject, texts: texts, bodies: bodies);

  test('a body between the eye and the subject is left out', () {
    expect(left(<String, Bounds3>{'front': body(0.3, 0, -3)}), <String>{'front'});
  });

  test('a body behind the subject or off to the side stays', () {
    expect(left(<String, Bounds3>{'behind': body(0, 0, 3), 'aside': body(5, 0, -3)}), isEmpty);
  });

  test('a body round the eye is left out, one behind it does not count', () {
    expect(left(<String, Bounds3>{'at': body(0, 0, -8), 'behind': body(0, 0, -10)}), <String>{'at'});
  });

  test('a body close to the eye is left out even clear of the subject', () {
    expect(left(<String, Bounds3>{'close': body(1.2, 0, -7)}), <String>{'close'});
  });

  test('a body whose head leaves the top of the view is left out', () {
    expect(left(<String, Bounds3>{'high': body(2, 5, 6), 'seen': body(2, 0, 6)}), <String>{'high'});
  });

  test('a nearer body cut by the side is left out, a farther one stays', () {
    expect(left(<String, Bounds3>{'near': body(2.4, 0, -3), 'far': body(6.8, 0, 6)}), <String>{'near'});
  });

  test('a body that shows through the texts of the subject is left out', () {
    const Bounds3 texts = Bounds3(Vector3(-0.9, 2, -0.05), Vector3(0.9, 2.6, 0.05));
    final Map<String, Bounds3> bodies = <String, Bounds3>{'texts': body(0.2, 1.5, 6), 'low': body(3.5, -1, 6)};
    expect(left(bodies, texts: texts), <String>{'texts'});
    expect(left(bodies), isEmpty);
  });

  test('a name that lies over the texts of the subject is left out, before or behind them', () {
    const Bounds3 texts = Bounds3(Vector3(-0.9, 2, -0.05), Vector3(0.9, 2.6, 0.05));
    WorldText name(double x, double y, double z) => WorldText('name', place: Vector3(x, y, z), rows: const <List<TextRun>>[<TextRun>[TextRun('Baker')]]);
    expect(overTexts(view, name(0.2, 2.1, 2), texts), isTrue);
    expect(overTexts(view, name(0.2, 1.9, -2), texts), isTrue);
    expect(overTexts(view, name(4, 2.1, 2), texts), isFalse);
    expect(overTexts(view, name(0.2, 0.5, 2), texts), isFalse);
  });
}
