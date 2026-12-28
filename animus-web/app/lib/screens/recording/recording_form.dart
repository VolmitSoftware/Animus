import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/recording/recording_edit.dart';
import '../../logic/recording/recording_facts.dart';
import '../../logic/recording/recording_model.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart';
import '../npc/value_chips.dart';
import 'recording_users.dart';
import 'recording_work.dart';

const String _tab = 'recording', _group = 'Recording';

const List<SettingEntry> recordingSettings = <SettingEntry>[
  SettingEntry(r'$.description', 'Description', tab: _tab, group: _group, words: <String>['note', 'about']),
  SettingEntry(r'$.tags', 'Tags', tab: _tab, group: _group, tip: 'Words to find the recording by.', words: <String>['label', 'find']),
  SettingEntry(r'$.playback', 'Playback', tab: _tab, group: _group, tip: 'How an NPC plays it when the NPC or the action names no playback.', docs: Docs.recordingPlayback, words: <String>['loop', 'once', 'back and forth']),
  SettingEntry(r'$.speed', 'Speed', tab: _tab, group: _group, tip: '1 as recorded, 2 twice as fast.', words: <String>['fast', 'slow']),
];

/// What an owner says about a recording. The frames are made in the game.
class RecordingForm extends StatelessWidget {
  const RecordingForm(this.file, {super.key});

  final FileContext file;

  /// The details stand together in the file, where the server writes them.
  void _write(RecordingDetails Function(RecordingDetails now) edit, String label) {
    final JsonMap json = asMap(file.latest.at(r'$'));
    file.latest.edit(r'$', edit(RecordingDetails.read(json)).writeTo(json), step: changeStep(label), coalesce: label);
  }

  @override
  Widget build(BuildContext context) {
    final RecordingDetails details = RecordingDetails.read(asMap(file.at(r'$')));
    return StyledBox(children: <Widget>[
      WorkProperties(children: <Widget>[
        _Description(file, details.description, (String next) => _write((RecordingDetails now) => now.copyWith(description: next), 'Description')),
        _Tags(file, details.tags, (List<String> next, String step) {
          final JsonMap json = asMap(file.latest.at(r'$'));
          file.latest.edit(r'$', RecordingDetails.read(json).copyWith(tags: next).writeTo(json), step: step);
        }),
        SettingRow(
          file,
          r'$.playback',
          control: (String id) => ChoiceField<String>(
            id: id,
            label: 'Playback',
            value: details.playback ?? 'loop',
            options: <Pick<String>>[for (final MapEntry<String, String> each in playbackLabels.entries) Pick<String>(each.key, each.value)],
            onChanged: (String next) => _write((RecordingDetails now) => now.copyWith(playback: () => next == 'loop' ? null : next), 'Playback'),
          ),
        ),
        NumberRow(file, r'$.speed', min: recordingMinimumSpeed, max: recordingMaximumSpeed, step: .25, unit: 'x', standard: 1),
        _Users(file),
      ]),
      _facts(),
    ]);
  }

  static const Map<String, String> _places = <String, String>{
    'Length': r'$.durationTicks',
    'Events': r'$.events',
    'World': r'$.world',
    'Frames': r'$.frames',
    'Frame gap': r'$.sampleTicks',
    'Starts at': r'$.origin',
    'Recorded by': r'$.recordedBy',
    'Version': r'$.revision',
  };

  Widget _facts() {
    final Recording recording = RecordingWork.of(file).recording!;
    return SettingGroup(
      file,
      label: 'Facts',
      paths: _places.values.toList(),
      counts: false,
      summary: () => <String>[lengthText(recording.durationTicks), ?recording.world].join(', '),
      rows: () => <Widget>[
        for (final RecordingFact fact in recordingFacts(recording, RecordingSummary.of(recording, file.document.source)))
          if (!fact.advanced || file.advanced)
            if (_places[fact.label] case final String path)
              SettingRow(file, path, label: fact.label, tip: fact.tip, named: false, control: (String _) => _Fact(fact.value))
            else
              WorkProperty(label: fact.label, tip: fact.tip, control: _Fact(fact.value)),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.text);

  final String text;

  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.anywhere, tabularFigures: true);

  @override
  Widget build(BuildContext context) => StyledBox.text(text, styles: const <BoxStyle>[_words]);
}

/// A text that ends at a number of letters. What is too long stays in the
/// field, and out of the file, until it fits.
class _Description extends StatefulWidget {
  const _Description(this.file, this.value, this.onChanged);

