import 'package:animus_editor/frame/editor_view.dart' show ListState;
import 'package:animus_editor/logic/change_sets.dart';
import 'package:animus_editor/logic/page/npc_list_rows.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/model/document_summary.dart';
import 'package:animus_editor/screens/cast/cast_rows.dart';
import 'package:animus_editor/state/library.dart';
import 'package:test/test.dart';

LibraryEntry _entry(String id, String name, {String world = 'world', bool spawned = true, List<String> tags = const <String>[], int problems = 0, DraftState draft = DraftState.clean}) => LibraryEntry(
      kind: DocumentKind.npc,
      id: id,
      path: 'npcs/$id.json',
      name: name,
      summary: DocumentSummary(<String, Object?>{'name': name, 'type': 'minecraft:villager', 'world': world, 'spawned': spawned, 'tags': tags}),
      problems: problems,
      draft: draft,
    );

final List<NpcListItem> _town = npcListItems('ws', <LibraryEntry>[
  _entry('crier', 'Crier'),
  _entry('town/guard-10', 'Guard 10', tags: <String>['guard']),
  _entry('town/guard-2', 'Guard 2', tags: <String>['guard'], spawned: false),
  _entry('town/market/baker', 'Baker', world: 'market', problems: 1),
  _entry('wild/hermit', 'Hermit', world: 'nether', draft: DraftState.modified),
]);

List<String> _keys(ListState state) => CastRows(_town, state).keys;

void main() {
  test('should put NPCs under their folders, in the order that people count', () {
    expect(_keys(ListState()), <String>[
      'folder:town',
      'npc:town/guard-2',
      'npc:town/guard-10',
      'folder:town/market',
      'npc:town/market/baker',
      'folder:wild',
      'npc:wild/hermit',
      'folder:',
      'npc:crier',
    ]);
    final CastRows rows = CastRows(_town, ListState());
    expect((rows.total, rows.shown), (5, 5));
    expect(<(String, int, int)>[for (final FolderRow each in rows.rows.whereType<FolderRow>()) (each.name, each.count, each.depth)], <(String, int, int)>[('town', 3, 0), ('market', 1, 1), ('wild', 1, 0), ('No folder', 1, 0)]);
  });

  test('should hide everything below a closed folder', () {
    expect(_keys(ListState()..closedFolders.add('town')), <String>['folder:town', 'folder:wild', 'npc:wild/hermit', 'folder:', 'npc:crier']);
    final Set<String> closed = <String>{'town', 'town/market', 'wild', ''};
    openFoldersOf('town/market/baker', closed);
    expect(closed, <String>{'wild', ''});
    openFoldersOf('crier', closed);
    expect(closed, <String>{'wild'});
  });

  test('should be a plain list without folders', () {
    final List<NpcListItem> loose = npcListItems('ws', <LibraryEntry>[_entry('b', 'B'), _entry('a', 'A')]);
    expect(CastRows(loose, ListState()).keys, <String>['npc:a', 'npc:b']);
  });

  test('should be flat with the folder beside the name while something is searched for', () {
    final CastRows found = CastRows(_town, ListState()..query = 'guard');
    expect(found.keys.toSet(), <String>{'npc:town/guard-2', 'npc:town/guard-10'});
    expect(found.rows.cast<NpcRow>().first.note, 'town');
    expect((found.total, found.shown), (5, 2));
  });

  test('should order by world and by what needs somebody', () {
    expect(_keys(ListState()..sort = sortWorld), <String>['npc:town/market/baker', 'npc:wild/hermit', 'npc:crier', 'npc:town/guard-2', 'npc:town/guard-10']);
    expect(_keys(ListState()..sort = sortStatus), <String>['npc:town/market/baker', 'npc:wild/hermit', 'npc:town/guard-2', 'npc:crier', 'npc:town/guard-10']);
  });

  test('should filter by folder, world and tag', () {
    expect(_keys(ListState()..choices[chosenFolder] = 'town/market'), <String>['folder:town', 'folder:town/market', 'npc:town/market/baker']);
    expect(_keys(ListState()..choices[chosenWorld] = 'nether'), <String>['folder:wild', 'npc:wild/hermit']);
    expect(_keys(ListState()..tags.add('guard')), <String>['folder:town', 'npc:town/guard-2', 'npc:town/guard-10']);
  });

  group('picking', () {
    final CastPicks picks = CastPicks(_town, CastRows(_town, ListState()).rows);

    test('should take every NPC of a folder with it, and give one back', () {
      final Set<String> all = picks.after(const <String>{}, <String>{'folder:town'});
      expect(all, <String>{'town/guard-10', 'town/guard-2', 'town/market/baker'});
      expect(picks.keysOf(all), <String>{'folder:town', 'npc:town/guard-10', 'npc:town/guard-2', 'folder:town/market', 'npc:town/market/baker'});
      final Set<String> less = picks.after(all, picks.keysOf(all).difference(<String>{'npc:town/guard-2'}));
      expect(less, <String>{'town/guard-10', 'town/market/baker'});
      expect(picks.keysOf(less), isNot(contains('folder:town')));
    });

    test('should keep picked NPCs that the filter hides', () {
      final CastPicks narrow = CastPicks(_town, CastRows(_town, ListState()..query = 'hermit').rows);
      expect(narrow.after(<String>{'crier'}, <String>{'npc:wild/hermit'}), <String>{'crier', 'wild/hermit'});
    });
  });
}
