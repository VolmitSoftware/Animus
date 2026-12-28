import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:animus_editor/logic/gui/holo_piece.dart';
import 'package:animus_editor/logic/gui/hologram_layout.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:test/test.dart';

import 'support/holo_json.dart';
import 'support/preview.dart';

void main() {
  test('should lay out, turn and click a hologram as the plugin does', () {
    comparePreview('hologram', (PreviewCase entry) {
      if (entry.input['do'] == 'hit') {
        final JsonMap box = asMap(entry.input['box']);
        final HoloBox shown = HoloBox(placeOf(box['at'])!, asDouble(box['width'])!, asDouble(box['height'])!);
        return <String, Object?>{'hit': hologramHit(shown, entry.place('eye'), lookAlong(entry.number('yaw'), entry.number('pitch')))};
      }
      final JsonMap document = asMap(entry.input['document']);
      final GuiValues values = caseValues(entry);
      final String? page = asString(entry.input['page']);
      if (entry.input['do'] == 'turn') {
        return <String, Object?>{'page': hologramTurned(document, values, page: page, target: entry.input['target']! as String)};
      }
      final HologramShown shown = hologramShown(document, values, page: page);
      final ({Map<String, HoloPiece> pieces, int rows}) laid = hologramPieces(document, shown, values, at: placeOf(asMap(document['anchor'])['position'])!);
      return <String, Object?>{'page': shown.page, 'rows': laid.rows, 'pieces': piecesJson(laid.pieces)};
    });
  });
}
