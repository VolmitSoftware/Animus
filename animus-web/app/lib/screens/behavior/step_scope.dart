import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_operands.dart' show literalFor;
import '../../logic/inspect/behavior_steps.dart';
import '../../logic/inspect/completion_catalog.dart';
import '../../logic/suggest/field_profile.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show jsonEquals;
import 'step_place.dart';

/// What the rows of one behavior share: the file, what its steps can be, and
/// the edits that move whole steps.
final class StepScope {
  StepScope(this.file, this.group, {this.plain = false});

  final FileContext file;

  /// Values are written as they are, and never filled while a step runs.
  final bool plain;

  /// The lists of steps that take rows of each other.
  final WorkDragGroup group;

  late final CompletionCatalog catalog = file.editor.names.schemas.catalog;
  late final JsonMap document = asMap(file.whole.document.json);
  late final JsonMap variables = asMap(document['variables']);
  late final List<String> routines = asMap(document['routines']).keys.toList();
  late final bool server = document['server'] == true;
  late final String? entry = asString(document['entry']);

  /// What every row reads besides its own step, compared with `==`.
  late final Object inputs = (file.key, JsonPart(variables), routines.join('\n'), entry, server, file.advanced, file.phone, identityHashCode(catalog), copiedStep);

  /// The scope of a callback that was kept while others wrote the file.
  StepScope get latest => StepScope(file.latest, group, plain: plain);

  final Map<String?, BehaviorNames> _names = <String?, BehaviorNames>{};

  /// The names that expressions in [routine] can read.
  BehaviorNames namesIn(String? routine) => _names[routine] ??= BehaviorNames(
        scope: behaviorScope(document, catalog, routine: routine),
        variableScopes: <String, String>{
          for (final MapEntry<String, Object?> each in variables.entries)
            if (asString(asMap(each.value)['scope']) case final String scope) each.key: scope,
        },
      );

  /// The names at [path], which lies in one of the routines.
  BehaviorNames namesAt(String path) {
    final List<JsonStep> steps = pathSteps(path);
    return namesIn(steps.length > 1 && steps.first == 'routines' && steps[1] is String ? steps[1] as String : null);
  }

  String nameOf(DocumentKind kind, String id) => file.editor.actions.nameOf(kind, id);

  /// Changes the behavior as one step of Undo that says [label].
  void change(String label, JsonMap Function(JsonMap latest) edit) {
    final FileContext now = file.latest.whole;
    now.edit(r'$', edit(asMap(now.document.json)), step: label);
  }

  /// Puts [next] in the place of the step at [path]. The first of its settings
  /// that is still empty takes the focus with [field].
  void replace(String path, JsonMap next, String label, {String? field, JsonMap declares = const <String, Object?>{}}) {
    if (field != null) file.whole.expect('$path$field');
    change(label, (JsonMap latest) {
      final JsonMap base = declares.isEmpty ? latest : <String, Object?>{...latest, 'variables': <String, Object?>{...asMap(latest['variables']), ...declares}};
      return asMap(writeIn(base, pathSteps(path), next));
    });
  }

  /// Declares a variable of [type] and writes its name at [path].
  void declare(String path, String type, {String? name}) {
    final JsonMap declared = latest.variables;
    final String free = uniqueName(name ?? variableBase(type), declared.keys);
    change('add variable $free', (JsonMap latest) => asMap(writeIn(<String, Object?>{
          ...latest,
          'variables': <String, Object?>{...asMap(latest['variables']), free: <String, Object?>{'type': type, 'initial': literalFor(type)}},
        }, pathSteps(path), free)));
  }

  /// A new step of [type], or one that does or checks [capability], put in
  /// front of the one at [index]. It opens and takes the focus.
  void add(StepPlace place, int index, String type, {String? capability}) {
    final StepScope now = latest;
    JsonMap node = defaultNode(type, now.catalog, routine: now.entry ?? now.routines.firstOrNull, variables: now.variables, server: now.server);
    if (capability != null && node['capability'] != capability) node = changeCapability(node, capability, now.catalog);
    final JsonMap needed = variablesForNewNode(type, now.variables);
    final JsonMap base = needed.isEmpty ? now.document : <String, Object?>{...now.document, 'variables': <String, Object?>{...now.variables, ...needed}};
    final JsonMap next = place.insert(base, index, node);
    now._put(next, 'add ${stepName(node)}', node, field: true);
  }

  void paste(StepPlace place, int index) {
    final CopiedStep? copied = copiedStep;
    if (copied == null) return;
    final StepScope now = latest;
    now._put(place.paste(now.document, index, copied), 'paste ${copied.name}', copied.node);
  }

  void copy(Object? node) {
    final CopiedStep copied = copyStep(latest.document, node, catalog);
    // The buttons that add a step offer it from now on.
    file.editor.view.change(() => copiedStep = copied);
    file.editor.toasts.say('Copied ${copied.name}');
  }

