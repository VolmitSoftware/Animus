import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../logic/suggest/completion_sources.dart';
import '../../logic/suggest/person_names.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../face.dart';
import 'pick_field.dart';

final RegExp _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

/// A player or an NPC by the name that people know. It writes the UUID.
/// Simple never shows one; Advanced takes one that is typed as well, for
/// somebody the lists do not hold.
class PersonPicker extends StatelessWidget {
  const PersonPicker({required this.kind, required this.value, required this.onChanged, required this.label, this.id, this.knownName, this.exclude = const <String>{}, this.required = false, this.disabled = false, this.adds = false, super.key});

  final PersonKind kind;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;

  /// The name that the file keeps for [value], shown when no list names it.
  final String? knownName;

  /// Not offered, such as the NPC itself.
  final Set<String> exclude;
  final bool required, disabled;

  /// A button that adds somebody to something, and keeps no value.
  final bool adds;

  @override
  Widget build(BuildContext context) {
    final String? current = value == null || value!.trim().isEmpty ? null : value!.trim();
    return Watch<(CompletionSources, bool)>(
      read: (Editor editor) => (editor.names.sources, editor.advanced),
      also: (current, knownName, exclude, disabled, label),
      builder: (BuildContext context, Editor editor, (CompletionSources, bool) now) {
        final Map<String, String> names = personNames(now.$1, kind);
        return PickField<String>(
          id: id,
          label: label,
          value: current,
          shown: current == null ? null : names[current] ?? (knownName?.trim().isNotEmpty ?? false ? knownName!.trim() : unknownPersonLabel(kind, current, advanced: now.$2)),
          placeholder: 'None',
          disabled: disabled,
          adds: adds,
          nothing: names.isNotEmpty ? 'Nobody is called that' : (kind == PersonKind.player ? 'Players show here once a paired server has seen them' : 'NPCs with a UUID show here'),
          picks: () => _picks(editor, names, current, advanced: now.$2),
          typed: now.$2 ? (String text) => _uuid.hasMatch(text.toLowerCase()) ? text.toLowerCase() : null : null,
          onPicked: onChanged,
          onCleared: required || adds ? null : () => onChanged(null),
        );
      },
    );
  }

  List<Pick<String>> _picks(Editor editor, Map<String, String> names, String? current, {required bool advanced}) {
    final Map<String, LibraryEntry> npcs = <String, LibraryEntry>{
      if (kind == PersonKind.npc)
        for (final LibraryEntry entry in editor.store.library(DocumentKind.npc))
          if (entry.summary.uuid case final String uuid) uuid: entry,
    };
    final List<String> uuids = <String>[for (final String uuid in names.keys) if (uuid == current || !exclude.contains(uuid)) uuid]
      ..sort((String a, String b) => names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase()));
    return <Pick<String>>[
      for (final String uuid in uuids) Pick<String>(uuid, names[uuid]!, words: <String>[uuid], leading: npcs[uuid] == null ? null : Face.npc(npcs[uuid]!), detail: advanced ? uuid.substring(0, 8) : null),
    ];
  }
}
