import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../logic/quest/quest_model.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/numbered_words.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import 'objective_rows.dart';
import 'quest_names.dart';

/// What a stage goes by: its journal text, or else its first objective.
String stageName(FileContext file, JsonMap stage) {
  final String text = (asString(stage['description']) ?? '').trim();
  if (text.isNotEmpty) return text;
  final JsonList objectives = asList(stage['objectives']);
  final String line = objectives.isEmpty ? '' : objectiveLine(asMap(objectives.first), npcName: (String id) => npcNameIn(file, id)).trim();
  return line.isEmpty ? 'Stage' : line;
}

/// The stages of the quest, one after the other.
class StagesTab extends StatelessWidget {
  const StagesTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(int,)>(
        // The names of the NPCs.
        read: (Editor editor) => (editor.store.libraryRevisionOf(DocumentKind.npc),),
        also: file,
        builder: (BuildContext context, Editor editor, (int,) now) {
          final String? first = file.state.lists.of(r'$.stages', asList(file.at(r'$.stages'))).firstOrNull;
          if (first != null) file.state.open.putIfAbsent(first, () => true);
          return OrderedRows(
            file,
            r'$.stages',
            label: 'Stages',
            noun: 'stage',
            min: 1,
            max: maxStages,
            also: now,
            blank: () => <String, Object?>{
              'objectives': <Object?>[newObjective('talk', npc: firstNpc(file))],
            },
            removed: (Object? value) => 'Removed ${stageName(file, asMap(value))}',
            item: (int index, Object? value) => _item(index, asMap(value), now),
          );
        },
      );

  OrderedItem _item(int index, JsonMap stage, Object also) {
    final String name = stageName(file, stage), path = '\$.stages[$index]';
    return OrderedItem(
      'Stage ${index + 1}, $name',
      content: NumberedWords(index + 1, name),
      marks: <Widget>[RowFact(countOf(asList(stage['objectives']).length, 'objective'))],
      body: () => WorkProperties(depth: 1, children: <Widget>[
        TextRow(file, '$path.description', placeholder: 'Not set'),
        if (file.advanced)
          ChoiceRow<String>(file, '$path.order', standard: 'any', options: const <Pick<String>>[Pick<String>('any', 'All at once'), Pick<String>('ordered', 'One after another')]),
        ObjectiveRows(file, '$path.objectives', also: also),
      ]),
    );
  }
}
