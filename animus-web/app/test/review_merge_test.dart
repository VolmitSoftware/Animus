import 'package:animus_editor/logic/page/compare_rows.dart';
import 'package:test/test.dart';

void main() {
  test('should label a merge field in words and show values as they read', () {
    expect(fieldLabel(<String>['name']), 'Name');
    expect(fieldLabel(<String>['position', 'x']), 'Position x');
    expect(plainValue('&6carpenter draft'), 'carpenter draft', reason: 'no JSON quotes, no colour codes in Simple');
    expect(plainValue(4.5), '4.5');
    expect(plainValue(true), 'true');
  });
}
