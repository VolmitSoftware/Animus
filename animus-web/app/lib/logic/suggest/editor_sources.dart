import '../../model/animus_document.dart';
import '../../state/library.dart';
import '../inspect/completion_catalog.dart';
import 'completion_sources.dart';

/// What completion offers in the open workspace: the lists that ship with the
/// editor, the capability catalog, the paired server's lists over them, and
/// the workspace's own ids and names. The same instance comes back while no id
/// or name changes (an edit of one field), so that fields which read it are not
/// built again.
final class EditorSources {
  final WorkspaceSourcesCache _cache = WorkspaceSourcesCache();
  CompletionSources? _base;
  CompletionSources? _bundled;
  CompletionCatalog? _catalog;
  ServerLookups? _lookups;
  CompletionSources? _built;
  CompletionSources? _over;
  List<AnimusDocument>? _documents;
  List<LibraryEntry>? _npcs;

  /// [lookups] are the server's lists, when it sent them; [npcLibrary] its
  /// NPCs, read or not, so that pickers name them by UUID.
  CompletionSources sources(
    List<AnimusDocument> documents, {
    required CompletionSources bundled,
    CompletionCatalog? catalog,
    ServerLookups? lookups,
    List<LibraryEntry> npcLibrary = const <LibraryEntry>[],
  }) {
    final CompletionSources base = _baseOf(bundled, catalog, lookups);
    final CompletionSources? kept = _built;
    if (kept != null && identical(_documents, documents) && identical(_over, base) && identical(_npcs, npcLibrary)) return kept;
    _documents = documents;
    _over = base;
    _npcs = npcLibrary;
    return _built = _cache.sources(documents, base: base, npcLibrary: npcLibrary);
  }

  CompletionSources _baseOf(CompletionSources bundled, CompletionCatalog? catalog, ServerLookups? lookups) {
    final CompletionSources? kept = _base;
    if (kept != null && identical(_bundled, bundled) && identical(_catalog, catalog) && identical(_lookups, lookups)) return kept;
    _bundled = bundled;
    _catalog = catalog;
    _lookups = lookups;
    final CompletionSources base = bundled.copyWith(catalog: catalog);
    return _base = lookups == null ? base : lookups.over(base);
  }
}
