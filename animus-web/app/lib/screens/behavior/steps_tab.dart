import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart' show uniqueName;
import '../../logic/inspect/behavior_kept.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/inspect/typed_values.dart' show unknownEntries;
import '../../logic/npc/dialogue_prompts.dart';
import '../../logic/plural.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../server_behaviors/server_list.dart';
import 'routine_group.dart';
import 'sentences.dart';
import 'step_scope.dart';
import 'trigger_rows.dart';
import 'variable_rows.dart';

/// The steps of a behavior with what starts them. Simple reads them as
/// sentences.
class StepsTab extends StatefulWidget {
  const StepsTab(this.file, {super.key});

  final FileContext file;

  @override
  State<StepsTab> createState() => _StepsTabState();
}

class _StepsTabState extends State<StepsTab> {
  /// Every list of steps in the file takes the rows of the others.
  final WorkDragGroup _group = WorkDragGroup();

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) {
    final FileContext file = widget.file;
    if (!file.advanced) return BehaviorSentences(file);
    final StepScope scope = StepScope(file, _group);
    final List<DialoguePrompt> prompts = TriggerRows.promptsOf(scope.document);
    final int triggers = asList(scope.document['triggers']).length;
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      SettingGroup(
        file,
        label: 'Triggers',
        startsOpen: true,
        paths: const <String>[r'$.triggers'],
        also: (scope.inputs, TriggerRows.promptKey(prompts)),
        summary: () => triggers == 0 ? 'None' : countOf(triggers, 'trigger'),
        rows: () => <Widget>[TriggerRows(scope)],
      ),
      for (final (int index, String name) in scope.routines.indexed) RoutineGroup(scope, name, index, key: ValueKey<String>('routine $index')),
      GroupActs(<Widget>[
        Button(label: 'Add routine', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _addRoutine(scope)),
      ]),
      SettingGroup(
        file,
        label: 'Variables',
        paths: const <String>[r'$.variables'],
        also: scope.inputs,
        summary: () => scope.variables.isEmpty ? 'None' : scope.variables.keys.join(', '),
        rows: () => <Widget>[VariableRows(scope)],
      ),
      _settings(scope),
    ]);
  }

  static void _addRoutine(StepScope scope) {
    final StepScope now = scope.latest;
    final String name = uniqueName('routine', now.routines);
    now.change('add routine $name', (JsonMap latest) => <String, Object?>{
          ...latest,
          'routines': <String, Object?>{...asMap(latest['routines']), name: <String, Object?>{'type': 'sequence', 'steps': <Object?>[]}},
        });
    RoutineGroup.rename(now.file, now.routines.length);
  }

  Widget _settings(StepScope scope) {
    final FileContext file = scope.file;
    final Set<String> other = unknownEntries(scope.document, behaviorDocumentKeys).keys.toSet();
    final bool lost = scope.entry == null || !scope.routines.contains(scope.entry);
    return SettingGroup(
      file,
      label: 'Settings',
      paths: <String>[r'$.server', r'$.entry', for (final String key in other) childPath(r'$', key)],
      also: scope.inputs,
      summary: () => 'Runs on the server: ${scope.server ? 'on' : 'off'}',
      rows: () => <Widget>[
        SettingRow(
          file,
          r'$.server',
          label: 'Run on the server',
          docs: Docs.serverBehaviors,
          tip: 'Runs on server events with no NPC, while the list of server behaviors names it. Off, the NPCs that list it run it.',
          control: (String id) => OnOff(id: id, value: scope.server, label: 'Run on the server', onChanged: (bool on) => setOnServer(file.editor, file.id, on)),
        ),
        if (lost)
          SettingRow(
            file,
            r'$.entry',
            label: 'Starts in',
            tip: 'The routine that runs when a trigger names none.',
            control: (String id) => PickField<String>(
              id: id,
              label: 'Starts in',
              value: scope.entry,
              shown: scope.entry == null || scope.entry!.isEmpty ? null : behaviorTitle(scope.entry!),
              placeholder: 'Pick a routine',
              picks: () => <Pick<String>>[for (final String name in scope.routines) Pick<String>(name, behaviorTitle(name))],
              onPicked: (String next) => file.edit(r'$.entry', next, step: 'start in ${behaviorTitle(next)}'),
            ),
          ),
        if (other.isNotEmpty)
          SettingPart(
            places: <String>[for (final String key in other) childPath(r'$', key)],
            child: WorkProperty(label: 'Other fields', wide: true, control: KeyValueRows(file, r'$', label: 'Other fields', keys: other, profileOf: otherProfile)),
          ),
      ],
    );
  }
}
