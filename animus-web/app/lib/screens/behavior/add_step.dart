import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/inspect/action_groups.dart';
import '../../logic/inspect/behavior_steps.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/inspect/completion_catalog.dart';
import '../../parts/pick/pick_field.dart';
import 'step_place.dart';
import 'step_scope.dart';

/// Before the type of a step in a list that has actions as well.
const String stepPrefix = 'step:';

/// Everything a step can be: each action by its name, then what decides and
/// repeats.
List<Pick<String>> stepPicks(StepScope scope) => <Pick<String>>[
      ..._capabilities(scope, 'action'),
      for (final String type in <String>[...flowTypes.where(scope.catalog.nodes.containsKey), ...scope.catalog.nodes.keys.where((String type) => type != 'action' && !flowTypes.contains(type))])
        Pick<String>('$stepPrefix$type', nodeLabel(type), group: 'Flow', words: <String>[...flowKeywords(type)]),
    ];

/// What an If can check.
List<Pick<String>> checkPicks(StepScope scope) => <Pick<String>>[
      ..._capabilities(scope, 'condition'),
      const Pick<String>('${stepPrefix}expression', 'An expression', group: 'Flow', words: <String>['compare', 'variable', 'count', 'expression']),
    ];

List<Pick<String>> _capabilities(StepScope scope, String kind) {
  final List<CapabilitySpec> all = <CapabilitySpec>[...scope.catalog.capabilitiesFor(kind, server: scope.server)]..sort((CapabilitySpec a, CapabilitySpec b) {
      final int group = actionGroupRank(actionGroup(a.id)).compareTo(actionGroupRank(actionGroup(b.id)));
      return group != 0 ? group : actionLabel(a.id).compareTo(actionLabel(b.id));
    });
  return <Pick<String>>[
    for (final CapabilitySpec each in all) Pick<String>(each.id, capabilityChoiceLabel(each), group: actionGroup(each.id), words: actionKeywords(each.id, each.description)),
  ];
}

final RegExp _module = RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$');

/// The id of an action or a check that only a module of the server knows.
String? typedCapability(String text) => _module.hasMatch(text) ? text : null;

/// The button at the end of a list that adds a step, or the copied one.
class AddStep extends StatelessWidget {
  const AddStep(this.scope, this.place, {required this.label, super.key});

  final StepScope scope;
  final StepPlace place;
  final String label;

  int get _end => place.read(scope.latest.document).length;

  @override
  Widget build(BuildContext context) => PickField<String>(
        label: label,
        adds: true,
        picks: () => stepPicks(scope),
        typed: typedCapability,
        acts: (String _) => <PickAct>[
          if (copiedStep case final CopiedStep copied) PickAct('Paste ${copied.name}', ArcaneIcon.clipboardPaste, () => scope.paste(place, _end - 1)),
        ],
        onPicked: (String picked) => picked.startsWith(stepPrefix) ? scope.add(place, _end, picked.substring(stepPrefix.length)) : scope.add(place, _end, 'action', capability: picked),
      );
}
