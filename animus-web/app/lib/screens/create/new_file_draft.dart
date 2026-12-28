import 'dart:async';

import '../../frame/editor_scope.dart';
import '../../logic/data_folder.dart' show DocumentLocation, validateSource;
import '../../logic/diagnostic_text.dart' show rowSentence;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/shop_templates.dart';
import '../../logic/npc/npc_ids.dart';
import '../../logic/npc/npc_paths.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/offline/new_documents.dart';
import '../../logic/page/new_file_kinds.dart';
import '../../logic/quest/quest_model.dart' show newQuest;
import '../../logic/terrain/terrain_data.dart';
import '../../logic/terrain/terrain_snap.dart';
import '../../model/animus_document.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../parts/pick/name_picker.dart' show WorldPicker;
import '../../services/terrain/terrain_client.dart';
import '../../services/terrain/terrain_link.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';

/// Why a file is not made, and the field that says so.
final class NotMade implements Exception {
  const NotMade(this.field, this.words);

  /// `name`, `id` or the field of the kind, such as `shop`.
  final String field;
  final String words;
}

final RegExp _namespace = RegExp(r'^[a-z0-9_.-]+$');
final RegExp _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

/// What somebody filled in for a new file, and the edits that make it.
final class NewFileDraft {
  NewFileDraft(this._editor, this.kind, {this.conversation = false, String? folder, String? name, this.copyOf}) : template = conversation ? BehaviorTemplate.conversation : BehaviorTemplate.greeter {
    final AnimusDocument? original = copyOf;
    if (original != null) {
      this.name = '${_editor.actions.nameOf(kind, original.id)} copy';
      this.folder = _folderOf(original.id);
      return;
    }
    if (kind == DocumentKind.animation) {
      rig = folder ?? _from ?? _editor.store.library(DocumentKind.rig).firstOrNull?.id;
    } else {
      this.folder = _start(folder ?? _from);
    }
    this.name = name?.trim() ?? '';
    if (kind == DocumentKind.shop) owner = _editor.session?.connection.token?.admin;
    world = WorldPicker.worldsOf(_editor).first;
  }

  final Editor _editor;
  final DocumentKind kind;

  /// A behavior that somebody says rather than one for the outline.
  final bool conversation;

  /// The file that is duplicated.
  final AnimusDocument? copyOf;

  /// The name, the title or the first line, whatever the kind shows.
  String name = '';

  /// The NPC folder, or the namespace of a kind that has one.
  String folder = '';

  /// The id as it was typed. Null follows the name.
  String? typedId;

  // NPC.
  String body = 'minecraft:player';
  final String uuid = newUuid();

  // Behavior.
  BehaviorTemplate template;
  String? npc, shop;

  // Shop.
  ShopTemplate shopTemplate = ShopTemplate.blank;
  String? owner;
  String shopKind = 'selling';
  String world = 'world';
  List<double?> chest = const <double?>[0, 64, 0];

  // Quest.
  String? giver;

  // Route.
  String moves = 'walk';
  List<double?> start = const <double?>[0, 64, 0];

  /// Somebody set the start point, so the player's place comes too late.
  bool startSet = false;

  // Pack.
  String description = '';

  // Rig and animation.
  RigStarter rigStarter = RigStarter.figure;
  bool bodyShown = false;
  String? rig;
  AnimationStarter motion = AnimationStarter.bob;
  double length = 20;
  String loop = 'loop';

  // Text animation.
  String frames = '&eHello\n&6Hello\n&cHello';
  double frameTime = 500;

  EditorStore get _store => _editor.store;

  bool get _npc => kind == DocumentKind.npc;

  /// The id of the one file of its kind, for presets and server behaviors.
  String? get only => switch (kind) {
        DocumentKind.presets => 'presets',
        DocumentKind.serverBehaviors => DocumentKind.serverBehaviorsId,
        _ => null,
      };

  /// Whether the one file of its kind is there already.
  bool get exists => switch (only) {
        final String id => _store.document(kind, id) != null || _store.libraryEntry(kind, id) != null,
        null => false,
      };

  Set<String> get _taken => <String>{
        for (final LibraryEntry each in _store.library(kind)) each.id,
        for (final AnimusDocument each in _store.workspace?.documents ?? const <AnimusDocument>[])
          if (each.kind == kind) each.id,
      };

  // Where it goes.

  /// The folder of the file somebody came from.
  String? get _from => switch (_editor.file) {
        final file? => folderFor(file.kind, file.documentId, kind),
        null => null,
      };

