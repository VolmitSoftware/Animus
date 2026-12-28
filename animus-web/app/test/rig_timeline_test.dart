import 'package:animus_editor/logic/rig_edit.dart';
import 'package:animus_editor/screens/rig/bone_rows.dart';
import 'package:animus_editor/screens/rig/timeline_scale.dart';
import 'package:test/test.dart';

void main() {
  JsonMap key(num tick, Object value) => <String, Object?>{'tick': tick, 'value': value};
  JsonMap bone(String id, [String? parent]) => <String, Object?>{'id': id, 'parent': ?parent};

  group('The ruler', () {
    test('has round steps, and at most ten of them', () {
      expect(rulerStep(8), 1);
      expect(rulerStep(20), 2);
      for (final double span in <double>[1, 7, 13, 40, 99, 240, 1200]) {
        expect(span / rulerStep(span), lessThanOrEqualTo(10), reason: '$span ticks');
        expect(span / rulerStep(span, most: 5), lessThanOrEqualTo(5), reason: '$span ticks');
      }
    });

    test('finds the tick under a pointer to a quarter, inside the animation', () {
      expect(tickAt(150, 100, 200, 20), 5);
      expect(tickAt(153, 100, 200, 20), 5.25);
      expect(tickAt(0, 100, 200, 20), 0);
      expect(tickAt(900, 100, 200, 20), 20);
    });
  });

  test('A bone is hidden from one keyframe to the next that shows it', () {
    expect(hiddenSpans(<JsonMap>[key(0, true), key(6, false)], 8), <(double, double)>[(6, 8)]);
    expect(hiddenSpans(<JsonMap>[key(2, false), key(4, true), key(6, false)], 8), <(double, double)>[(0, 4), (6, 8)]);
    expect(hiddenSpans(<JsonMap>[key(0, true)], 8), isEmpty);
  });

  group('The rows of the bones', () {
    final JsonMap rig = <String, Object?>{
      'bones': <Object?>[bone('root'), bone('torso', 'root'), bone('head', 'torso'), bone('arm', 'torso'), bone('lost', 'nobody')],
    };

    test('follow the tree, and show one whose parent is missing', () {
      expect(<(String, int, bool)>[for (final BoneRow each in boneRows(rig)) (each.id, each.depth, each.holds)], <(String, int, bool)>[('root', 0, true), ('torso', 1, true), ('head', 2, false), ('arm', 2, false), ('lost', 0, false)]);
    });

    test('leave out what hangs from a folded one', () {
      expect(<String>[for (final BoneRow each in boneRows(rig, folded: const <String>{'torso'})) each.id], <String>['root', 'torso', 'lost']);
    });
  });
}
