import 'package:animus_editor/logic/inspect/named_ids.dart';
import 'package:test/test.dart';

void main() {
  test('should name a painting variant', () {
    expect(paintingName('minecraft:kebab'), 'Kebab');
    expect(paintingName('minecraft:skull_and_roses'), 'Skull and roses');
    expect(paintingName('mypack:harbor'), 'Harbor (mypack)');
  });
}