  final FileContext file;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  /// The text while the field is used, and afterwards while it is too long.
  String? _typed;

  static bool _fits(String text) => text.length <= recordingDescriptionLimit;

  @override
  void didUpdateWidget(_Description oldWidget) {
    if (oldWidget.file.key != widget.file.key) _typed = null;
  }

  @override
  Widget build(BuildContext context) {
    final String text = _typed ?? widget.value;
    return SettingRow(
      widget.file,
      r'$.description',
      note: '${text.length} of $recordingDescriptionLimit',
      fault: _fits(text) ? null : 'Use at most $recordingDescriptionLimit characters',
      control: (String id) => WorkText(
        id: id,
        value: text,
        maxLines: 3,
        placeholder: 'Not set',
        onFocus: (bool inside) {
          if (!inside && _typed != null && _fits(_typed!)) setState(() => _typed = null);
        },
        onChanged: (String next) {
          setState(() => _typed = next);
          if (_fits(next)) widget.onChanged(next);
        },
      ),
    );
  }
}

class _Tags extends StatelessWidget {
  const _Tags(this.file, this.tags, this.onChanged);

  final FileContext file;
  final List<String> tags;
  final void Function(List<String> next, String step) onChanged;

  List<String> get _latest => RecordingDetails.read(asMap(file.latest.at(r'$'))).tags;

  void _add(String text) {
    final List<String> next = <String>{..._latest, ...parseRecordingTags(text)}.toList();
    if (recordingTagsProblem(next) case final String refused) {
      file.editor.toasts.say(refused);
      return;
    }
    onChanged(next, 'add tag $text');
  }

  @override
  Widget build(BuildContext context) => SettingRow(
        file,
        r'$.tags',
        named: false,
        control: (String id) => ValueChips(
          label: 'Tags',
          chips: <ValueChip>[for (final String tag in tags) ValueChip(tag, wrong: !recordingTagPattern.hasMatch(tag), onRemove: () => onChanged(<String>[..._latest]..remove(tag), 'remove tag $tag'))],
          add: PickField<String>(
            id: id,
            label: 'Add tag',
            placeholder: 'Add tag',
            adds: true,
            disabled: tags.length >= recordingTagLimit,
            nothing: 'Use a-z, 0-9, _ and -, up to 32 characters',
            picks: () => <Pick<String>>[
              for (final String tag in recordingTags(file.store.workspace?.documents ?? const <AnimusDocument>[]))
                if (!tags.contains(tag)) Pick<String>(tag, tag),
            ],
            free: true,
            typed: (String text) {
              final List<String> typed = parseRecordingTags(text);
              return typed.isEmpty || recordingTagsProblem(typed) != null ? null : typed.join(', ');
            },
            onPicked: _add,
          ),
        ),
      );
}

/// Who plays it, each a way there.
class _Users extends StatelessWidget {
  const _Users(this.file);

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<String>(
        read: (Editor editor) => recordingUsers(editor.store.workspace?.documents ?? const <AnimusDocument>[], file.id).map(((DocumentKind, String) each) => '${each.$1.wireName}:${each.$2}').join('\n'),
        also: file.key,
        builder: (BuildContext context, Editor editor, String now) => WorkProperty(
          label: 'Used by',
          control: ValueChips(
            label: 'Used by',
            nothing: 'Nobody',
            chips: <ValueChip>[
              for (final (DocumentKind kind, String id) in recordingUsers(editor.store.workspace?.documents ?? const <AnimusDocument>[], file.id))
                ValueChip(editor.actions.nameOf(kind, id), note: kind.label, onOpen: () => editor.actions.open(kind, id, tab: kind == DocumentKind.npc ? 'movement' : null)),
            ],
          ),
        ),
      );
}
