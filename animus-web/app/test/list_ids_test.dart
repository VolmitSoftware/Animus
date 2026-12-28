import 'package:animus_editor/frame/file/list_ids.dart';
import 'package:test/test.dart';

void main() {
  late ListIds ids;
  setUp(() => ids = ListIds());

  List<String> at(List<Object?> values) => ids.of(r'$.steps', values);

  test('should keep the names while an item is edited in its place', () {
    final List<String> before = at(<Object?>['a', 'b', 'c']);
    expect(at(<Object?>['a', 'x', 'c']), before);
  });

  test('should take the names along when items move', () {
    final List<String> before = at(<Object?>['a', 'b', 'c']);
    expect(at(<Object?>['c', 'a', 'b']), <String>[before[2], before[0], before[1]]);
  });

  test('should give only the new item a new name, and the one that was foretold', () {
    final List<String> before = at(<Object?>['a', 'b']);
    final String next = ids.next(r'$.steps');
    expect(at(<Object?>['a', 'n', 'b']), <String>[before[0], next, before[1]]);
  });

  test('should drop the name of an item that is removed and no other', () {
    final List<String> before = at(<Object?>['a', 'b', 'c']);
    expect(at(<Object?>['a', 'c']), <String>[before[0], before[2]]);
    expect(ids.placeOf(before[1]), isNull);
    expect(ids.placeOf(before[2]), (r'$.steps', 1));
  });

  test('should tell equal items apart', () {
    expect(at(<Object?>['a', 'a', 'a']).toSet(), hasLength(3));
    expect(at(<Object?>['a', 'a']).toSet(), hasLength(2));
  });

  test('should tell lists apart whose paths begin alike', () {
    final String step = at(<Object?>['a']).single;
    final String inner = ids.of(r'$.steps[0].steps', <Object?>['a']).single;
    expect(ids.placeOf(step), (r'$.steps', 0));
    expect(ids.placeOf(inner), (r'$.steps[0].steps', 0));
    expect(ids.nameAt(r'$.steps', 0), step);
    expect(ids.nameAt(r'$.steps', 4), isNull);
  });
}
