import 'dart:async';
import 'dart:js_interop';

import 'package:animus_editor/services/terrain/terrain_client.dart' show TerrainCache;
import 'package:web/web.dart' as web;

/// IndexedDB store of terrain answers, one record per place.
final class IndexedDbTerrainCache implements TerrainCache {
  static const String _database = 'animus-terrain';
  static const String _store = 'answers';
  static Future<web.IDBDatabase?>? _opening;

  static Future<JSAny?> _complete(web.IDBRequest request) {
    final Completer<JSAny?> completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => completer.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => completer.completeError(StateError('IndexedDB: ${request.error?.message}'))).toJS;
    return completer.future;
  }

  static Future<web.IDBDatabase?> _open() => _opening ??= () async {
        try {
          final web.IDBOpenDBRequest request = web.window.indexedDB.open(_database, 1);
          request.onupgradeneeded = ((web.Event _) {
            final web.IDBDatabase database = request.result! as web.IDBDatabase;
            if (!database.objectStoreNames.contains(_store)) database.createObjectStore(_store);
          }).toJS;
          return (await _complete(request))! as web.IDBDatabase;
        } on Object {
          return null;
        }
      }();

  @override
  Future<String?> read(String key) async {
    final web.IDBDatabase? database = await _open();
    if (database == null) return null;
    final JSAny? value = await _complete(database.transaction(_store.toJS, 'readonly').objectStore(_store).get(key.toJS));
    return value != null && value.isA<JSString>() ? (value as JSString).toDart : null;
  }

  @override
  Future<void> write(String key, String text) async {
    final web.IDBDatabase? database = await _open();
    if (database == null) return;
    await _complete(database.transaction(_store.toJS, 'readwrite').objectStore(_store).put(text.toJS, key.toJS));
  }
}