  String _start(String? asked) {
    if (_npc) {
      if (asked != null) return npcFolderSlug(asked);
      final Map<String, int> counts = <String, int>{};
      for (final LibraryEntry each in _store.library(DocumentKind.npc)) {
        counts.update(npcFolderOf(each.id), (int count) => count + 1, ifAbsent: () => 1);
      }
      if (counts.isEmpty) return 'local';
      return counts.entries.reduce((MapEntry<String, int> best, MapEntry<String, int> next) => next.value > best.value ? next : best).key;
    }
    if (!namespacedKind(kind)) return '';
    if (asked != null && _namespace.hasMatch(asked)) return asked;
    return defaultNamespace(_everyId, _store.workspace?.name ?? '', server: _store.workspace?.server != null);
  }

  Iterable<String> get _everyId sync* {
    for (final DocumentKind each in DocumentKind.values) {
      for (final LibraryEntry entry in _store.library(each)) {
        yield entry.id;
      }
    }
  }

  /// Whether the kind has folders that somebody can choose.
  bool get hasFolder => _npc || namespacedKind(kind);

  /// The folders that files use.
  List<String> get folders => _npc
      ? (<String>{for (final LibraryEntry each in _store.library(DocumentKind.npc)) ..._parents(npcFolderOf(each.id)), folder}.toList()..sort(compareNpcFolders))
      : (<String>{...workspaceNamespaces(_everyId), folder}.toList()..sort());

  static Iterable<String> _parents(String folder) sync* {
    for (String at = folder; at.isNotEmpty; at = npcParentFolder(at)) {
      yield at;
    }
    yield '';
  }

  /// [text] as a folder, or null when it is none.
  String? folderFrom(String text) {
    final String folder = _npc ? npcFolderSlug(text) : slug(text, fallback: '');
    return folder.isEmpty && !(_npc && normalizeNpcFolder(text).isEmpty) ? null : folder;
  }

  void moveTo(String next) {
    folder = next;
    if (typedId case final String id) typedId = _join(_localOf(id));
  }

  String _folderOf(String id) {
    if (_npc) return npcFolderOf(id);
    if (kind == DocumentKind.animation) return id.contains('/') ? id.substring(0, id.lastIndexOf('/')) : '';
    return namespacedKind(kind) && id.contains(':') ? id.substring(0, id.indexOf(':')) : '';
  }

  String _localOf(String id) {
    final String folder = _folderOf(id);
    return folder.isEmpty ? id : id.substring(folder.length + 1);
  }

  String _join(String local) {
    if (_npc) return npcIdIn(folder, local);
    if (kind == DocumentKind.animation) return '${copyOf == null ? rig ?? 'local:rig' : folder}/$local';
    return namespacedKind(kind) ? '${folder.isEmpty ? 'local' : folder}:$local' : local;
  }

  String get id => (typedId ?? freeId(_join(slug(name, fallback: _fallback)), _taken)).trim();

  String get _fallback => switch (kind) {
        DocumentKind.behavior => template.name,
        DocumentKind.animation => motion == AnimationStarter.empty ? 'animation' : motion.name,
        DocumentKind.textAnimation => 'blink',
        _ => kind.wireName,
      };

  void typeId(String next) {
    typedId = next;
    if (hasFolder && validDocumentId(kind, next.trim())) folder = _folderOf(next.trim());
  }

  /// Why the file cannot get its id, or null.
  String? get idProblem => fixedIdKinds.contains(kind) ? null : _editor.actions.idProblem(kind, id);

  // Making it.

  DocumentChange _new(DocumentKind kind, String id, Object? json) => DocumentChange(kind, id, prettyJson(json), path: newDocumentPath(kind, id));

  JsonMap _json(DocumentKind kind, String? id) => asMap(id == null ? null : _store.document(kind, id)?.json);

  /// Makes the file and answers its id. Throws [NotMade] with the reason.
  Future<String> make() async {
    final List<DocumentChange> changes = await prepare();
    final String id = changes.first.id;
    await _store.commit(documents: changes, label: step(id));
    if (_store.document(kind, id) == null) throw NotMade('id', 'Not created: ${_store.problem ?? 'the workspace changed'}. Press Create again.');
    return id;
  }

  /// The edits that make the file, itself first. Throws [NotMade] with the
  /// reason.
  Future<List<DocumentChange>> prepare() async {
    final String id = only ?? this.id;
    if (_npc && name.trim().isEmpty) throw const NotMade('name', 'Give the NPC a name.');
    if (idProblem case final String refused) throw NotMade('id', refused);
    final List<DocumentChange> changes = copyOf == null ? await _changes(id) : _copy(id);
    if (_nameProblem(changes.first) case final String refused) throw NotMade('name', refused);
    return changes;
  }

