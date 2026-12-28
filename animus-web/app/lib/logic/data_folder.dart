/// Opening an Animus data folder (plugins/Animus or config/animus) from a
/// directory pick or a zip: which files are documents, their ids, and their
/// validation against the shared schemas.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../model/animus_document.dart';
import '../model/document_kind.dart';
import 'citizens/definition_validation.dart';
import 'gui/gui_validation.dart';
import 'gui/shop_checks.dart' show withShopItemRules;
import 'inspect/behavior_rules.dart';
import 'inspect/inspect_schemas.dart';
import 'inspect/json_syntax.dart';
import 'npc/combat_settings.dart';
import 'npc/group_model.dart';
import 'npc/npc_paths.dart';
import 'rig_validation.dart';
import 'schema_upgrades.dart';
import 'shared_schemas.dart';
import 'zip.dart';

/// A file's kind and id, from its path relative to the data folder.
class DocumentLocation {
  const DocumentLocation(this.kind, this.id);

  final DocumentKind kind;
  final String id;

  @override
  bool operator ==(Object other) => other is DocumentLocation && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => '${kind.wireName}:$id';
}

/// Top-level folders that hold editable documents.
const Set<String> documentRoots = <String>{'npcs', 'routes', 'recordings', 'skins', 'groups', 'behaviors', 'packs', 'shops', 'quests', 'gui', 'rigs', 'animations'};

final RegExp _segment = RegExp(r'^[a-z0-9_-]{1,64}$');

/// The document at [path] (relative to the data folder, `/` separated), or
/// null for files the editor does not open (settings, state, backups, imports).
DocumentLocation? locateDocument(String path) {
  if (!path.endsWith('.json')) return null;
  final List<String> parts = path.substring(0, path.length - 5).split('/');
  if (parts.any((String part) => part.isEmpty)) return null;
  String namespaced(List<String> rest) => '${rest.first}:${rest.skip(1).join('/')}';
  bool valid(List<String> rest) => rest.every(_segment.hasMatch);
  if (path == DocumentKind.serverBehaviorsPath) return const DocumentLocation(DocumentKind.serverBehaviors, DocumentKind.serverBehaviorsId);
  switch (parts.first) {
    case 'npcs':
      // npcs/<id>.json or up to npcMaxFolders folders below npcs/, as NpcPaths.
      return parts.length >= 2 && parts.length <= npcMaxFolders + 2 && parts.skip(1).every(npcSegmentPattern.hasMatch)
          ? DocumentLocation(DocumentKind.npc, parts.sublist(1).join('/'))
          : null;
    case 'routes':
      return parts.length == 2 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.route, parts[1]) : null;
    case 'recordings':
      return parts.length == 2 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.recording, parts[1]) : null;
    case 'groups':
      return parts.length == 2 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.group, parts[1]) : null;
    case 'skins':
      return parts.length == 2 && RegExp(r'^[a-f0-9]{64}$').hasMatch(parts[1]) ? DocumentLocation(DocumentKind.skin, parts[1]) : null;
    case 'behaviors':
      return parts.length >= 3 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.behavior, namespaced(parts.sublist(1))) : null;
    case 'packs':
      if (parts.length == 3 && parts[2] == 'pack' && _segment.hasMatch(parts[1])) return DocumentLocation(DocumentKind.pack, parts[1]);
      if (parts.length >= 5 && parts[2] == 'behaviors' && valid(parts.sublist(3)) && _segment.hasMatch(parts[1])) {
        return DocumentLocation(DocumentKind.behavior, namespaced(parts.sublist(3)));
      }
      return null;
    case 'shops':
      return parts.length >= 3 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.shop, namespaced(parts.sublist(1))) : null;
    case 'quests':
      // The name is also the behavior quest-state name, so it has no folders.
      return parts.length == 3 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.quest, namespaced(parts.sublist(1))) : null;
    case 'rigs':
      return parts.length >= 3 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.rig, namespaced(parts.sublist(1))) : null;
    case 'animations':
      return parts.length >= 3 && valid(parts.sublist(1)) ? DocumentLocation(DocumentKind.animation, namespaced(parts.sublist(1))) : null;
    case 'gui':
      if (parts.length == 2 && parts[1] == 'presets') return const DocumentLocation(DocumentKind.presets, 'presets');
      if (parts.length < 3) return null;
      final List<String> rest = parts.sublist(2);
      if (!valid(rest)) return null;
      return switch (parts[1]) {
        'inventories' => rest.length >= 2 ? DocumentLocation(DocumentKind.inventory, namespaced(rest)) : null,
        'menus' => rest.length >= 2 ? DocumentLocation(DocumentKind.menu, namespaced(rest)) : null,
        'holograms' => rest.length >= 2 ? DocumentLocation(DocumentKind.hologram, namespaced(rest)) : null,
        'text-animations' => rest.length >= 2 ? DocumentLocation(DocumentKind.textAnimation, namespaced(rest)) : null,
        _ => null,
      };
    default:
      return null;
  }
}

