import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/gui/gui_json.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../npc/value_chips.dart';

/// The behaviors that an NPC runs, or that a trait group gives.
List<String> behaviorsOf(DocumentKind kind, Object? json) => jsonStrings(kind == DocumentKind.group ? asMap(asMap(json)['values'])['behaviors'] : asMap(json)['behaviors']);

/// The NPC or trait group [json] with [behavior] in its list or out of it. A
/// list without an entry leaves the file.
JsonMap withBehavior(DocumentKind kind, JsonMap json, String behavior, {required bool runs}) {
  JsonMap put(JsonMap holder) {
    final List<String> now = jsonStrings(holder['behaviors']);
    final List<String> next = <String>[for (final String id in now) if (id != behavior || runs) id, if (runs && !now.contains(behavior)) behavior];
    return <String, Object?>{for (final MapEntry<String, Object?> each in holder.entries) if (each.key != 'behaviors') each.key: each.value, if (next.isNotEmpty) 'behaviors': next};
  }

  return kind == DocumentKind.group ? <String, Object?>{...json, 'values': put(asMap(json['values']))} : put(json);
}

/// The NPCs and trait groups of [documents] that run [behavior].
List<AnimusDocument> runnersOf(Iterable<AnimusDocument> documents, String behavior) => <AnimusDocument>[
      for (final DocumentKind kind in const <DocumentKind>[DocumentKind.npc, DocumentKind.group])
        for (final AnimusDocument each in documents)
          if (each.kind == kind && behaviorsOf(kind, each.json).contains(behavior)) each,
    ];

/// Who says the conversation. Every name that comes or goes is one step of
/// Undo in the file of that NPC.
class SaidBy extends StatelessWidget {
  const SaidBy(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?, int, int)>(
        read: (Editor editor) => (editor.store.workspace?.documents, editor.store.libraryRevisionOf(DocumentKind.npc), editor.store.libraryRevisionOf(DocumentKind.group)),
        also: (file.id, file.advanced),
        builder: (BuildContext context, Editor editor, (Object?, int, int) _) {
          final List<AnimusDocument> runners = runnersOf(editor.store.workspace?.documents ?? const <AnimusDocument>[], file.id);
          return WorkProperty(
            label: 'Said by',
            tip: 'The NPCs that players can start it with.',
            control: ValueChips(
              label: 'Said by',
              chips: <ValueChip>[for (final AnimusDocument each in runners) _chip(editor, each)],
              add: _add(editor, runners),
            ),
          );
        },
      );

  ValueChip _chip(Editor editor, AnimusDocument runner) {
    final LibraryEntry? entry = editor.store.libraryEntry(runner.kind, runner.id);
    final String name = editor.actions.nameOf(runner.kind, runner.id);
    return ValueChip(
      name,
      leading: entry == null ? null : FileFace(entry),
      note: runner.kind == DocumentKind.group ? 'Trait group' : null,
      onOpen: () => editor.actions.open(runner.kind, runner.id),
      onRemove: () => _put(editor, runner.kind, runner.id, runs: false),
    );
  }

  Widget _add(Editor editor, List<AnimusDocument> runners) => PickField<(DocumentKind, String)>(
        label: file.advanced ? 'Add NPC or trait group' : 'Add NPC',
        adds: true,
        nothing: 'No other NPC here',
        picks: () {
          final Set<(DocumentKind, String)> taken = <(DocumentKind, String)>{for (final AnimusDocument each in runners) (each.kind, each.id)};
          return <Pick<(DocumentKind, String)>>[
            for (final DocumentKind kind in <DocumentKind>[DocumentKind.npc, if (file.advanced) DocumentKind.group])
              for (final LibraryEntry entry in editor.store.library(kind))
                if (entry.draft != DraftState.deleted && !taken.contains((kind, entry.id)))
                  Pick<(DocumentKind, String)>((kind, entry.id), entry.name, leading: FileFace(entry), detail: file.advanced ? entry.id : null, group: file.advanced ? kind.label : null, words: <String>[entry.id]),
          ];
        },
        onPicked: ((DocumentKind, String) picked) => unawaited(_attach(editor, picked.$1, picked.$2)),
      );

  /// A file of the server that is not here yet is read first.
  Future<void> _attach(Editor editor, DocumentKind kind, String id) async {
    await editor.session?.ensureLoaded(<DocumentRef>[DocumentRef(kind, id)]);
    if (editor.store.document(kind, id) == null) return editor.toasts.say('Could not read ${editor.actions.nameOf(kind, id)} from the server', tone: WorkTone.problem);
    _put(editor, kind, id, runs: true);
  }

  void _put(Editor editor, DocumentKind kind, String id, {required bool runs}) => unawaited(editor.store.commit(
        documents: <DocumentChange>[DocumentChange.update(kind, id, (Object? latest) => withBehavior(kind, asMap(latest), file.id, runs: runs))],
        label: '${runs ? 'attach' : 'detach'} ${file.id} ${runs ? 'to' : 'from'} $id',
      ));
}
