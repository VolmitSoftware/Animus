import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/group_merge.dart' show mergeGroups;
import '../../logic/npc/group_model.dart';
import '../../logic/npc/npc_appearance.dart' show bodySettingsTypes;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';

const String playerBody = 'minecraft:player';

/// What counts for an NPC once its trait groups are laid under its own
/// values, for the tabs of its form. A trait group has only its own.
///
/// Equal while nothing that a group of settings reads from it has changed.
final class NpcValues {
  NpcValues(FileContext file) : this._(asMap(file.at(r'$')), file.kind == DocumentKind.group, _groupsOf(file), file.kind == DocumentKind.group ? _bodiesOf(file) : const <String>{});

  NpcValues._(this.own, this.isGroup, Map<String, JsonMap> groups, this.memberBodies)
      : merged = isGroup ? null : effectiveNpc(own, groups),
        _given = isGroup
            ? const <(String, JsonMap)>[]
            : <(String, JsonMap)>[
                for (final String id in npcGroups(own))
                  if (groups[id] case final JsonMap group) (id, asMap(group['values'])),
              ];

  static final Expando<Map<String, JsonMap>> _groups = Expando<Map<String, JsonMap>>('trait groups');

  static Map<String, JsonMap> _groupsOf(FileContext file) {
    final List<AnimusDocument> documents = file.store.workspace?.documents ?? const <AnimusDocument>[];
    return _groups[documents] ??= workspaceGroups(documents);
  }

  static final Expando<Map<String, Set<String>>> _bodies = Expando<Map<String, Set<String>>>('bodies of members');

  static Set<String> _bodiesOf(FileContext file) {
    final List<AnimusDocument> documents = file.store.workspace?.documents ?? const <AnimusDocument>[];
    final Map<String, Set<String>> bodies = _bodies[documents] ??= <String, Set<String>>{};
    return bodies[file.id] ??= <String>{
      for (final AnimusDocument each in documents)
        if (each.kind == DocumentKind.npc && npcGroups(asMap(each.json)).contains(file.id)) asString(asMap(each.json)['type']) ?? playerBody,
    };
  }

  /// The bodies of the members of a trait group. Empty for an NPC.
  final Set<String> memberBodies;

  /// Whether a setting that only some bodies have does something: for an NPC
  /// its form shows what counts, and a trait group needs a member with such a
  /// body, once it has members.
  bool reaches(bool Function(String body) has) => memberBodies.isEmpty || memberBodies.any(has);

  /// The values that the file itself has.
  final JsonMap own;

  /// The file is a trait group.
  final bool isGroup;

  /// Null for a trait group and for an NPC without one.
  final NpcEffective? merged;

  /// The values of its trait groups, the first one first.
  final List<(String, JsonMap)> _given;

  /// The values that count.
  JsonMap get json => merged?.json ?? own;

  /// The body that the form is for. A trait group has none, so what it sets
  /// says which one it is made for.
  late final String body = _body();

  String _body() {
    final String? type = asString(own['type']);
    if (type != null && type.isNotEmpty) return type;
    if (!isGroup) return playerBody;
    for (final MapEntry<String, String> each in bodySettingsTypes.entries) {
      if (own.containsKey(each.key)) return each.value;
    }
    return own.containsKey('armorStand') ? 'minecraft:armor_stand' : playerBody;
  }

  late final JsonMap _shared = _given.isEmpty
      ? const <String, Object?>{}
      : mergeGroups(<String, Object?>{'uuid': own['uuid']}, <JsonMap>[for (final (String id, JsonMap values) in _given) <String, Object?>{'id': id, 'values': values}]).effective;

  static Object? _in(JsonMap json, List<String> steps) {
    Object? value = json;
    for (final String step in steps) {
      if (value is! Map<String, Object?>) return null;
      value = value[step];
    }
    return value;
  }

  /// The value that counts at [steps].
  Object? at(List<String> steps) => _in(json, steps);

  /// The value that its trait groups give at [steps], also when the NPC has
  /// one of its own.
  Object? shared(List<String> steps) => _in(_shared, steps);

  /// The trait group that gives the value of [shared].
  String? giver(List<String> steps) {
    for (final (String id, JsonMap values) in _given.reversed) {
      if (_in(values, steps) != null || steps.length == 1 && steps.single == 'skin' && values['skins'] != null) return id;
    }
    return null;
  }

  /// The trait group whose value counts at [path], such as `hologram.lines`,
  /// or null while the NPC has its own or nobody has one.
  String? from(String path) {
    final List<String> steps = path.split('.');
    return _in(own, steps) != null ? null : giver(steps);
  }

  /// The value that the group of [from] has.
  Object? inherited(String path) => from(path) == null ? null : shared(path.split('.'));

  /// The same for a module.
  String? moduleFrom(String module) => asMap(own['modules'])[module] != null ? null : giver(<String>['modules', module]);

  Object? moduleInherited(String module) => moduleFrom(module) == null ? null : shared(<String>['modules', module]);

  @override
  bool operator ==(Object other) => other is NpcValues && other.isGroup == isGroup && other.body == body && (merged == null) == (other.merged == null) && other.memberBodies.length == memberBodies.length && other.memberBodies.containsAll(memberBodies) && (merged == null || _same(other));

  bool _same(NpcValues other) =>
      JsonPart(other.merged!.json) == JsonPart(merged!.json) && JsonPart(other._shared) == JsonPart(_shared) && JsonPart(other.merged!.groups) == JsonPart(merged!.groups) && JsonPart(other.merged!.missing) == JsonPart(merged!.missing);

  @override
  int get hashCode => Object.hash(isGroup, body, merged?.json.length);
}
