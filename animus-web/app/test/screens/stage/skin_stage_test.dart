import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/host/slots.dart' show StagePoint;
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart' show Figure, FigurePart, Matrix4, ScreenPoint, Vector3;
import 'package:test/test.dart';

import '../../support/memory_host.dart';
import '../../support/page.dart';
import 'stage_page.dart';

const String _id = 'dc33741fb113d5f1f3876ba48fb235adefc63628862c1e659f4061d8c7c18717', _name = 'The skin on a figure';

void main() {
  late DrawnStages drawn;
  setUp(() => drawn = DrawnStages());

  Future<TestPage> open({required bool picture, bool cape = false}) async => TestPage.open(
        files: <String, Uint8List>{
          ...filesOf(<String, Object?>{
            'skins/$_id.json': <String, Object?>{
              'schemaVersion': 1,
              'textureRaw': base64.encode(utf8.encode(jsonEncode(<String, Object?>{
                'textures': <String, Object?>{
                  'SKIN': <String, Object?>{'url': 'http://textures.minecraft.net/texture/never'},
                  if (cape) 'CAPE': <String, Object?>{'url': 'http://textures.minecraft.net/texture/cape'},
                },
              }))),
              'signature': 'x',
            },
          }),
          if (picture) 'skins/$_id.png': await MemoryHost().encodeImage(Pixels(64, 64, Uint8List(64 * 64 * 4))),
        },
        at: '/skin/$_id',
        slots: drawn.slots,
      );

  StageController stage() => drawn.stage(_name);
  Figure figure() {
    stage().moment!(stage().clock.ticks);
    return stage().stage['skin']! as Figure;
  }

  Set<String> parts() => <String>{for (final FigurePart each in figure().parts) each.name.split('/').last};
  Matrix4 leg() => figure().parts.firstWhere((FigurePart each) => each.name.contains('right_leg')).matrix;

  test('Layers takes the outer layer away and brings it back', () async {
    final TestPage page = await open(picture: true);
    final int all = parts().length;
    await page.press('Layers');
    expect(parts().length, lessThan(all));
    await page.press('Layers');
    expect(parts().length, all);
    page.driver.mustBeSound();
    await page.close();
  });

  test('A press walks, and Play does so until it is paused', () async {
    final TestPage page = await open(picture: true);
    await drawn.measure(page, _name);
    final Matrix4 rest = leg();
    final ScreenPoint middle = stage().locate(const Vector3(0, 0.9, 0))!;
    expect(drawn.view(_name).onPoint!(StagePoint(middle.x, middle.y)), isTrue);
    expect(drawn.view(_name).onPoint!(const StagePoint(1, 1)), isFalse);
    page.driver.run(() => drawn.view(_name).onPick!(StagePoint(middle.x, middle.y)));
    page.driver.pump(const Duration(milliseconds: 500));
    page.driver.button('Pause').mustExist();
    const Vector3 down = Vector3(0, -1, 0);
    double swung() => (leg().apply(down) - leg().translation - (rest.apply(down) - rest.translation)).length;
    expect(swung(), greaterThan(0.001));
    page.driver.pump(const Duration(seconds: 4));
    page.driver.button('Play').mustExist();
    expect(swung(), closeTo(0, 1e-9), reason: 'it stands again');
    await page.press('Play');
    page.driver.pump(const Duration(seconds: 6));
    page.driver.button('Pause').mustExist();
    await page.close();
  });

  test('Its arms and legs stay in a narrow picture while it walks', () async {
    final TestPage page = await open(picture: true);
    await drawn.measure(page, _name, width: 330, height: 720);
    await page.press('Play');
    for (int step = 0; step < 12; step++) {
      page.driver.pump(const Duration(milliseconds: 100));
      for (final Vector3 corner in stage().corners(<Figure>[figure()], yaw: 0)) {
        expect(stage().locate(corner)!.x, inInclusiveRange(0, 330));
      }
    }
    await page.close();
  });

  test('A body without a picture stands there until the skin has come', () async {
    final TestPage page = await open(picture: false);
    final Set<String> pictures = <String>{for (final FigurePart each in figure().parts) each.texture};
    expect(pictures, hasLength(1));
    await page.close();
  });
}
