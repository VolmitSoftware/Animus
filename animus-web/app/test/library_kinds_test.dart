import 'package:animus_editor/logic/page/library_groups.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

void main() {
  test('should list every kind once', () {
    expect(listedKinds.toSet(), DocumentKind.values.toSet());
    expect(listedKinds, hasLength(DocumentKind.values.length));
  });
}
