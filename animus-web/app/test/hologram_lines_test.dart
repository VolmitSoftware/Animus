import 'package:animus_editor/logic/gui/hologram_lines.dart';
import 'package:test/test.dart';

void main() {
  test('should show a coordinate rounded to two places and keep whole numbers whole', () {
    expect(shownCoordinate(-22.411723669167085), -22.41);
    expect(shownCoordinate(64), 64);
    expect(shownCoordinate(0.005), 0.01);
    expect(shownCoordinate(null), isNull);
  });
}
