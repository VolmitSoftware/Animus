import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_kept.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/inspect/completion_catalog.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/inspect/typed_values.dart';
import '../../logic/npc/dialogue_prompts.dart';
import '../../logic/npc/reference_options.dart' show PickerOptions;
import '../../logic/suggest/field_profile.dart';
import '../../logic/suggest/field_profiles.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/time_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import 'step_scope.dart';

/// What an unknown field of a behavior completes: a known name, else the
/// places of the behavior language.
FieldProfile otherProfile(String key) {
  final FieldProfile known = triggerFieldProfile(key, type: 'string');
  return known.isNone ? FieldProfile.behaviorTemplate : known;
}

/// What starts the routines of a behavior.
class TriggerRows extends StatelessWidget implements SettingPlace {
  const TriggerRows(this.scope, {super.key});

  final StepScope scope;

  static const String _path = r'$.triggers';

  FileContext get _file => scope.file;

  @override
  Iterable<String> get places => const <String>[_path];

  static bool _answers(Object? trigger) => asMap(trigger)['event'] == 'dialogue_choice';

  /// The questions of a behavior whose triggers answer one. Reading them all
  /// is work that others have no use for.
  static List<DialoguePrompt> promptsOf(JsonMap document) => asList(document['triggers']).any(_answers) ? dialoguePrompts(document) : const <DialoguePrompt>[];

  /// What the rows read of the questions, as something to compare.
  static String promptKey(List<DialoguePrompt> prompts) => <String>[
        for (final DialoguePrompt each in prompts) '${each.id} ${each.prompt} ${each.options.map((DialoguePromptOption option) => '${option.id} ${option.text}').join(', ')}',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    final List<DialoguePrompt> prompts = promptsOf(scope.document);
    return OrderedRows(
      _file,
      _path,
      label: 'Triggers',
      noun: 'trigger',
      duplicates: false,
      nothing: 'Nothing starts it yet',
      also: (scope.inputs, promptKey(prompts)),
      adds: (void Function(Object? value) add, {String? disabledBecause}) => PickField<String>(
        label: 'Add trigger',
        adds: true,
        picks: _events,
        onPicked: (String event) {
          final StepScope now = scope.latest;
          final List<Object?> triggers = asList(now.document['triggers']);
          add(defaultTrigger(event, now.catalog, <String>[for (final Object? each in triggers) asString(asMap(each)['id']) ?? ''], server: now.server));
        },
      ),
      removed: (Object? value) => 'Removed ${triggerWords(asMap(value))}',
      item: (int index, Object? value) => _item(index, asMap(value), prompts),
    );
  }

  List<Pick<String>> _events() => <Pick<String>>[
        for (final String event in scope.catalog.eventsFor(server: scope.server)) Pick<String>(event, eventWords(event), words: <String>[event, scope.catalog.triggers[event]?.description ?? '']),
      ];

  bool _misplaced(TriggerSpec? spec) => spec != null && !spec.allowedIn(server: scope.server);

  OrderedItem _item(int index, JsonMap trigger, List<DialoguePrompt> prompts) {
    final TriggerSpec? spec = scope.catalog.triggers[trigger['event']];
    final String? routine = asString(trigger['routine']) ?? scope.entry;
    final String words = triggerWords(trigger);
    final PickerOptions? answers = _answers(trigger) ? choiceOptions(prompts, asString(trigger['dialogue'])) : null;
    final String? answer = answers?.labels[trigger['choice']];
    return OrderedItem(
      answer == null ? words : '$words: $answer',
      marks: <Widget>[
        if (routine != null && routine.isNotEmpty) RowFact('runs ${behaviorTitle(routine)}'),
        if (_misplaced(spec)) WorkMark(scope.server ? 'Needs an NPC' : 'Runs on the server only', tone: WorkTone.problem, icon: ArcaneIcon.triangleAlert),
      ],
      body: () => WorkProperties(depth: 1, children: _settings(index, trigger, spec, prompts)),
    );
  }

