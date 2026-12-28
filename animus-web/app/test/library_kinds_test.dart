import 'package:animus_editor/logic/page/editor_mode.dart';
import 'package:animus_editor/logic/page/hidden_kinds.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

void main() {
  test('should list every kind once', () {
    expect(listedKinds.toSet(), DocumentKind.values.toSet());
    expect(listedKinds, hasLength(DocumentKind.values.length));
  });

  test('should show only the kinds Simple opens in Simple', () {
    const Set<DocumentKind> simple = <DocumentKind>{
      DocumentKind.npc,
      DocumentKind.behavior,
      DocumentKind.shop,
      DocumentKind.route,
      DocumentKind.recording,
      DocumentKind.hologram,
    };
    for (final DocumentKind kind in DocumentKind.values) {
      expect(kindShown(kind, EditorMode.simple), simple.contains(kind), reason: kind.wireName);
      expect(kindShown(kind, EditorMode.advanced), isTrue, reason: kind.wireName);
    }
  });
}
