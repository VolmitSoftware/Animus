import '../../frame/editor_view.dart' show ListState;
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/npc/npc_paths.dart';
import '../../logic/page/list_query.dart';
import '../../logic/page/natural_order.dart';
import '../../logic/page/npc_list_rows.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../state/library.dart';

/// Orders besides the folders by name. Each of them is one flat list.
const String sortFlat = 'flat', sortWorld = 'world', sortStatus = 'status';

/// The filters of the list by the names that its state has for them.
const String chosenStatus = 'status', chosenFolder = 'folder', chosenBody = 'body', chosenWorld = 'world';

/// A folder with no path holds the NPCs that are in none.
const String _folderKey = 'folder:';

/// The NPCs from the top of the list that [state] stands for.
List<LibraryEntry> castOrder(List<LibraryEntry> entries, ListState state) => <LibraryEntry>[
      for (final CastRow each in CastRows(npcListItems('', entries), state).rows)
        if (each is NpcRow) each.entry,
    ];

/// One line of the cast.
sealed class CastRow {
  const CastRow(this.depth);

  /// The id of the row in the list.
  String get key;
  final int depth;
}

final class FolderRow extends CastRow {
  const FolderRow(this.path, this.count, {required this.open, required int depth}) : super(depth);

  final String path;

  /// How many NPCs are in it and in the folders below it.
  final int count;
  final bool open;

  @override
  String get key => '$_folderKey$path';

  /// The last part of the path, as the folders above it stand over it.
  String get name => path.isEmpty ? 'No folder' : npcFolderName(path);
}

final class NpcRow extends CastRow {
  const NpcRow(this.item, {required int depth, this.note}) : super(depth);

  final NpcListItem item;

  /// The folder, or what the list is in the order of, where no folder row
  /// says it.
  final String? note;

  LibraryEntry get entry => item.entry;

  @override
  String get key => entry.key;
}

/// The folder of a row key, or null for that of an NPC.
String? folderOfKey(String key) => key.startsWith(_folderKey) ? key.substring(_folderKey.length) : null;

/// The NPC of a row key, or null for that of a folder.
String? npcOfKey(String key) => key.startsWith(_npcKey) ? key.substring(_npcKey.length) : null;

final String _npcKey = documentKey(DocumentKind.npc, '');

/// The cast as the list shows it: folders with their NPCs, or a flat list
/// while something is searched for or another order is chosen.
final class CastRows {
  CastRows._(this.rows, this.total, this.shown) : keys = <String>[for (final CastRow each in rows) each.key];

  factory CastRows(List<NpcListItem> items, ListState state) {
    final NpcListFilter filter = NpcListFilter(
      folder: state.choices[chosenFolder],
      body: state.choices[chosenBody],
      world: state.choices[chosenWorld],
      tags: state.tags,
    );
    final String? status = state.choices[chosenStatus];
    final List<NpcListItem> passed = <NpcListItem>[
      for (final NpcListItem each in items)
        if (filter.matches(each) && (status == null || each.row.tags.contains(status)) && (state.filters.isEmpty || each.row.tags.any(state.filters.contains))) each,
    ];
    final String search = state.query.trim();
    if (search.isEmpty && state.sort == null) return CastRows._(_tree(passed, state.closedFolders), items.length, passed.length);
    final Map<String, NpcListItem> byKey = <String, NpcListItem>{for (final NpcListItem each in passed) each.row.key: each};
    final List<NpcListItem> found = <NpcListItem>[
      for (final LibraryRow each in queryRows(<LibraryRow>[for (final NpcListItem item in passed) item.row], search: search)) byKey[each.key]!,
    ];
    final Map<NpcListItem, int> at = <NpcListItem, int>{for (final (int index, NpcListItem each) in found.indexed) each: index};
    // The order by name stays among those that are alike.
    int then(int order, NpcListItem a, NpcListItem b) => order != 0 ? order : at[a]!.compareTo(at[b]!);
    if (state.sort == sortWorld) found.sort((NpcListItem a, NpcListItem b) => then(naturalCompare(a.world, b.world), a, b));
    if (state.sort == sortStatus) found.sort((NpcListItem a, NpcListItem b) => then(_status(a.entry).compareTo(_status(b.entry)), a, b));
    return CastRows._(
      <CastRow>[for (final NpcListItem each in found) NpcRow(each, depth: 0, note: state.sort == sortWorld && each.world.isNotEmpty ? each.world : (each.folder.isEmpty ? null : each.folder))],
      items.length,
      found.length,
    );
  }

  final List<CastRow> rows;

