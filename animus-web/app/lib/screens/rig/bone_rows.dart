import '../../logic/rig_edit.dart';

/// A bone in the tree: its [at] in the file, how deep it hangs, and whether
/// others hang from it.
typedef BoneRow = ({String id, int at, int depth, bool holds, JsonMap bone});

/// The bones with each one's children under it, by the order of the file. The
/// children of a [folded] one are left out. A bone whose parent is not there,
/// or that hangs in a circle, stands at the origin.
List<BoneRow> boneRows(JsonMap rig, {Set<String> folded = const <String>{}}) {
  final List<JsonMap> bones = bonesOf(rig);
  final Set<String> known = <String>{for (final JsonMap each in bones) '${each['id']}'};
  final Map<String?, List<int>> under = <String?, List<int>>{};
  for (final (int at, JsonMap bone) in bones.indexed) {
    final String? parent = parentOf(bone);
    (under[known.contains(parent) ? parent : null] ??= <int>[]).add(at);
  }
  final List<BoneRow> rows = <BoneRow>[];
  final Set<int> done = <int>{};
  void add(int at, int depth, {required bool shown}) {
    if (!done.add(at)) return;
    final JsonMap bone = bones[at];
    final String id = '${bone['id']}';
    final List<int> children = under[id] ?? const <int>[];
    if (shown) rows.add((id: id, at: at, depth: depth, holds: children.isNotEmpty, bone: bone));
    for (final int child in children) {
      add(child, depth + 1, shown: shown && !folded.contains(id));
    }
  }

  for (final int at in under[null] ?? const <int>[]) {
    add(at, 0, shown: true);
  }
  for (int at = 0; at < bones.length; at++) {
    add(at, 0, shown: true);
  }
  return rows;
}

const Map<String, String> visualNames = <String, String>{'none': 'None', 'item': 'Item', 'block': 'Block', 'text': 'Text'};

/// The kind of thing a bone shows, "none" for one that only moves others.
String visualOf(JsonMap bone) => switch (bone['visual']) {
      final Map<String, Object?> visual when visualNames.containsKey(visual['type']) => visual['type']! as String,
      _ => 'none',
    };

/// The slots of the equipment, by the names in the file.
const Map<String, String> socketSlots = <String, String>{
  'main_hand': 'Main hand',
  'off_hand': 'Off hand',
  'head': 'Head',
  'chest': 'Chest',
  'legs': 'Legs',
  'feet': 'Feet',
  'body': 'Body',
  'saddle': 'Saddle',
};
