/// The NPC list's rows and filters, read from the library's summaries only:
/// a server's NPCs list with their names before any document is read, and
/// nothing here walks a document.
library;

import '../../model/display_name.dart';
import '../../state/library.dart';
import '../npc/npc_appearance.dart';
import '../npc/npc_paths.dart';
import 'file_facts.dart';
import 'list_query.dart';

/// One NPC of the list: its row and the values the filters read.
class NpcListItem {
  NpcListItem(this.entry, this.row) : folder = entry.summary.folder ?? npcFolderOf(entry.id);

  final LibraryEntry entry;
  final LibraryRow row;

  /// The folder under `npcs/`, `''` for `npcs/` itself.
  final String folder;

  String get id => entry.id;

  /// The body type as written (`minecraft:villager`), `''` when unknown.
  String get body => entry.summary.type ?? '';
  String get world => entry.summary.world ?? '';
  List<String> get tags => entry.summary.tags;
}

/// A row per NPC of [entries] (`store.library(DocumentKind.npc)`, which
/// lists a moved NPC once, at its new path).
List<NpcListItem> npcListItems(String workspaceId, List<LibraryEntry> entries) => <NpcListItem>[
      for (final LibraryEntry entry in entries) _item(workspaceId, entry),
    ];

NpcListItem _item(String workspaceId, LibraryEntry entry) {
  final LibraryRow base = entryRow(workspaceId, entry);
  final List<String> tags = entry.summary.tags;
  return NpcListItem(
    entry,
    LibraryRow(
      key: base.key,
      title: base.title,
      // An NPC with no readable name is told apart by where it stands.
      meta: npcLine(entry.summary, place: needsPath(entry.kind, entry.name)),
      advancedMeta: <String>['npcs/${entry.id}', if (tags.isNotEmpty) tags.join(', ')].join(' · '),
      badges: base.badges,
      tags: base.tags,
      href: base.href,
      keywords: base.keywords,
    ),
  );
}

/// What the list is narrowed to above its own search and chips.
class NpcListFilter {
  const NpcListFilter({this.folder, this.body, this.world, this.tags = const <String>{}});

  /// A folder: it and every folder below it. Null for all folders.
  final String? folder;
  final String? body;
  final String? world;

  /// NPCs carrying any of these tags; empty for every NPC.
  final Set<String> tags;

  bool matches(NpcListItem item) =>
      (folder == null || npcFolderWithin(item.folder, folder!)) &&
      (body == null || item.body == body) &&
      (world == null || item.world == world) &&
      (tags.isEmpty || item.tags.any(tags.contains));

  @override
  bool operator ==(Object other) =>
      other is NpcListFilter && other.folder == folder && other.body == body && other.world == world && other.tags.length == tags.length && other.tags.containsAll(tags);

  @override
  int get hashCode => Object.hash(folder, body, world, Object.hashAllUnordered(tags));
}

/// `npcs/town/market/` for `town/market`, `npcs/` for the root.
String folderLabel(String folder) => folder.isEmpty ? 'npcs/' : 'npcs/$folder/';

/// Every folder under `npcs/` that holds NPCs, with how many it holds
/// together with its subfolders, in tree order.
List<(String, int)> npcFolderCounts(Iterable<NpcListItem> items) {
  final Map<String, int> counts = <String, int>{};
  for (final NpcListItem item in items) {
    String folder = item.folder;
    while (folder.isNotEmpty) {
      counts[folder] = (counts[folder] ?? 0) + 1;
      folder = npcParentFolder(folder);
    }
  }
  final List<String> folders = counts.keys.toList()..sort(compareNpcFolders);
  return <(String, int)>[for (final String folder in folders) (folder, counts[folder]!)];
}

/// The body types in use, in label order.
List<String> npcBodies(Iterable<NpcListItem> items) =>
    (<String>{for (final NpcListItem item in items) item.body}..remove('')).toList()..sort((String a, String b) => bodyLabel(a).compareTo(bodyLabel(b)));

/// The worlds in use, sorted.
List<String> npcWorlds(Iterable<NpcListItem> items) => (<String>{for (final NpcListItem item in items) item.world}..remove('')).toList()..sort();

/// The [limit] most used tags with their counts, most used first.
List<(String, int)> npcTopTags(Iterable<NpcListItem> items, {int limit = 10}) {
  final Map<String, int> counts = <String, int>{};
  for (final NpcListItem item in items) {
    for (final String tag in item.tags) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  final List<(String, int)> tags = <(String, int)>[for (final MapEntry<String, int> entry in counts.entries) (entry.key, entry.value)]
    ..sort(((String, int) a, (String, int) b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
  return tags.take(limit).toList();
}