  void duplicate(StepPlace place, int index) {
    final StepScope now = latest;
    final List<Object?> steps = place.read(now.document);
    if (index >= steps.length) return;
    final JsonMap twin = asMap(deepCopy(steps[index]));
    now._put(place.insert(now.document, index + 1, twin), 'duplicate ${stepName(twin)}', twin);
  }

  void remove(StepPlace place, int index) {
    final StepScope now = latest;
    final List<Object?> steps = place.read(now.document);
    if (index >= steps.length) return;
    final String name = stepName(steps[index]);
    now.file.whole.edit(r'$', place.remove(now.document, index), step: 'delete $name');
    final int inside = stepsInside(steps[index], catalog);
    file.editor.toasts.undoable(inside == 0 ? 'Deleted $name' : 'Deleted $name and ${inside == 1 ? 'the step' : 'the $inside steps'} in it');
  }

  void move(StepPlace from, int index, StepPlace into, int to) {
    final StepScope now = latest;
    final List<Object?> steps = from.read(now.document);
    if (index >= steps.length) return;
    final JsonMap? next = moveBetween(now.document, from, index, into, to);
    if (next == null) return;
    now._put(next, 'move ${stepName(steps[index])}', asMap(steps[index]));
  }

  /// Writes [next] and leads to [node], which stands in it now. With [field]
  /// its first setting takes the focus, and is no problem until it is left.
  void _put(JsonMap next, String label, JsonMap node, {bool field = false}) {
    final String? path = _pathOf(next, node);
    if (path != null) {
      final String? first = field ? firstSetting(node, catalog) : null;
      if (first == null) {
        file.editor.reveal.ask(file.kind, file.id, path, expected: true);
      } else {
        file.whole.expect('$path$first');
      }
    }
    file.whole.edit(r'$', next, step: label);
  }

  /// Where the very object [node] stands.
  static String? _pathOf(Object? value, Object node, [String at = r'$']) {
    if (identical(value, node)) return at;
    if (value is Map<String, Object?>) {
      for (final MapEntry<String, Object?> entry in value.entries) {
        if (_pathOf(entry.value, node, childPath(at, entry.key)) case final String found) return found;
      }
    } else if (value is List<Object?>) {
      for (final (int index, Object? item) in value.indexed) {
        if (_pathOf(item, node, indexPath(at, index)) case final String found) return found;
      }
    }
    return null;
  }

  /// The setting of [node] that somebody fills in first, below its path.
  static String? firstSetting(JsonMap node, CompletionCatalog catalog) {
    switch (node['type']) {
      case 'action' || 'condition' when node['capability'] is String:
        final CapabilitySpec? spec = catalog.capability(node['capability']! as String);
        final JsonMap arguments = asMap(node['arguments']);
        final String? key = spec?.arguments.where((argument) => arguments[argument.key] == '').firstOrNull?.key ?? spec?.firstToFill?.key;
        return key != null && arguments.containsKey(key) ? childPath('.arguments', key) : null;
      case 'condition' || 'while':
        return '.expression';
      case 'wait':
        return '.ticks';
      case 'repeat':
        return '.count';
      case 'foreach':
        return '.list';
      case 'set':
        return '.variable';
      case 'call':
        return '.routine';
    }
    return null;
  }
}

/// The first name that a new variable of [type] takes.
String variableBase(String type) => switch (type) {
      'boolean' => 'flag',
      'integer' || 'decimal' => 'count',
      'string' => 'text',
      'list' => 'items',
      'map' => 'table',
      _ => 'value',
    };

/// How many steps [node] holds, those in its steps as well.
int stepsInside(Object? node, CompletionCatalog catalog) {
  final JsonMap map = asMap(node);
  final String? type = asString(map['type']);
  int count = 0;
  void take(Object? child) {
    if (child is! Map<String, Object?>) return;
    if (child['type'] != 'sequence') count++;
    count += stepsInside(child, catalog);
  }

  for (final String key in nodeListFields(type, catalog)) {
    asList(map[key]).forEach(take);
  }
  for (final String key in nodeSlotFields(type, catalog)) {
    take(map[key]);
  }
  return count;
}

/// What was in [before] and is not in [after]: arguments with a value of their
/// own that a change took out, by their keys.
List<String> droppedArguments(JsonMap before, JsonMap after, CompletionCatalog catalog) {
  final JsonMap old = asMap(before['arguments']), now = asMap(after['arguments']);
  final JsonMap fresh = defaultArguments(catalog.capability(asString(before['capability'])));
  bool filled(JsonMap node, String key) => const <String>['bindings', 'expressions', 'templates'].any((String field) => asMap(node[field]).containsKey('/$key'));
  return <String>[
    for (final MapEntry<String, Object?> each in old.entries)
      if (!now.containsKey(each.key) && each.value != '' && (each.value != null || filled(before, each.key)) && !jsonEquals(each.value, fresh[each.key])) each.key,
  ];
}

/// What a row of steps takes for [path] as the place that is lit.
Object? litAt(FileContext file, String path) => file.editor.reveal.lit(file.kind, file.id, path);

/// The id of the place [path] of the open behavior.
String placeId(String path) => fieldId(path);
