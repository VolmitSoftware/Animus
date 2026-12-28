import 'package:animus_editor/logic/gui/gui_presets.dart';
import 'package:animus_editor/logic/inspect/inspect_schemas.dart';
import 'package:animus_editor/logic/inspect/schema_fields.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

void main() {
  group('preset value forms', () {
    test('should map the kinds Animus has documents for', () {
      expect(presetDocumentKind('inventories'), DocumentKind.inventory);
      expect(presetDocumentKind('holograms'), DocumentKind.hologram);
      expect(presetDocumentKind('menus'), DocumentKind.menu);
      expect(presetDocumentKind('animations'), DocumentKind.textAnimation);
      expect(presetDocumentKind('boards'), isNull);
    });

    test('should offer every document field but the reserved ones, none required', () {
      expect(presetSchema('animations'), isNull, reason: 'text animations have no schema; their values use the key/value form');
      expect(presetSchema('boards'), isNull);
      for (final String kind in const <String>['inventories', 'holograms', 'menus']) {
        final SchemaView? view = presetSchema(kind);
        expect(view, isNotNull, reason: kind);
        final List<FieldSpec> fields = view!.fields(presetFormNode(view.root), const <String, Object?>{});
        final Set<String> keys = <String>{for (final FieldSpec field in fields) field.key};
        expect(keys, isNotEmpty, reason: kind);
        expect(keys.intersection(presetReservedKeys.toSet()), isEmpty, reason: kind);
        expect(fields.where((FieldSpec field) => field.required), isEmpty, reason: kind);
      }
      final SchemaView inventory = InspectSchemas.embedded.forKind(DocumentKind.inventory)!;
      expect(inventory.fields(presetFormNode(inventory.root), null).map((FieldSpec field) => field.key), contains('title'));
    });
  });
}
