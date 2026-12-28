import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/command_scope.dart';
import '../../logic/inspect/completion_catalog.dart';
import 'step_scope.dart';

/// What is worth knowing about the action or check of a step: it needs a
/// permission, or it cannot run here.
final class StepNotes {
  const StepNotes(this.sentences, {this.blocks = false});

  factory StepNotes.of(StepScope scope, JsonMap node) {
    final String? id = asString(node['capability']);
    if (id == null || id.isEmpty) return const StepNotes(<String>[]);
    final CapabilitySpec? spec = scope.catalog.capability(id);
    if (spec == null) return const StepNotes(<String>['From a module. The server checks it when you apply.']);
    final bool missing = !spec.available && spec.reason != offlineCatalogReason, npc = scope.server && spec.npcOnly;
    return StepNotes(<String>[
      if (missing) 'Not available on this server',
      if (npc) 'Needs an NPC, so a server behavior cannot run it',
      if (spec.privileged) 'Only for behaviors the server allows',
      if (stepNeedsCommands(node, privilegedCapabilities(scope.catalog)) != null) 'Needs the permission Run commands to apply',
    ], blocks: missing || npc);
  }

  final List<String> sentences;

  /// The step does not run as it is.
  final bool blocks;

  String? get text => sentences.isEmpty ? null : sentences.join('. ');

  Widget? get mark => sentences.isEmpty ? null : WorkMark(text!, tone: blocks ? WorkTone.warning : WorkTone.neutral, icon: blocks ? ArcaneIcon.triangleAlert : ArcaneIcon.info);
}
