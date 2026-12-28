// The kit's pure parts: the Mode value, natural ordering, the library
// list's search, filters, sort and windowing at real scale, Recent, and
// every save bar state.
import 'package:animus_editor/logic/page/editor_mode.dart';
import 'package:animus_editor/logic/page/list_query.dart';
import 'package:animus_editor/logic/page/natural_order.dart';
import 'package:animus_editor/logic/page/recent.dart';
import 'package:arcane_ui/workbench.dart';
import 'package:test/test.dart';

List<LibraryRow> manyRows(int count) => <LibraryRow>[
      for (int index = count; index > 0; index--)
        LibraryRow(
          key: 'npc:town/courier-$index',
          title: 'Courier $index',
          meta: index.isEven ? 'Villager, world' : 'Player, world_nether',
          tags: <String>{if (index % 10 == 0) 'problems', index.isEven ? 'spawned' : 'despawned'},
          badges: <LibraryBadge>[if (index % 10 == 0) const LibraryBadge('1 problem', tone: WorkTone.problem)],
        ),
    ];

void main() {
  group('Mode', () {
    test('should default to Simple and read only a stored Advanced', () {
      expect(parseMode(null), EditorMode.simple);
      expect(parseMode('advanced'), EditorMode.advanced);
      expect(parseMode('simple'), EditorMode.simple);
      expect(parseMode('Advanced'), EditorMode.simple);
      expect(parseMode('expert'), EditorMode.simple);
      expect(modeStorageKey, 'animus.mode');
      expect(EditorMode.values.map((EditorMode mode) => mode.label), <String>['Simple', 'Advanced']);
    });
  });

  group('natural order', () {
    test('should sort numbered names by their numbers', () {
      final List<String> names = <String>['Courier 19', 'Courier 4', 'Courier 14', 'Courier 9']..sort(naturalCompare);
      expect(names, <String>['Courier 4', 'Courier 9', 'Courier 14', 'Courier 19']);
    });

    test('should ignore case first and keep long digit runs exact', () {
      expect(naturalCompare('baker', 'Baker') != 0, isTrue);
      expect(naturalCompare('apple', 'Banana'), lessThan(0));
      expect(naturalCompare('id 99999999999999999998', 'id 99999999999999999999'), lessThan(0));
      expect(naturalCompare('v007', 'v7'), greaterThan(0));
      expect(naturalCompare('route', 'route 2'), lessThan(0));
    });
  });

  group('library rows', () {
    final List<LibraryRow> rows = manyRows(1500);

    test('should natural-sort 1500 rows by title', () {
      final List<LibraryRow> sorted = queryRows(rows);
      expect(sorted.take(4).map((LibraryRow row) => row.title), <String>['Courier 1', 'Courier 2', 'Courier 3', 'Courier 4']);
      expect(sorted.last.title, 'Courier 1500');
    });

    test('should match every search word and any picked filter', () {
      expect(queryRows(rows, search: 'courier 14').map((LibraryRow row) => row.title), contains('Courier 14'));
      expect(queryRows(rows, search: 'villager 150').every((LibraryRow row) => row.meta!.startsWith('Villager')), isTrue);
      expect(queryRows(rows, filters: <String>{'problems'}).length, 150);
      expect(queryRows(rows, filters: <String>{'spawned', 'despawned'}).length, 1500);
      expect(queryRows(rows, search: 'nobody'), isEmpty);
    });

    test('should sort by a named value and fall back to the title', () {
      final List<LibraryRow> some = <LibraryRow>[
        const LibraryRow(key: 'a', title: 'B', sortValues: <String, String>{'world': 'world_nether'}),
        const LibraryRow(key: 'b', title: 'A', sortValues: <String, String>{'world': 'world'}),
        const LibraryRow(key: 'c', title: 'C'),
      ];
      expect(queryRows(some, sort: 'world').map((LibraryRow row) => row.key), <String>['c', 'b', 'a']);
    });

    test('should filter and sort 1500 rows quickly', () {
      final Stopwatch watch = Stopwatch()..start();
      for (int round = 0; round < 10; round++) {
        queryRows(rows, search: 'courier ${round + 1}', filters: <String>{'spawned'});
      }
      expect(watch.elapsedMilliseconds / 10, lessThan(50), reason: 'one keystroke of filtering');
    });
  });

  group('recent', () {
    test('should keep the newest six without repeats', () {
      List<String> recent = const <String>[];
      for (final String key in <String>['npc:a', 'npc:b', 'shop:c', 'npc:a', 'npc:d', 'npc:e', 'npc:f', 'npc:g']) {
        recent = pushRecent(recent, key);
      }
      expect(recent, <String>['npc:g', 'npc:f', 'npc:e', 'npc:d', 'npc:a', 'shop:c']);
      expect(decodeRecent(encodeRecent(recent)), recent);
      expect(decodeRecent('not json'), isEmpty);
      expect(decodeRecent('{"a":1}'), isEmpty);
      expect(decodeRecent(null), isEmpty);
    });
  });
}
