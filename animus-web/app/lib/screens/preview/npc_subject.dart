import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/inspect/behavior_facts.dart' show samplePlayerName;
import '../../logic/motion/place.dart';
import '../../logic/npc/group_model.dart';
import '../../logic/npc/mount_seat.dart';
import '../../logic/npc/npc_appearance.dart' show bodyLabel, bodySettingsTypes;
import '../../logic/npc/npc_paths.dart' show npcLocalIdOf;
import '../../logic/npc/route_model.dart' show navigationModule;
import '../../logic/recording/recording_route.dart' show recordingPathOf;
import '../../logic/rig_sampler.dart' show Clip;
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_seat.dart' show npcBodySize;
import '../../mc/theatre/npc_theatre.dart' show NpcTheatre;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey, jsonEquals;
import '../../state/live_session.dart' show DocumentRef;
import '../../state/workspace_repository.dart';

/// The fields that the figure is drawn from.
const List<String> _drawn = <String>[
  'type', 'disguise', 'name', 'skin', 'equipment', 'hologram', 'nameplate', 'pose', 'position', 'armorStand', //
  'attributes', 'glowing', 'teamColor', 'baby', 'spawned', 'rig', 'uuid',
];

/// One NPC as a preview shows it: its values over those of its trait groups,
/// and the files they name.
final class NpcSubject {
  /// [group] is a trait group that is being edited, by its id. [npcOf] gives
  /// the file of an NPC by its id, for the one it rides.
  factory NpcSubject(String id, JsonMap own, WorkspaceSnapshot? files, {(String, JsonMap)? group, String? Function(String id)? npcOf}) {
    final List<DocumentRef> missing = <DocumentRef>[];
    AnimusDocument? find(DocumentKind kind, String? id) {
      if (id == null || id.isEmpty || files == null) return null;
      final AnimusDocument? found = files.document(kind, id);
      if (found == null) missing.add(DocumentRef(kind, id));
      return found;
    }

    final Map<String, JsonMap> groups = <String, JsonMap>{
      for (final String each in npcGroups(own))
        if (find(DocumentKind.group, each)?.json case final JsonMap values) each: values,
      if (group != null) group.$1: group.$2,
    };
    final JsonMap json = effectiveNpc(own, groups)?.json ?? own;
    final AnimusDocument? rig = find(DocumentKind.rig, asString(asMap(json['rig'])['id']));
    final JsonMap modules = asMap(json['modules']), riding = asMap(modules[mountModuleKey]);
    NpcSubject? mount;
    String? rides;
    if (npcOf != null && riding.isNotEmpty && riding['enabled'] != false) {
      final String? vehicle = asString(riding['vehicle']), entity = asString(riding['entity']);
      final String? file = vehicle == null ? null : npcOf(vehicle);
      if (file != null && file != id) {
        final AnimusDocument? carrier = find(DocumentKind.npc, file);
        if (carrier != null) mount = NpcSubject(file, asMap(carrier.json), files);
        missing.addAll(mount?.missing ?? const <DocumentRef>[]);
        rides = guiPlainText(asString(mount?.json['name']) ?? vehicle!);
      } else if (entity != null) {
        final NpcSubject body = NpcSubject(entity, <String, Object?>{
          'type': entity,
          'nameplate': const <String, Object?>{'visible': false},
          'position': json['position'],
        }, null);
        if (npcBodySize(body.look) != null) mount = body;
        rides = isEntityUuid(entity) ? 'an entity' : bodyLabel(entity);
      }
    }
    return NpcSubject._(
      id: id,
      json: json,
      skin: find(DocumentKind.skin, asString(json['skin'])),
      rig: rig,
      animations: rig == null
          ? const <AnimusDocument>[]
          : <AnimusDocument>[
              for (final AnimusDocument each in files!.documents)
                if (each.kind == DocumentKind.animation && asMap(each.json)['rig'] == rig.id) each,
            ],
      route: _route(asMap(modules[navigationModule]), find),
      skinFromName: _on(modules, 'animus:skin', 'fromName'),
      mirrors: (
        skin: _on(modules, 'animus:mirror', 'skin', fallback: true),
        name: _on(modules, 'animus:mirror', 'name'),
        equipment: _on(modules, 'animus:mirror', 'equipment'),
      ),
      files: files,
      missing: missing,
      mount: mount,
      rides: rides,
    );
  }

  /// Whether [key] of an enabled [module] is set.
  static bool _on(JsonMap modules, String module, String key, {bool fallback = false}) => switch (modules[module]) {
    final JsonMap own =>
      own['enabled'] != false &&
          switch (own[key]) {
            final bool value => value,
            _ => fallback,
          },
    _ => false,
  };

