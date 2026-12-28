/// Which behaviors the server lets the editor apply only with the Run
/// commands permission (`apply:commands`), as `EditorCommandGuard` decides:
/// a privileged capability such as `animus:command`, `animus:give-item`,
/// and quest steps that can pay rewards. The server's own answers are in
/// `schema/fixtures/preview/command-scope.json`. A behavior that shares flags
/// with a raw-text behavior needs it too; only the server knows those.
library;

import '../gui/gui_json.dart';
import 'completion_catalog.dart';

/// The capabilities the catalog marks privileged, always with `animus:command`.
Set<String> privilegedCapabilities(CompletionCatalog catalog) => <String>{
      'animus:command',
      for (final CapabilitySpec spec in catalog.capabilities)
        if (spec.privileged) spec.id,
    };

/// The server's reasons, the one it names first at the front.
const List<String> _reasons = <String>['runs commands', 'creates items', "pays a quest's rewards"];

/// Why applying step [node] needs Run commands, in the server's words, or null.
String? stepNeedsCommands(JsonMap node, Set<String> privileged) {
  final String? capability = asString(node['capability']);
  if (capability == null) return null;
  if (privileged.contains(capability)) return _reasons[0];
  if (capability == 'animus:give-item') return _reasons[1];
  final bool pays = switch (capability) {
    'animus:advance-quest' || 'animus:set-quest-state' || 'animus:advance-quest-state' => true,
    'animus:complete-quest' => !_off(node, 'rewards', absent: false),
    'animus:start-quest' => !_off(node, 'force', absent: true),
    _ => false,
  };
  return pays ? _reasons[2] : null;
}

/// Why applying behavior [json] needs Run commands, or null: the first of the
/// server's reasons that any object of the file gives.
String? behaviorNeedsCommands(Object? json, Set<String> privileged) {
  final Set<String> found = <String>{};
  void visit(Object? value) {
    if (value is Map<String, Object?>) {
      final String? why = stepNeedsCommands(value, privileged);
      if (why != null) found.add(why);
      value.values.forEach(visit);
    } else if (value is List<Object?>) {
      value.forEach(visit);
    }
  }

  visit(json);
  return _reasons.where(found.contains).firstOrNull;
}

/// Whether boolean argument [key] is surely false: written false, or left out
/// when [absent] means false, and no part of it filled when the step runs.
bool _off(JsonMap node, String key, {required bool absent}) {
  for (final String field in const <String>['bindings', 'expressions', 'templates']) {
    if (!node.containsKey(field)) continue;
    final Object? slots = node[field];
    if (slots is! Map<String, Object?> || slots.keys.any((String pointer) => pointer == '/$key' || pointer.startsWith('/$key/'))) return false;
  }
  final JsonMap arguments = asMap(node['arguments']);
  if (!arguments.containsKey(key)) return absent;
  return arguments[key] == false;
}
