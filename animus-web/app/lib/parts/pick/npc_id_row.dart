import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_ids.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';
import '../form/setting_row.dart';
import 'file_picker.dart';

/// A [SettingRow] that names an NPC by its `id`, as quests and mounts do in
/// place of its file.
class NpcIdRow extends StatelessWidget implements SettingPlace {
  const NpcIdRow(this.file, this.path, {this.label, this.tip, this.docs, this.required = false, this.without, this.placeholder = 'None', this.onChanged, super.key});

  final FileContext file;
  final String path;
  final String? label, tip;
  final DocLink? docs;
  final bool required;

  /// The file of an NPC that does not fit here.
  final String? without;
  final String placeholder;

  /// Writes the id in another way than as the value at [path].
  final ValueChanged<String?>? onChanged;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final NpcIds ids = NpcIds.of(file.store);
    final String? id = switch (asString(file.at(path))) {
      final String text when text.isNotEmpty => text,
      _ => null,
    };
    final String? npc = id == null ? null : ids.fileOf(id);
    final String name = label ?? file.entry(path)?.label ?? 'NPC';
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      warning: id == null || npc != null ? null : 'Not an NPC in this workspace; the server may have it',
      control: (String control) => FilePicker(
        id: control,
        kind: DocumentKind.npc,
        label: name,
        value: npc ?? id,
        required: required,
        placeholder: placeholder,
        where: without == null ? null : (LibraryEntry entry) => entry.id != without,
        whereKey: without,
        onChanged: (String? picked) {
          final String? next = picked == null ? null : NpcIds.of(file.store).idOf(picked);
          onChanged == null ? file.latest.edit(path, next, step: changeStep(name)) : onChanged!(next);
        },
      ),
    );
  }
}