  /// The key of each row, in the same order.
  final List<String> keys;

  /// How many NPCs there are, and how many of them pass.
  final int total, shown;

  late final Map<String, CastRow> byKey = <String, CastRow>{for (final CastRow each in rows) each.key: each};

  /// What needs somebody comes first: trouble, then what waits for Apply,
  /// then those that do not stand in the world.
  static int _status(LibraryEntry entry) {
    if (entry.problems > 0) return 0;
    if (entry.stale) return 1;
    if (entry.draft != DraftState.clean) return 2;
    return entry.summary.spawned == false ? 3 : 4;
  }

  static List<CastRow> _tree(List<NpcListItem> items, Set<String> closed) {
    final Map<String, List<NpcListItem>> inside = <String, List<NpcListItem>>{};
    for (final NpcListItem each in items) {
      (inside[each.folder] ??= <NpcListItem>[]).add(each);
    }
    for (final List<NpcListItem> each in inside.values) {
      each.sort((NpcListItem a, NpcListItem b) {
        final int order = naturalCompare(a.entry.name, b.entry.name);
        return order != 0 ? order : a.id.compareTo(b.id);
      });
    }
    final List<(String, int)> folders = npcFolderCounts(items);
    final List<NpcListItem> loose = inside[''] ?? const <NpcListItem>[];
    if (folders.isEmpty) return <CastRow>[for (final NpcListItem each in loose) NpcRow(each, depth: 0)];
    final List<CastRow> rows = <CastRow>[];
    for (final (String folder, int count) in folders) {
      if (_hidden(folder, closed)) continue;
      final int depth = '/'.allMatches(folder).length;
      final bool open = !closed.contains(folder);
      rows.add(FolderRow(folder, count, open: open, depth: depth));
      if (open) rows.addAll(<CastRow>[for (final NpcListItem each in inside[folder] ?? const <NpcListItem>[]) NpcRow(each, depth: depth + 1)]);
    }
    if (loose.isNotEmpty) {
      final bool open = !closed.contains('');
      rows.add(FolderRow('', loose.length, open: open, depth: 0));
      if (open) rows.addAll(<CastRow>[for (final NpcListItem each in loose) NpcRow(each, depth: 1)]);
    }
    return rows;
  }

  /// A folder above it is closed.
  static bool _hidden(String folder, Set<String> closed) {
    for (String above = npcParentFolder(folder); above.isNotEmpty; above = npcParentFolder(above)) {
      if (closed.contains(above)) return true;
    }
    return false;
  }
}

/// Opens every folder that [id] is in, so that its row shows.
void openFoldersOf(String id, Set<String> closed) {
  if (npcFolderOf(id).isEmpty) closed.remove('');
  for (String folder = npcFolderOf(id); folder.isNotEmpty; folder = npcParentFolder(folder)) {
    closed.remove(folder);
  }
}

/// What several picked rows are together. A picked folder stands for every
/// NPC in it, and shows as picked while all of them are.
final class CastPicks {
  CastPicks(this.items, this.rows);

  final List<NpcListItem> items;
  final List<CastRow> rows;

  Iterable<String> _in(String folder) sync* {
    for (final NpcListItem each in items) {
      if (folder.isEmpty ? each.folder.isEmpty : npcFolderWithin(each.folder, folder)) yield each.id;
    }
  }

  /// The row keys that show [picked].
  Set<String> keysOf(Set<String> picked) => <String>{
        if (picked.isNotEmpty)
          for (final CastRow row in rows)
            if (switch (row) {
              NpcRow(:final LibraryEntry entry) => picked.contains(entry.id),
              FolderRow(:final String path) => _in(path).every(picked.contains),
            })
              row.key,
      };

  /// What is picked once the list has selected the rows [next], in the order
  /// of the list.
  Set<String> after(Set<String> picked, Set<String> next) {
    final Set<String> before = keysOf(picked);
    final Set<String> gone = before.difference(next), come = next.difference(before);
    final Set<String> result;
    if (gone.length + come.length == 1) {
      // One row was switched. What it stands for goes or comes with it, and
      // picked NPCs that the filter hides stay.
      result = <String>{...picked};
      gone.isEmpty ? result.addAll(_of(come.single)) : result.removeAll(_of(gone.single));
    } else {
      result = <String>{for (final String key in next) ..._of(key)};
    }
    return <String>{for (final NpcListItem each in items) if (result.contains(each.id)) each.id};
  }

  Iterable<String> _of(String key) => switch (folderOfKey(key)) {
        final String folder => _in(folder),
        null => <String>[?npcOfKey(key)],
      };
}
