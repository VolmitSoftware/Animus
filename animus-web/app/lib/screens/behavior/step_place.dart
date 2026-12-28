import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart' show insertItem, removeItem;
import '../../logic/inspect/behavior_steps.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;

/// Where steps stand in a behavior: a list of the file, or a field that takes
/// one step, such as the Yes of an If. On the page both are lists, as a field
/// with several steps holds them in a sequence.
final class StepPlace {
  const StepPlace.list(this.steps) : single = false;
  const StepPlace.single(this.steps) : single = true;

  /// The steps of the field at [field] in [document]: those of its sequence,
  /// or the one that stands there alone.
  factory StepPlace.of(JsonMap document, List<JsonStep> field) =>
      asMap(readIn(document, field))['type'] == 'sequence' ? StepPlace.list(<JsonStep>[...field, 'steps']) : StepPlace.single(field);

  final List<JsonStep> steps;
  final bool single;

  String get path => formatPath(steps);

  List<Object?> read(JsonMap document) {
    final Object? here = readIn(document, steps);
    return single ? <Object?>[?here] : asList(here);
  }

  /// The path of the step at [index].
  String at(int index) => single ? path : indexPath(path, index);
  List<JsonStep> stepsAt(int index) => single ? steps : <JsonStep>[...steps, index];

  /// An If can do without a No, and everything else needs its steps.
  bool get _optional => steps.last == 'else';

  /// [document] with [node] before the step at [index].
  JsonMap insert(JsonMap document, int index, Object? node) {
    if (!single) return asMap(writeIn(document, steps, insertItem(asList(readIn(document, steps)), index, node)));
    final Object? here = readIn(document, steps);
    if (here == null) return asMap(writeIn(document, steps, node));
    return asMap(writeIn(document, steps, <String, Object?>{
      'type': 'sequence',
      'steps': index == 0 ? <Object?>[node, here] : <Object?>[here, node],
    }));
  }

  /// [document] without the step at [index].
  JsonMap remove(JsonMap document, int index) => asMap(writeIn(
        document,
        steps,
        single ? (_optional ? null : <String, Object?>{'type': 'sequence', 'steps': <Object?>[]}) : removeItem(asList(readIn(document, steps)), index),
      ));

  /// [document] with [copied] after the step at [index], or first with -1.
  JsonMap paste(JsonMap document, int index, CopiedStep copied) => single ? pasteInto(document, steps, copied) : pasteStep(document, steps, index + 1, copied);

  @override
  bool operator ==(Object other) => other is StepPlace && other.single == single && other.path == path;

  @override
  int get hashCode => Object.hash(single, path);
}

bool _within(List<JsonStep> path, List<JsonStep> around) {
  if (path.length < around.length) return false;
  for (int at = 0; at < around.length; at++) {
    if (path[at] != around[at]) return false;
  }
  return true;
}

/// Whether the step at [index] of [from] can go into [into]: not into itself.
bool canMoveStep(StepPlace from, int index, StepPlace into) => !_within(into.steps, from.stepsAt(index)) && (from != into || !from.single);

/// [document] with the step at [index] of [from] before the step at [to] of
/// [into], counted while it still stands in its old place. Null when it would
/// go inside of itself.
JsonMap? moveBetween(JsonMap document, StepPlace from, int index, StepPlace into, int to) {
  if (!canMoveStep(from, index, into)) return null;
  if (!from.single && !into.single) return moveStep(document, from.steps, index, into.steps, to);
  final Object? node = readIn(document, from.stepsAt(index));
  // The old place holds this very object until the step stands in the new
  // one, as putting it there can move the old place.
  final JsonMap mark = <String, Object?>{'type': 'sequence', 'steps': <Object?>[]};
  final JsonMap marked = into.insert(asMap(writeIn(document, from.stepsAt(index), mark)), to, node);
  final List<JsonStep> left = _find(marked, mark, <JsonStep>[])!;
  final StepPlace place = left.last is int ? StepPlace.list(left.sublist(0, left.length - 1)) : StepPlace.single(left);
  return place.remove(marked, left.last is int ? left.last as int : 0);
}

List<JsonStep>? _find(Object? value, Object wanted, List<JsonStep> at) {
  if (identical(value, wanted)) return at;
  if (value is Map<String, Object?>) {
    for (final MapEntry<String, Object?> entry in value.entries) {
      if (_find(entry.value, wanted, <JsonStep>[...at, entry.key]) case final List<JsonStep> found) return found;
    }
  } else if (value is List<Object?>) {
    for (final (int index, Object? item) in value.indexed) {
      if (_find(item, wanted, <JsonStep>[...at, index]) case final List<JsonStep> found) return found;
    }
  }
  return null;
}

/// The id on the page of a step that stands alone in a field.
String singleId(StepPlace place) => 'at-${place.path}$_alone';

const String _alone = '#alone';

/// The place that [singleId] made [id] of, or null.
StepPlace? singleOf(String id) {
  if (!id.startsWith('at-') || !id.endsWith(_alone)) return null;
  final List<JsonStep>? steps = parseJsonPath(id.substring(3, id.length - _alone.length));
  return steps == null || steps.isEmpty ? null : StepPlace.single(steps);
}

/// The steps of a path that is known to be one.
List<JsonStep> pathSteps(String path) => parseJsonPath(path)!;
