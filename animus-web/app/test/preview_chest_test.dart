import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/gui_values.dart';
import 'package:test/test.dart';

import 'support/holo_json.dart';
import 'support/preview.dart';

void main() {
  test('should draw a chest window, its variants and the pages of its list as the plugin does', () {
    comparePreview('chest', (PreviewCase entry) {
      final JsonMap document = asMap(entry.input['document']);
      final GuiValues values = caseValues(entry);
      final int? variant = chestVariant(document, values);
      ChestLayout layout = layoutChest(document, variant: variant, values: values);
      for (final Object? slot in asList(entry.input['clicks'])) {
        final JsonMap button = asMap(readIn(document, layout.cell(slot! as int).definition!));
        final String target = asMap(asList(button['actions']).single)['target']! as String;
        layout = layoutChest(
          document,
          variant: variant,
          values: values,
          page: chestTurned(target, page: layout.page, pages: layout.pages),
        );
      }
      return frameJson(layout);
    });
  });
}
