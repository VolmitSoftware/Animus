/// Which files name which: by an id with a namespace, the hash of a skin, or
/// a plain id under a key that says what it names.
library;

import '../logic/gui/gui_json.dart';
import '../logic/gui/text_animation.dart' show animationReferences;
import '../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart' show documentKey;

/// A file by what names it. [json] is null while the server has not sent it.
typedef NamedFile = ({DocumentKind kind, String id, String path, Object? json});

/// A place in a file that names another one.
typedef NamingPlace = ({NamedFile file, List<Object> at});

final class FileReferences {
  FileReferences(this._files) {
    for (final NamedFile file in _files) {
      _put(_byId, file.id, file);
      if (file.kind == DocumentKind.npc) {
        _put(_npcs, asString(asMap(file.json)['id']) ?? npcLocalIdOf(file.id), file);
        if (asString(asMap(file.json)['uuid']) case final String uuid) _put(_byId, uuid, file);
      }
      if (file.kind == DocumentKind.quest) _put(_quests, file.id.substring(file.id.indexOf(':') + 1), file);
    }
  }

  final List<NamedFile> _files;
  final Map<String, List<NamedFile>> _byId = <String, List<NamedFile>>{}, _npcs = <String, List<NamedFile>>{}, _quests = <String, List<NamedFile>>{};

  static void _put(Map<String, List<NamedFile>> into, String name, NamedFile file) => (into[name] ??= <NamedFile>[]).add(file);

  /// Keys of a file that say what it is itself.
  static const Set<String> _own = <String>{'id', 'uuid', 'group', 'schemaVersion', 'revision'};

  static const Set<String> _npcKeys = <String>{'npc', 'npcs', 'givers', 'turnIn', 'vehicle', 'clickRedirect'};
  static const Map<String, DocumentKind> _plainKeys = <String, DocumentKind>{
    'route': DocumentKind.route,
    'routes': DocumentKind.route,
    'recording': DocumentKind.recording,
    'recordings': DocumentKind.recording,
    'groups': DocumentKind.group,
    'pack': DocumentKind.pack,
  };
  static const Map<String, DocumentKind> _ruling = <String, DocumentKind>{
    'behavior': DocumentKind.behavior,
    'behaviors': DocumentKind.behavior,
    'shop': DocumentKind.shop,
    'quest': DocumentKind.quest,
    'quests': DocumentKind.quest,
    'inventory': DocumentKind.inventory,
    'menu': DocumentKind.menu,
    'hologram': DocumentKind.hologram,
    'rig': DocumentKind.rig,
    'animation': DocumentKind.animation,
    'animations': DocumentKind.animation,
    'skin': DocumentKind.skin,
  };

  /// The files that [file] names.
  List<({NamedFile named, List<Object> at})> usesOf(NamedFile file) {
    final List<({NamedFile named, List<Object> at})> found = <({NamedFile named, List<Object> at})>[];
    _walk(file.json, const <Object>[], (String text, List<Object> at) {
      for (final NamedFile named in _named(text, at, from: file.id)) {
        if (named.path != file.path) found.add((named: named, at: at));
      }
    });
    return found;
  }

  /// The places that name [file].
  List<NamingPlace> usersOf(NamedFile file) => <NamingPlace>[
        for (final NamedFile each in _files)
          if (each.path != file.path)
            for (final ({NamedFile named, List<Object> at}) use in usesOf(each))
              if (use.named.kind == file.kind && use.named.id == file.id) (file: each, at: use.at),
      ];

  static void _walk(Object? value, List<Object> at, void Function(String text, List<Object> at) take) {
    switch (value) {
      case final JsonMap map:
        for (final MapEntry<String, Object?> each in map.entries) {
          if (at.isNotEmpty || !_own.contains(each.key)) _walk(each.value, <Object>[...at, each.key], take);
        }
      case final List<Object?> list:
        for (final (int index, Object? each) in list.indexed) {
          _walk(each, <Object>[...at, index], take);
        }
      case final String text:
        take(text, at);
      default:
    }
  }

  List<NamedFile> _named(String text, List<Object> at, {required String from}) {
    final List<String> keys = at.whereType<String>().toList();
    final String key = keys.lastOrNull ?? '', outer = keys.length < 2 ? '' : keys[keys.length - 2];
    final List<NamedFile>? exact = _byId[text];
    if (exact != null && (text.contains(':') || text.length >= 36)) {
      // Files of several kinds may have the same id. The key tells which.
      final DocumentKind? ruling = _ruling[key] ?? _ruling[outer];
      final List<NamedFile> ruled = <NamedFile>[for (final NamedFile each in exact) if (each.kind == ruling) each];
      return ruled.isEmpty ? exact : ruled;
    }
    if (_npcKeys.contains(key)) return _npcs[text] ?? (text.contains('/') ? _of(exact, DocumentKind.npc) : const <NamedFile>[]);
    if (_plainKeys[key] case final DocumentKind kind) return _of(exact, kind);
    if (key == 'quest') return _quests[text] ?? const <NamedFile>[];
    if (!text.contains('|animation.')) return const <NamedFile>[];
    return <NamedFile>[for (final String id in animationReferences(text, from)) ..._of(_byId[id], DocumentKind.textAnimation)];
  }

  static List<NamedFile> _of(List<NamedFile>? files, DocumentKind kind) => <NamedFile>[
        for (final NamedFile each in files ?? const <NamedFile>[])
          if (each.kind == kind) each,
      ];
}

NamedFile namedFile(AnimusDocument document) => (kind: document.kind, id: document.id, path: document.path, json: document.json);

String keyOf(NamedFile file) => documentKey(file.kind, file.id);