  NpcSubject._({
    required this.mount,
    required this.rides,
    required this.id,
    required this.json,
    required this.skin,
    required this.rig,
    required this.animations,
    required this.route,
    required this.skinFromName,
    required this.mirrors,
    required this.files,
    required this.missing,
  });

  final String id;

  /// The values the server runs.
  final JsonMap json;
  final AnimusDocument? skin, rig;

  /// Those of [rig].
  final List<AnimusDocument> animations;

  final Map<String, Clip?> _clips = <String, Clip?>{};

  /// Its animation [id]; null for one that is not there or cannot be read.
  Clip? clip(String id) => _clips.putIfAbsent(id, () {
    final Object? json = animations.where((AnimusDocument each) => each.id == id).firstOrNull?.json;
    try {
      return json is JsonMap ? Clip.fromJson(json) : null;
    } on Object {
      // Its own file says what is wrong with it.
      return null;
    }
  });

  /// Where it walks: its own points, a route file, or the path of a
  /// recording.
  final JsonMap? route;

  /// It wears the skin of the account its name is.
  final bool skinFromName;

  /// What each player sees of themselves on it (`animus:mirror`).
  final ({bool skin, bool name, bool equipment}) mirrors;
  final WorkspaceSnapshot? files;

  /// Files it names that are not read yet, or are not here.
  final List<DocumentRef> missing;

  /// What carries it: another NPC, or a body like the entity it looks for.
  final NpcSubject? mount;

  /// What it rides in words, drawn or not.
  final String? rides;

  /// The hologram that hangs over it instead of at its own place, and where
  /// from its feet (`GuiBinding.Hologram`).
  late final ({String id, JsonMap json, Place? offset})? hologram = () {
    final JsonMap bound = asMap(asMap(asMap(json['modules'])['animus:gui'])['hologram']);
    final String id = asString(bound['id']) ?? '';
    return switch (files?.document(DocumentKind.hologram, id)?.json) {
      final JsonMap file => (id: id, json: file, offset: NpcTheatre.placeOf(bound['offset'])),
      _ => null,
    };
  }();

  /// Whether a quest of the workspace is taken from it.
  late final bool offers = () {
    final String local = asString(json['id']) ?? npcLocalIdOf(id);
    return files?.documents.any((AnimusDocument each) => each.kind == DocumentKind.quest && asList(asMap(each.json)['givers']).contains(local)) ?? false;
  }();

  /// The player who looks holds and wears nothing.
  late final NpcLook look = NpcLook.fromDefinition(<String, Object?>{
    ...json,
    if (mirrors.name) 'name': samplePlayerName,
    if (mirrors.equipment) 'equipment': null,
  });
  String? get uuid => asString(json['uuid']);
  JsonMap get _position => asMap(json['position']);
  String? get world => mount?.world ?? asString(_position['world']);
  bool get spawned => json['spawned'] == true;

  /// Where its file has it, or what it rides.
  late final (double, double, double) home = mount?.home ?? (asDouble(_position['x']) ?? 0, asDouble(_position['y']) ?? 0, asDouble(_position['z']) ?? 0);

  static JsonMap? _route(JsonMap navigation, AnimusDocument? Function(DocumentKind kind, String? id) find) {
    if (navigation['enabled'] != true) return null;
    if (asString(navigation['recording']) case final String recording) return recordingPathOf(find(DocumentKind.recording, recording)?.json);
    if (asString(navigation['route']) case final String route) {
      return switch (find(DocumentKind.route, route)?.json) {
        final JsonMap json => json,
        _ => null,
      };
    }
    return navigation;
  }

  /// Whether [other] looks the same, so that typing in a field the figure
  /// does not show draws nothing.
  bool looksLike(NpcSubject other) =>
      other.id == id &&
      identical(other.skin, skin) &&
      identical(other.rig, rig) &&
      identical(other.files?.resources, files?.resources) &&
      other.skinFromName == skinFromName &&
      other.mirrors == mirrors &&
      other.offers == offers &&
      other.animations.length == animations.length &&
      animations.indexed.every(((int, AnimusDocument) each) => identical(other.animations[each.$1], each.$2)) &&
      jsonEquals(other.route, route) &&
      identical(other.hologram?.json, hologram?.json) &&
      other.hologram?.offset == hologram?.offset &&
      (mount == null ? other.mount == null : other.mount != null && mount!.looksLike(other.mount!)) &&
      <String>[..._drawn, ...bodySettingsTypes.keys].every((String field) => jsonEquals(other.json[field], json[field]));

  @override
  String toString() => documentKey(DocumentKind.npc, id);
}