/// The data folder's prefix inside an upload: a zip of `plugins/Animus/` or a
/// picked `Animus/` directory carries leading folders. The prefix chosen is
/// the one most document paths share.
String dataFolderPrefix(Iterable<String> paths) {
  final Map<String, int> votes = <String, int>{};
  for (final String path in paths) {
    final List<String> parts = path.split('/');
    for (int index = 0; index < parts.length - 1; index++) {
      if (!documentRoots.contains(parts[index])) continue;
      final String prefix = parts.take(index).map((String part) => '$part/').join();
      if (locateDocument(path.substring(prefix.length)) != null) {
        votes[prefix] = (votes[prefix] ?? 0) + 1;
        break;
      }
    }
  }
  String best = '';
  int bestVotes = 0;
  for (final MapEntry<String, int> vote in votes.entries) {
    if (vote.value > bestVotes || (vote.value == bestVotes && vote.key.length < best.length)) {
      best = vote.key;
      bestVotes = vote.value;
    }
  }
  return best;
}

/// Why a picked folder or zip ([name], path to bytes; an empty folder has
/// no name to give) holds no Animus files, and what to pick instead.
String emptyPickProblem(String name, Map<String, Uint8List> files, {required bool zip}) {
  const String modServers = 'or config/animus on a mod server.';
  if (files.isEmpty && !zip) return '${name.isEmpty ? 'The folder you picked' : name} is empty. Pick plugins/Animus, $modServers';
  if (files.isEmpty) return '$name.zip is not a zip, or it is empty. Pick a zip of plugins/Animus.';
  final List<List<String>> folders = <List<String>>[for (final String path in files.keys) path.split('/')..removeLast()];
  final bool serverRoot = files.keys.any((String path) => path.split('/').last == 'server.properties') ||
      folders.any((List<String> parts) => parts.indexOf('plugins') > 0);
  if (serverRoot) return '$name looks like the server root. Pick plugins/Animus inside it, $modServers';
  if (folders.any((List<String> parts) => parts.isNotEmpty && parts.first == 'plugins')) return '$name is the plugins folder. Pick the Animus folder inside it.';
  return '$name has no npcs/ or other Animus folders. Pick plugins/Animus, $modServers';
}

