import 'package:animus_editor/logic/plural.dart';
import 'package:test/test.dart';

void main() {
  group('countOf', () {
    test('should keep the noun singular for one', () => expect(countOf(1, 'document'), '1 document'));
    test('should add an s for zero and many', () {
      expect(countOf(0, 'file'), '0 files');
      expect(countOf(2, 'NPC'), '2 NPCs');
    });
    test('should use the given plural', () => expect(countOf(3, 'entry', plural: 'entries'), '3 entries'));
  });

  test('speedLine should say one block without an s', () {
    expect(speedLine(1), '1 block a second');
    expect(speedLine(1.5), '1.5 blocks a second');
    expect(speedLine(3), '3 blocks a second');
  });

  group('namesLine', () {
    test('should name one, two, or two and how many more', () {
      expect(namesLine(const <String>['Baker']), 'Baker');
      expect(namesLine(const <String>['Baker', 'Smith']), 'Baker and Smith');
      expect(namesLine(const <String>['Baker', 'Smith', 'Guard']), 'Baker, Smith and 1 more');
      expect(namesLine(const <String>['Baker', 'Smith', 'Guard', 'Crier']), 'Baker, Smith and 2 more');
    });
  });
}
