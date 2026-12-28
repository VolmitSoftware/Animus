import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart' show Figure, FigurePart, ScreenPoint, Vector3;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

void main() {
  final DrawnStages drawn = DrawnStages();
  late TestPage page;

  setUp(() async {
    page = await TestPage.open(address: '/', slots: drawn.slots);
    await drawn.measure(page, 'Innkeeper');
  });
  tearDown(() => page.close());

  /// Where the head points, as a step along its front.
  Vector3 front(StageController stage) {
    final Figure figure = stage.frame.stage['npc']! as Figure;
    final FigurePart head = figure.parts.firstWhere((FigurePart part) => part.name == 'head');
    return head.matrix.apply(const Vector3(0, 0, -1)) - head.matrix.apply(Vector3.zero);
  }

  /// Runs the clock of the stage as pictures would.
  void run(StageController stage, double from, double to) {
    for (double at = from; at <= to; at++) {
      stage.clock.seek(at);
      stage.frame;
    }
  }

  test('should look at the pointer, and open the character when it is pressed', () async {
    final StageView view = drawn.view('Innkeeper');
    final StageController stage = view.controller;
    stage.clock.plays = false;
    final ScreenPoint at = stage.locate(const Vector3(0.5, 1, 0.5))!;
    page.driver.run(() => expect(view.onPoint!(StagePoint(at.x, at.y)), isTrue));
    page.driver.run(() => expect(view.onPoint!(const StagePoint(5, 200)), isFalse));
    run(stage, 1, 60);
    final double left = front(stage).x;
    page.driver.run(() => view.onPoint!(const StagePoint(795, 200)));
    run(stage, 61, 120);
    expect((front(stage).x - left).abs(), greaterThan(0.5), reason: 'the head follows to the other side');

    page.driver.run(() => view.onPick!(const StagePoint(5, 200)));
    await page.settle();
    expect(page.address, '/');
    page.driver.run(() => view.onPick!(StagePoint(at.x, at.y)));
    await page.settle(const Duration(seconds: 1));
    expect(page.address, contains('/npc/examples%2Finnkeeper'));
    page.driver.mustBeSound();
  });
}
