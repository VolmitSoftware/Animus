import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart' show jsonStrings;
import '../../../logic/npc/npc_catalog.dart' show npcTagLimit, npcTagPattern;
import '../../../logic/plural.dart';
import '../../../model/document_kind.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../npc_values.dart';
import '../value_chips.dart';

/// Every tag of the workspace with how many NPCs have it, the most used first.
List<(String, int)> workspaceTags(Editor editor) {
  final Map<String, int> counts = <String, int>{};
  for (final LibraryEntry entry in editor.store.library(DocumentKind.npc)) {
    for (final String tag in entry.summary.tags) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  return <(String, int)>[for (final MapEntry<String, int> each in counts.entries) (each.key, each.value)]..sort(((String, int) a, (String, int) b) => a.$2 == b.$2 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2));
}

/// A button that adds a tag: one that others have, or a new one.
class TagPicker extends StatelessWidget {
  const TagPicker({required this.without, required this.onPicked, this.id, this.disabled = false, super.key});

  final Set<String> without;
  final ValueChanged<String> onPicked;
  final String? id;
  final bool disabled;

  static String? _typed(String text) {
    final String tag = text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');
    return npcTagPattern.hasMatch(tag) ? tag : null;
  }

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return PickField<String>(
      id: id,
      label: 'Add tag',
      adds: true,
      disabled: disabled,
      nothing: 'Type a tag of letters, digits, - and _',
      picks: () => <Pick<String>>[
        for (final (String tag, int count) in workspaceTags(editor))
          if (!without.contains(tag)) Pick<String>(tag, tag, detail: countOf(count, 'NPC')),
      ],
      free: true,
      typed: (String text) => switch (_typed(text)) {
        final String tag when !without.contains(tag) => tag,
        _ => null,
      },
      onPicked: onPicked,
    );
  }
}

/// The tags of an NPC or a trait group, after those that groups give.
class TagsRow extends StatelessWidget implements SettingPlace {
  const TagsRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.tags'];

  void _write(List<String> tags, String step) => file.edit(r'$.tags', tags.isEmpty ? null : tags, step: step);

  @override
  Widget build(BuildContext context) {
    final List<String> own = jsonStrings(file.at(r'$.tags'));
    final List<String> given = <String>[for (final String tag in jsonStrings(values.shared(const <String>['tags']))) if (!own.contains(tag)) tag];
    return SettingRow(
      file,
      r'$.tags',
      named: false,
      note: given.isEmpty ? null : '${namesLine(given)} taken from ${values.giver(const <String>['tags'])}',
      control: (String id) => ValueChips(
        label: 'Tags',
        chips: <ValueChip>[
          for (final String tag in given) ValueChip(tag, note: 'From a trait group'),
          for (final String tag in own) ValueChip(tag, onRemove: () => _write(<String>[...jsonStrings(file.latest.at(r'$.tags'))]..remove(tag), 'remove tag $tag')),
        ],
        add: own.length >= npcTagLimit ? null : TagPicker(id: id, without: <String>{...own, ...given}, onPicked: (String tag) => _write(<String>[...jsonStrings(file.latest.at(r'$.tags')), tag], 'add tag $tag')),
      ),
    );
  }
}