/// Files from a zip, by `/`-separated path. Entries that escape its root are
/// skipped.
Map<String, Uint8List> filesFromZip(Uint8List bytes) {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  readZip(bytes).forEach((String path, Uint8List content) {
    final String name = path.replaceAll(r'\', '/');
    if (!name.startsWith('/') && !name.split('/').contains('..')) files[name] = content;
  });
  return files;
}

/// Resource pack sources the workspace keeps beside its documents, and the
/// skin PNGs the editor keeps for local skins (`editor/skins/<hash>.png`).
bool isResourcePath(String path) =>
    (path.startsWith('pack/assets/') && (path.endsWith('.json') || path.endsWith('.png')) && !path.split('/').contains('..')) ||
    _editorSkin.hasMatch(path);

final RegExp _editorSkin = RegExp(r'^editor/skins/[a-f0-9]{64}\.png$');

class DataFolderResult {
  const DataFolderResult(this.documents, this.ignored, this.prefix, {this.resources = const <String, Uint8List>{}, this.upgraded = const <String>[]});

  /// Sorted by path.
  final List<AnimusDocument> documents;

  /// Paths under the data folder that are not editor files, less
  /// config.toml, which the server reads.
  final List<String> ignored;
  final String prefix;

  /// Files under `pack/assets/`, by data-folder path.
  final Map<String, Uint8List> resources;

  /// Paths of the NPCs and groups below the current schema, upgraded as they
  /// opened ([upgradeSource]), sorted.
  final List<String> upgraded;
}

/// Parses and validates every document in [files] (path to bytes).
DataFolderResult openDataFolder(Map<String, Uint8List> files, SharedSchemas schemas) {
  final String prefix = dataFolderPrefix(files.keys);
  final List<AnimusDocument> documents = <AnimusDocument>[];
  final List<String> ignored = <String>[];
  final Map<String, Uint8List> resources = <String, Uint8List>{};
  final List<String> upgraded = <String>[];
  final List<String> paths = files.keys.where((String path) => path.startsWith(prefix)).toList()..sort();
  for (final String fullPath in paths) {
    final String path = fullPath.substring(prefix.length);
    final DocumentLocation? location = locateDocument(path);
    if (location == null && isResourcePath(path) && files[fullPath]!.isNotEmpty) {
      resources[path] = files[fullPath]!;
      continue;
    }
    if (location == null) {
      // The server reads config.toml; the editor has nothing to do with it.
      if (path != 'config.toml') ignored.add(path);
      continue;
    }
    final AnimusDocument document = parseDocument(location, path, files[fullPath]!, schemas);
    final SchemaUpgrade? upgrade = upgradeSource(location.kind, document.source);
    if (upgrade != null) upgraded.add(path);
    documents.add(upgrade == null ? document : validateSource(location, path, upgrade.source, schemas));
  }
  final Map<String, Object?> rigs = <String, Object?>{
    for (final AnimusDocument document in documents)
      if (document.kind == DocumentKind.rig) document.id: document.json,
  };
  final Map<String, Object?> animations = <String, Object?>{
    for (final AnimusDocument document in documents)
      if (document.kind == DocumentKind.animation) document.id: document.json,
  };
  return DataFolderResult(<AnimusDocument>[
    for (final AnimusDocument document in documents)
      if (document.kind == DocumentKind.animation)
        document.copyWith(diagnostics: <Diagnostic>[
          ...document.diagnostics,
          ...validateAnimationStructure(document.json, rigs[_string(document.json, 'rig')]),
        ])
      else if (document.kind == DocumentKind.rig)
        document.copyWith(diagnostics: <Diagnostic>[...document.diagnostics, ...validateRigAnimations(document.json, animations)])
      else
        document,
  ], ignored, prefix, resources: resources, upgraded: upgraded);
}

AnimusDocument parseDocument(DocumentLocation location, String path, Uint8List bytes, SharedSchemas schemas) {
  String source;
  try {
    source = utf8.decode(bytes);
  } on FormatException {
    return AnimusDocument(kind: location.kind, id: location.id, path: path, source: '', json: null, diagnostics: const <Diagnostic>[
      Diagnostic(DiagnosticSeverity.error, r'$', 'expected UTF-8 text', code: 'encoding'),
    ]);
  }
  return validateSource(location, path, source, schemas);
}

/// Parses [source] and runs every browser-side check for its kind.
AnimusDocument validateSource(DocumentLocation location, String path, String source, SharedSchemas schemas) {
  Object? json;
  try {
    json = jsonDecode(source);
  } on FormatException catch (invalid) {
    return AnimusDocument(kind: location.kind, id: location.id, path: path, source: source, json: null, diagnostics: <Diagnostic>[
      Diagnostic(DiagnosticSeverity.error, r'$', 'Not valid JSON. ${jsonSyntaxProblem(source)?.text ?? invalid.message}.', code: 'json'),
    ]);
  }
  final List<Diagnostic> identity = _identity(location, json);
  final Set<String> misplaced = <String>{for (final Diagnostic each in identity) if (each.severity == DiagnosticSeverity.error) each.path};
  List<Diagnostic> diagnostics = <Diagnostic>[
    // The file's own id is the only one that fits, so its form is no second problem.
    for (final Diagnostic each in mergeGuiDiagnostics(schemas.validate(location.kind, json), validateGui(location.kind, json)))
      if (!misplaced.contains(each.path)) each,
    ...identity,
    if (location.kind == DocumentKind.rig) ...validateRigStructure(json),
    if (location.kind == DocumentKind.group) ...groupValueDiagnostics(json, schemas),
  ];
  if (location.kind == DocumentKind.group) diagnostics = withRuleDiagnostics(diagnostics, groupRuleDiagnostics(json, location.id, source));
  if (location.kind == DocumentKind.shop) diagnostics = withShopItemRules(diagnostics, json);
  if (location.kind == DocumentKind.behavior) diagnostics = withRuleDiagnostics(diagnostics, behaviorRuleDiagnostics(json, catalog: InspectSchemas.embedded.catalog));
  if (location.kind == DocumentKind.npc) {
    diagnostics.addAll(<Diagnostic>[...npcCombatDiagnostics(json, diagnostics), ...npcActivationDiagnostics(json)]);
    diagnostics = withRuleDiagnostics(diagnostics, npcRuleDiagnostics(json, location.id));
  }
  return AnimusDocument(kind: location.kind, id: location.id, path: path, source: source, json: json, diagnostics: diagnostics);
}

String? _string(Object? json, String key) => json is Map<String, Object?> && json[key] is String ? json[key]! as String : null;

/// The id fields the server checks against the file location.
List<Diagnostic> _identity(DocumentLocation location, Object? json) {
  Diagnostic mismatch(String field, String expected) => Diagnostic(
        DiagnosticSeverity.error,
        '\$.$field',
        'expected $expected to match this file\'s location',
        code: 'id-mismatch',
      );
  switch (location.kind) {
    case DocumentKind.npc:
      // The server takes the group from the folder on load, so a stale one
      // is a warning; the id must match the file name.
      final String folder = npcFolderOf(location.id);
      final String id = npcLocalIdOf(location.id);
      return <Diagnostic>[
        if (_string(json, 'group') != null && _string(json, 'group') != folder)
          Diagnostic(DiagnosticSeverity.warning, r'$.group', 'expected ${folder.isEmpty ? 'an empty group for npcs/' : folder} to match this file\'s folder; the server uses the folder', code: 'id-mismatch'),
        if (_string(json, 'id') != null && _string(json, 'id') != id) mismatch('id', id),
      ];
    case DocumentKind.behavior:
    case DocumentKind.shop:
    case DocumentKind.quest:
    case DocumentKind.rig:
    case DocumentKind.animation:
    case DocumentKind.pack:
      final String? id = _string(json, 'id');
      return <Diagnostic>[if (id != null && id != location.id) mismatch('id', location.id)];
    default:
      return const <Diagnostic>[];
  }
}