  List<Widget> _settings(int index, JsonMap trigger, TriggerSpec? spec, List<DialoguePrompt> prompts) {
    final String path = indexPath(_path, index);
    final String? event = asString(trigger['event']);
    final Set<String> known = triggerKnownKeys(spec);
    final Set<String> other = unknownEntries(trigger, known).keys.toSet();
    final List<FieldSpec> fields = <FieldSpec>[for (final FieldSpec each in spec?.fields ?? const <FieldSpec>[]) if (each.key != 'event') each];
    // What starts it stands first, and its id, which nobody reads, last.
    int rank(FieldSpec field) => fieldType(field) == 'routine' ? 0 : (field.key == 'id' ? 2 : 1);
    return <Widget>[
      _event(path, trigger, event, spec),
      for (int at = 0; at < 3; at++)
        for (final FieldSpec field in fields)
          if (rank(field) == at) _field(path, index, trigger, event, field, prompts),
      if (other.isNotEmpty)
        SettingPart(
          places: <String>[for (final String key in other) childPath(path, key)],
          child: WorkProperty(label: 'Other fields', wide: true, control: KeyValueRows(_file, path, label: 'Other fields', keys: other, profileOf: otherProfile)),
        ),
    ];
  }

  Widget _event(String path, JsonMap trigger, String? event, TriggerSpec? spec) => SettingRow(
        _file,
        '$path.event',
        beside: <String>[path],
        own: true,
        label: 'Event',
        docs: Docs.behaviorTriggers,
        tip: spec == null ? null : '${spec.description}${spec.carriesPlayer ? '' : ' No player is carried.'} Written as $event.',
        fault: !_misplaced(spec) ? null : (scope.server ? '${eventWords(event!)} needs an NPC. Pick a server event' : '${eventWords(event!)} is a server event. Turn on Run on the server or pick another event'),
        note: spec == null && event != null ? 'Unknown, kept as written' : null,
        control: (String id) => PickField<String>(
          id: id,
          label: 'Event',
          value: event,
          shown: event == null || event.isEmpty ? null : eventWords(event),
          placeholder: 'Pick an event',
          picks: _events,
          onPicked: (String next) {
            final JsonMap old = asMap(_file.latest.at(path));
            if (old['event'] == next) return;
            final JsonMap changed = changeTriggerEvent(old, next, scope.catalog);
            _file.edit(path, changed, step: 'change trigger to ${eventWords(next)}');
            final List<String> gone = <String>[for (final MapEntry<String, Object?> each in old.entries) if (!changed.containsKey(each.key) && each.value != null && each.value != '') triggerFieldLabel(each.key) ?? humanizeKey(each.key)];
            if (gone.isNotEmpty) _file.editor.toasts.undoable('Starts ${triggerClause(changed)}. ${gone.join(' and ')} ${gone.length == 1 ? 'is' : 'are'} gone');
          },
        ),
      );

