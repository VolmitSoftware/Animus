import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/command_scope.dart';
import 'package:animus_editor/logic/inspect/inspect_schemas.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

void main() {
  final Set<String> privileged = privilegedCapabilities(InspectSchemas.embedded.catalog);

  test('should name why a behavior needs Run commands, as the server decides', () {
    comparePreview('command-scope', (PreviewCase entry) {
      final Set<String> all = <String>{...privileged, ...(entry.input['modules'] as List<Object?>? ?? const <Object?>[]).cast<String>()};
      return <String, Object?>{'why': behaviorNeedsCommands(entry.input['behavior'], all) ?? 'nothing'};
    });
  });

  test('should mark the step itself, not the steps around it', () {
    final JsonMap say = <String, Object?>{'type': 'action', 'capability': 'animus:say'};
    final JsonMap stage = <String, Object?>{'type': 'action', 'capability': 'animus:set-quest-state'};
    expect(stepNeedsCommands(stage, privileged), "pays a quest's rewards");
    expect(stepNeedsCommands(<String, Object?>{'type': 'sequence', 'steps': <Object?>[say, stage]}, privileged), isNull);
  });
}
