import 'dart:async';

import '../host/app_files.dart';
import '../logic/gui/shop_checks.dart' show ItemList, itemsKnown;
import '../logic/inspect/inspect_schemas.dart';
import '../logic/minecraft_ids.dart';
import '../logic/suggest/completion_sources.dart';
import '../logic/suggest/editor_sources.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../services/bundled_lists.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/live_session.dart';

/// What the editor can name: the schemas, and the ids, names and lists that
/// pickers and completion offer. All of it follows the open workspace and its
/// server.
final class KnownNames {
  KnownNames(this._files, this._store, this._session, this._changed);

  final AppFiles _files;
  final EditorStore _store;
  final LiveSession? Function() _session;
  final void Function() _changed;
  final EditorSources _sources = EditorSources();

  CompletionSources _bundled = CompletionSources.empty;
  bool _asked = false, _loading = false;

  /// The lists that come with the page did not download.
  bool failed = false;

  /// The bundled lists are on their way.
  bool get loading {
    _load();
    return _loading;
  }

  /// The generated schemas of the server, with its modules, else those the
  /// editor was built with.
  InspectSchemas get schemas => InspectSchemas.from(_session()?.schemas);

  ServerLookups? get lookups => _session()?.lookups;

  /// Everything completion offers outside of one field. The same object
  /// comes back until an id or a name changes.
  CompletionSources get sources {
    _load();
    final List<AnimusDocument> documents = _store.workspace?.documents ?? const <AnimusDocument>[];
    return _sources.sources(
      documents,
      bundled: _bundled,
      catalog: schemas.catalog,
      lookups: lookups,
      npcLibrary: _store.workspace?.server == null ? const <LibraryEntry>[] : _store.library(DocumentKind.npc),
    );
  }

  List<String>? _serverItems;
  List<String>? _bundledItems;
  ItemList? _items;

  /// The items that exist: those of the server when it listed them, else the
  /// Minecraft items. Null while neither is known.
  ItemList? get items {
    _load();
    final List<String>? server = lookups?.registries[RegistryKind.item];
    final List<String> bundled = _bundled.registry(RegistryKind.item);
    if (!identical(server, _serverItems) || !identical(bundled, _bundledItems) || _items == null) {
      _serverItems = server;
      _bundledItems = bundled;
      _items = itemsKnown(server: server, bundled: bundled.isEmpty ? null : <String>{for (final String id in bundled) withNamespace(id)});
    }
    return _items;
  }

  /// The ids of [items] in the order of their list, with their namespace.
  List<String> get itemIds {
    final List<String> ids = sources.registry(RegistryKind.item);
    if (!identical(ids, _idsOf)) {
      _idsOf = ids;
      _ids = <String>[for (final String id in ids) withNamespace(id)];
    }
    return _ids;
  }

  List<String>? _idsOf;
  List<String> _ids = const <String>[];

  /// Reads the bundled lists again after they did not download.
  void retry() {
    if (!failed) return;
    failed = false;
    _asked = false;
    _load();
    _changed();
  }

  void _load() {
    if (_asked) return;
    _asked = true;
    _loading = true;
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      _bundled = await bundledLists(_files);
    } on AppFileFailure {
      failed = true;
    }
    _loading = false;
    _changed();
  }
}
