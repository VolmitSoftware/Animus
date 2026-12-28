import 'package:animus_editor/mc/scene/subject_points.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/pictures.dart';

void main() {
  final Eye eye = OrbitRig(yaw: 160, pitch: 8, distance: 4).eye;

  /// What the package draws of [thing] and what the view holds of it.
  void expectHeld(StageThing thing) {
    final Stage stage = Stage()..put(thing);
    final StageFrame frame = StageFrame.of(stage, eye: eye, time: 0, width: 800, height: 600);
    final List<ScreenPoint> drawn = frame.find(thing.key)!.corners!;
    final List<ScreenPoint> held = <ScreenPoint>[
      for (final Vector3 point in pointsOf(thing, font: stage.font, yaw: 160, pitch: 8)) frame.locate(point)!,
    ];
    for (final ScreenPoint corner in drawn) {
      expect(held.any((ScreenPoint each) => (each.x - corner.x).abs() < 0.5 && (each.y - corner.y).abs() < 0.5), isTrue, reason: '${corner.x} ${corner.y} among ${held.map((ScreenPoint p) => (p.x, p.y))}');
    }
  }

  const List<List<TextRun>> rows = <List<TextRun>>[
    <TextRun>[TextRun('Baker')],
    <TextRun>[TextRun('of the town')],
  ];

  test('should hold a display to the corners of its plate', () {
    for (final Billboard billboard in Billboard.values) {
      expectHeld(WorldText('text', place: Vector3.zero, rows: rows, billboard: billboard, yaw: -20));
    }
  });

  test('should hold a name tag, which hangs below its place', () {
    expectHeld(const WorldText.nameTag('name', place: Vector3(0, 1, 0), rows: rows));
  });

  test('should hold every part of a turned figure and the edge of its shadow', () {
    final Matrix4 place = Matrix4.translation(const Vector3(1, 0, 2)) * Matrix4.rotationY(30);
    final Mesh mesh = figureOf(still(body('minecraft:pig'))).parts.first.mesh;
    final Figure figure = Figure('body', place: place, shadow: 0.5, parts: <FigurePart>[FigurePart('box', mesh: mesh, texture: 'none', matrix: Matrix4.translation(const Vector3(0, 1, 0)))]);
    final List<Vector3> held = pointsOf(figure, font: Stage().font, yaw: 160, pitch: 8).toList();
    final Bounds3 bounds = Bounds3.around(held), drawn = (place * Matrix4.translation(const Vector3(0, 1, 0))).applyBounds(mesh.bounds).union(Bounds3.around(const <Vector3>[Vector3(0.5, 0, 2), Vector3(1.5, 0, 2), Vector3(1, 0, 1.5), Vector3(1, 0, 2.5)]));
    expect((bounds.min - drawn.min).length, lessThan(1e-9));
    expect((bounds.max - drawn.max).length, lessThan(1e-9));
  });
}
