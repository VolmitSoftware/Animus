import 'package:animus_editor/logic/page/shortcuts.dart';
import 'package:test/test.dart';

void main() {
  test('should give no two page keys the same press', () {
    final List<String> keys = <String>[for (final PageKey key in PageKey.values) ...<String>[key.keys, ...key.also]];
    expect(keys.toSet().length, keys.length);
  });

  test('should keep the keys people know', () {
    expect(PageKey.search.also, contains('/'));
    expect(PageKey.newFile.keys, 'N');
    expect(PageKey.npcs.keys, 'B');
    expect(PageKey.save.keys, 'Mod+S');
    expect(PageKey.redo.also, <String>['Mod+Y']);
  });

  test('should name keys and an effect in every part', () {
    for (final MapEntry<String, List<PartKey>> part in partKeys.entries) {
      expect(part.value, isNotEmpty, reason: part.key);
      for (final (List<String> keys, String label) in part.value) {
        expect(keys, isNotEmpty, reason: label);
        expect(label, isNotEmpty);
        expect(label, isNot(endsWith('.')));
      }
    }
  });

  test('should name the keys that walk through the town', () {
    final Map<String, String> town = <String, String>{for (final (List<String> keys, String label) in partKeys['Town']!) keys.join(' '): label};
    expect(town['W A S D'], 'Walk');
    expect(town['Shift'], 'Sneak');
    expect(town['Enter'], 'Click the NPC ahead');
  });
}
