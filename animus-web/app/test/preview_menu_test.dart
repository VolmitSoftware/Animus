import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:animus_editor/logic/gui/menu_layout.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:test/test.dart';

import 'support/holo_json.dart';
import 'support/preview.dart';

void main() {
  test('should lay out a holographic menu, its hover, pages and sliders as the plugin does', () {
    comparePreview('menu', (PreviewCase entry) {
      if (entry.input['do'] == 'slide') {
        final String click = entry.input['click']! as String;
        return menuSlid(asMap(entry.input['slider']), asString(entry.input['value']), right: click.contains('right'), shift: click.startsWith('shift'));
      }
      final GuiValues values = caseValues(entry);
      final Place feet = entry.place('at');
      final MenuLayout menu = MenuLayout(asMap(entry.input['document']), feet: feet, yaw: entry.number('yaw'))..read(values);
      MenuPart? aimed;
      for (final JsonMap step in asList(entry.input['steps']).map(asMap)) {
        switch (step['do']) {
          case 'read':
            menu.read(values);
          case 'page':
            menu.turnPage(step['target']! as String);
          case 'turn':
            menu.turn(menu.parts.singleWhere((MenuPart part) => part.key == step['key']), step['on']! as bool);
          default:
            for (int tick = 0; tick < asInt(step['ticks'])!; tick++) {
              aimed = menu.aim(feet + Place(0, entry.number('eyes'), 0), lookAlong(asDouble(step['yaw'])!, asDouble(step['pitch'])!));
              menu.hover(aimed);
            }
        }
      }
      return <String, Object?>{'aimed': aimed?.key, 'page': menu.page, 'origin': placeJson(menu.origin), 'pieces': piecesJson(menu.pieces())};
    });
  });
}
