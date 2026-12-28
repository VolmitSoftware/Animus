import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/mc/gui/screen/chest_screen.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/mc/gui/screen/window_place.dart';
import 'package:animus_editor/parts/gui/screen_controller.dart';
import 'package:animus_editor/services/screen_pack.dart';
import 'package:test/test.dart';

import '../support/memory_host.dart';

void main() {
  test('should say whose letters lie under the words beside the pointer', () {
    final ChestLayout layout = layoutChest(<String, Object?>{
      'resolution': '9x3',
      'slots': <String, Object?>{
        '0': <String, Object?>{
          'type': 'decoration',
          'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:stone', 'name': 'A long name of a stone'},
        },
      },
    });
    int told = 0;
    final ScreenController screen = ScreenController(ScreenPack.of(MemoryHost()))
      ..draw = ((ScreenSheet sheet) => chestScreen(sheet, layout))
      ..onCover = (() => told++)
      ..place = const WindowPlace(left: 0, top: 0, scale: 1, boxWidth: 400, boxHeight: 300);
    screen.sheet();
    expect(screen.covered, isEmpty);
    screen
      ..point((16, 26))
      ..sheet()
      ..sheet();
    expect(screen.covered, containsAll(<int>[2, 3, 4]));
    expect(screen.covered, isNot(contains(0)));
    expect(told, 1);
    screen
      ..point(null)
      ..sheet();
    expect(screen.covered, isEmpty);
  });
}