  /// What the undo button calls the step that makes [id].
  String step(String id) => copyOf == null ? 'create ${_label(id)}' : 'duplicate ${_editor.actions.nameOf(kind, copyOf!.id)}';

  /// What [made] says against the name, in the words of its form.
  String? _nameProblem(DocumentChange made) {
    final String typed = name.trim();
    if (typed.isEmpty) return null;
    final AnimusDocument checked = validateSource(DocumentLocation(made.kind, made.id), made.path!, made.source!, _store.schemas);
    for (final Diagnostic each in checked.diagnostics) {
      final Object? value = readIn(checked.json, parseJsonPath(each.path) ?? const <JsonStep>[]);
      if (each.severity == DiagnosticSeverity.error && value is String && value.trim() == typed) return rowSentence(each, advanced: _editor.advanced);
    }
    return null;
  }

  String _label(String id) => plainName(name) ?? idWords(id);

  Future<List<DocumentChange>> _changes(String id) async => switch (kind) {
        DocumentKind.npc => <DocumentChange>[_new(kind, id, await _character(id))],
        DocumentKind.behavior => await _behavior(id),
        DocumentKind.pack => <DocumentChange>[_new(kind, id, newPack(id, name: name, description: description))],
        DocumentKind.group => <DocumentChange>[_new(kind, id, newGroup(id))],
        DocumentKind.route => <DocumentChange>[_new(kind, id, newRoute(origin: _point(start), mode: moves))],
        DocumentKind.shop => <DocumentChange>[_new(kind, id, shopFromTemplate(shopTemplate, id, title: name, chest: shopTemplate == ShopTemplate.chest ? _chest() : null))],
        DocumentKind.quest => <DocumentChange>[
            _new(kind, id, <String, Object?>{
              ...newQuest(id, title: name),
              if (giver case final String npc) 'givers': <String>[NpcIds.of(_store).idOf(npc)],
            })
          ],
        DocumentKind.inventory || DocumentKind.menu || DocumentKind.hologram => <DocumentChange>[_new(kind, id, newGuiDocument(kind, id, title: name))],
        DocumentKind.rig => <DocumentChange>[_new(kind, id, newRig(id, starter: rigStarter, bodyShown: bodyShown))],
        DocumentKind.animation => _animation(id),
        DocumentKind.textAnimation => <DocumentChange>[_new(kind, id, newTextAnimation(frames: _frames, intervalMs: frameTime.round().clamp(50, 600000)))],
        DocumentKind.presets => <DocumentChange>[_new(kind, id, newPresets())],
        DocumentKind.serverBehaviors => <DocumentChange>[_new(kind, id, newServerBehaviors(serverBehaviors))],
        DocumentKind.skin || DocumentKind.recording => throw StateError('${kind.label} are not made here'),
      };

  List<String> get _frames {
    final List<String> lines = <String>[
      for (final String line in frames.split('\n'))
        if (line.trim().isNotEmpty) line,
    ];
    return lines.isEmpty ? const <String>['Hello'] : lines;
  }

  static (double, double, double) _point(List<double?> at) => (at[0] ?? 0, at[1] ?? 64, at[2] ?? 0);

  /// The behaviors that run on the server and that a new list starts with.
  List<String> get serverBehaviors => <String>[
        for (final AnimusDocument each in _store.workspace?.documents ?? const <AnimusDocument>[])
          if (each.kind == DocumentKind.behavior && asMap(each.json)['server'] == true) each.id,
      ];

  Future<JsonMap> _character(String id) async {
    final LiveSession? session = _editor.session;
    // A server that is slow to say only delays Create a little. The NPC then
    // starts on the ground.
    final NpcSpot? player = session == null || !session.online ? null : await session.adminSpot().timeout(const Duration(seconds: 4), onTimeout: () => null);
    final NpcSpot place = newNpcPlace(world: world, admin: player, ground: player == null ? await _ground(world) : null);
    return newNpc(
      NpcSeed(name: name, type: body, group: npcFolderOf(id), id: npcLocalIdOf(id), world: place.world, x: place.x, y: place.y, z: place.z, yaw: place.yaw, owner: session?.connection.token?.admin),
      uuid: uuid,
    );
  }

  static Future<int?> _ground(String world) async {
    final TerrainClient? client = TerrainLink.client;
    if (client == null) return null;
    try {
      final TerrainSurfaceTile? tile = await client.surface(world, 0, 0).timeout(const Duration(seconds: 3));
      final TerrainColumn? column = TerrainSpot(tile, null).column(0, 0);
      return column == null ? null : terrainSurfaceStand(column);
    } on Object {
      return null;
    }
  }