  Widget _field(String path, int index, JsonMap trigger, String? event, FieldSpec field, List<DialoguePrompt> prompts) {
    final String place = childPath(path, field.key);
    final Object? value = trigger[field.key];
    if (fieldType(field) == 'routine') return _routine(place, field, asString(value));
    if (event == 'dialogue_choice' && (field.key == 'dialogue' || field.key == 'choice')) return _answer(path, trigger, field, prompts);
    if (event == 'interaction' && field.key == 'action') {
      return SettingRow(
        _file,
        place,
        label: 'Click',
        tip: field.description,
        control: (String id) => PickField<String>(
          id: id,
          label: 'Click',
          value: asString(value) ?? 'interact',
          shown: interactionActionLabels[asString(value) ?? 'interact'] ?? asString(value),
          picks: () => <Pick<String>>[for (final FieldOption option in field.options) Pick<String>(option.label, interactionActionLabels[option.label] ?? option.label)],
          onPicked: (String next) => _file.edit(place, next == 'interact' ? null : next, step: 'change click'),
        ),
      );
    }
    final String label = triggerFieldLabel(field.key) ?? fieldLabel(field);
    if (field.key.endsWith('Ticks') && (value == null || value is num)) {
      final int least = scope.server && event == 'timer' && field.key == 'intervalTicks' ? serverTimerMinimum : field.minimum?.ceil() ?? 0;
      return TimeRow(
        _file,
        place,
        label: label,
        tip: field.description,
        value: value,
        min: least,
        max: field.maximum?.toInt() ?? 72000,
        placeholder: field.required ? null : 'None',
        onChanged: (int? next) => _file.edit(place, next, step: changeStep(label), coalesce: place),
      );
    }
    final String? dialogue = event == 'dialogue_choice' && field.key == 'id' ? asString(trigger['dialogue']) : null;
    final Set<String> taken = <String>{
      for (final (int at, Object? each) in asList(scope.document['triggers']).indexed)
        if (at != index) asString(asMap(each)['id']) ?? '',
    };
    if (field.kind == FieldKind.string && dialogue != null && dialogue.isNotEmpty) {
      return SettingRow(
        _file,
        place,
        label: label,
        tip: field.description,
        control: (String id) => SchemaControl(
          _file,
          place,
          id: id,
          field: field,
          view: _file.editor.names.schemas.behavior,
          label: label,
          suggestions: <FieldOption>[FieldOption(dialogueTriggerId(dialogue, asString(trigger['choice']), taken))],
        ),
      );
    }
    return SchemaForm.row(_file, place, field: field, view: _file.editor.names.schemas.behavior, label: label, profileOf: (String _, FieldSpec each) => triggerFieldProfile(each.key, type: fieldType(each)), depth: 2);
  }

  Widget _routine(String place, FieldSpec field, String? value) => SettingRow(
        _file,
        place,
        label: 'Runs',
        tip: 'The routine it starts.',
        warning: value != null && value.isNotEmpty && !scope.routines.contains(value) ? 'No routine $value in this behavior' : null,
        control: (String id) => PickField<String>(
          id: id,
          label: 'Runs',
          value: value,
          shown: value == null || value.isEmpty ? null : behaviorTitle(value),
          placeholder: scope.entry == null ? 'The routine it starts in' : '${behaviorTitle(scope.entry!)}, where it starts',
          picks: () => <Pick<String>>[for (final String name in scope.routines) Pick<String>(name, behaviorTitle(name), words: <String>[name])],
          onPicked: (String next) => _file.edit(place, next, step: 'change routine'),
          onCleared: field.required ? null : () => _file.edit(place, null, step: 'change routine'),
        ),
      );

  /// The question and the answer that start it, from those the behavior asks.
  Widget _answer(String path, JsonMap trigger, FieldSpec field, List<DialoguePrompt> prompts) {
    final bool question = field.key == 'dialogue';
    final String label = question ? 'Question' : 'Answer', place = childPath(path, field.key);
    final String? value = asString(trigger[field.key]);
    final PickerOptions options = question ? promptOptions(prompts) : choiceOptions(prompts, asString(trigger['dialogue']));
    final bool known = value == null || value.isEmpty || options.ids.contains(value);
    return SettingRow(
      _file,
      place,
      label: label,
      tip: field.description,
      warning: known ? (question && prompts.isEmpty ? 'No question yet. Add an Ask step to a routine' : null) : (question ? 'No question $value in this behavior' : 'Not an answer of this question'),
      control: (String id) => PickField<String>(
        id: id,
        label: label,
        value: value,
        shown: value == null || value.isEmpty ? null : options.labels[value] ?? value,
        placeholder: question ? 'Pick a question' : 'Any answer',
        nothing: question ? 'No question yet' : 'No answers',
        picks: () => <Pick<String>>[for (final String each in options.ids) Pick<String>(each, options.labels[each] ?? each, words: <String>[each])],
        onPicked: (String next) => question
            ? _file.edit(path, withDialogue(asMap(_file.latest.at(path)), next, promptsOf(scope.latest.document)), step: 'change question')
            : _file.edit(place, next, step: 'change answer'),
        onCleared: question ? null : () => _file.edit(place, null, step: 'change answer'),
      ),
    );
  }
}
