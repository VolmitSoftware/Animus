import 'package:animus_editor/screens/cast/cast_work.dart';
import 'package:test/test.dart';

void main() {
  test('should make a folder of what somebody types', () {
    expect(typedFolder('  Old  Town '), 'old-town');
    expect(typedFolder('Town/Square/'), 'town/square');
    expect(typedFolder('   '), isEmpty);
  });
}