  /// The NPC as the workspace has it, read from the server when need be.
  Future<void> _load(String npc, String field) async {
    if (_store.document(DocumentKind.npc, npc) != null) return;
    final LiveSession? session = _editor.session;
    if (session != null && session.online) await session.ensureLoaded(<DocumentRef>[DocumentRef(DocumentKind.npc, npc)]);
    if (_store.document(DocumentKind.npc, npc) == null) throw NotMade(field, '${_editor.actions.nameOf(DocumentKind.npc, npc)} is not loaded from the server.');
  }

  Future<List<DocumentChange>> _behavior(String id) async {
    if (template == BehaviorTemplate.shop && shop == null) throw const NotMade('shop', 'Pick the shop it opens.');
    final String? npc = template == BehaviorTemplate.server ? null : this.npc;
    if (npc != null) await _load(npc, 'npc');
    final JsonMap position = asMap(_json(DocumentKind.npc, npc)['position']);
    final AnimusDocument? listed = template == BehaviorTemplate.server ? _store.document(DocumentKind.serverBehaviors, DocumentKind.serverBehaviorsId) : null;
    return <DocumentChange>[
      _new(kind, id, behaviorFromTemplate(template, id, shop: shop, origin: (asDouble(position['x']) ?? 0, asDouble(position['y']) ?? 64, asDouble(position['z']) ?? 0))),
      // A server behavior runs only once the list of them names it.
      if (listed != null)
        DocumentChange.update(DocumentKind.serverBehaviors, listed.id, (Object? latest) {
          final JsonMap json = asMap(latest);
          return <String, Object?>{...json, 'behaviors': <Object?>[...asList(json['behaviors']), id]};
        }),
      if (npc != null)
        DocumentChange.update(DocumentKind.npc, npc, (Object? latest) {
          final JsonMap json = asMap(latest);
          return <String, Object?>{...json, 'behaviors': <Object?>{...asList(json['behaviors']), id}.toList()};
        }),
    ];
  }

  ChestShopSeed _chest() {
    final String? who = owner?.trim().toLowerCase();
    if (who == null || who.isEmpty) throw const NotMade('owner', 'Pick the owner.');
    if (!_uuid.hasMatch(who)) throw const NotMade('owner', 'Use a player UUID.');
    final (double x, double y, double z) = _point(chest);
    return ChestShopSeed(owner: who, ownerName: _editor.names.sources.players[who], world: world, x: x.floor(), y: y.floor(), z: z.floor(), kind: shopKind);
  }

  List<DocumentChange> _animation(String id) {
    final String? rig = this.rig;
    if (rig == null) throw const NotMade('rig', 'Animations need a rig.');
    if (_store.document(DocumentKind.rig, rig) == null) throw NotMade('rig', '${_editor.actions.nameOf(DocumentKind.rig, rig)} is not loaded from the server.');
    return <DocumentChange>[
      _new(kind, id, newRigAnimation(id, rig, _json(DocumentKind.rig, rig), starter: motion, durationTicks: length.round().clamp(1, 1200), loop: loop)),
      ..._listedIn(rig, id),
    ];
  }

  /// The rig names its animations, so that behaviors can play them.
  static final RegExp _playable = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');

  List<DocumentChange> _listedIn(String rig, String id) {
    final String name = id.substring(id.lastIndexOf('/') + 1);
    final AnimusDocument? document = _store.document(DocumentKind.rig, rig);
    if (document == null || !_playable.hasMatch(name) || asMap(asMap(document.json)['animations']).containsKey(name)) return const <DocumentChange>[];
    return <DocumentChange>[
      DocumentChange.update(DocumentKind.rig, rig, (Object? latest) {
        final JsonMap json = asMap(latest);
        return <String, Object?>{...json, 'animations': <String, Object?>{...asMap(json['animations']), name: id}};
      }),
    ];
  }

  // A copy.

  List<DocumentChange> _copy(String id) {
    final AnimusDocument original = copyOf!;
    final Object? json = original.json;
    if (json is! JsonMap) return <DocumentChange>[DocumentChange(kind, id, original.source, path: newDocumentPath(kind, id))];
    final String name = this.name.trim();
    final JsonMap copy = _npc ? npcCopy(json, name: name, id: id) : asMap(rewriteIdentity(kind, json, id, fresh: true));
    // Only where the name stands in the file. The others go by their id.
    final String? key = switch (kind) {
      DocumentKind.shop || DocumentKind.quest || DocumentKind.inventory => 'title',
      DocumentKind.pack => 'name',
      _ => null,
    };
    if (key != null && name.isNotEmpty) copy[key] = name;
    return <DocumentChange>[
      _new(kind, id, copy),
      if (kind == DocumentKind.animation && asString(copy['rig']) != null) ..._listedIn(asString(copy['rig'])!, id),
    ];
  }
}
