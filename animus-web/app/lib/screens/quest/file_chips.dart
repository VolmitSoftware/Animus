import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/npc_ids.dart';
import '../../model/document_kind.dart';
import '../../parts/form/json_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/file_picker.dart';
import '../../state/library.dart';
import '../npc/value_chips.dart';
import 'quest_names.dart';

/// A list of other files by their ids: NPCs, or quests.
class FileChips extends StatelessWidget implements SettingPlace {
  const FileChips(this.file, this.path, {required this.kind, required this.noun, required this.max, super.key});

  final FileContext file;
  final String path;
  final DocumentKind kind;
  final String noun;
  final int max;

  @override
  Iterable<String> get places => <String>[path];

  bool get _npcs => kind == DocumentKind.npc;

  List<Object?> get _latest => asList(file.latest.at(path));

  /// The file with the id [id], which for an NPC is not its place.
  String? _fileOf(String id) => _npcs ? NpcIds.of(file.store).fileOf(id) : (file.store.document(kind, id) == null ? null : id);

  String _name(String id) => _npcs ? npcNameIn(file, id) : (_fileOf(id) == null ? id : file.editor.actions.nameOf(kind, id));

  void _add(String? picked) {
    final String? id = picked == null || !_npcs ? picked : NpcIds.of(file.store).idOf(picked);
    if (id == null || _latest.contains(id)) return;
    file.latest.edit(path, <Object?>[..._latest, id], step: 'add $noun ${_name(id)}');
  }

  void _remove(String id) {
    final List<Object?> next = <Object?>[..._latest]..remove(id);
    file.latest.edit(path, next.isEmpty ? null : next, step: 'remove $noun ${_name(id)}');
  }

  @override
  Widget build(BuildContext context) {
    final Object? raw = file.at(path);
    if (raw != null && (raw is! List<Object?> || raw.any((Object? each) => each is! String))) {
      return SettingRow(file, path, wide: true, control: (String id) => JsonField(id: id, label: file.entry(path)!.label, value: raw, onChanged: (Object? next) => file.edit(path, next, step: 'change ${noun}s')));
    }
    final List<String> ids = <String>[for (final Object? each in asList(raw)) each! as String];
    final Set<String> taken = <String>{for (final String id in ids) ?_fileOf(id), if (!_npcs) file.id};
    return SettingRow(
      file,
      path,
      named: false,
      control: (String id) => ValueChips(
        label: file.entry(path)!.label,
        chips: <ValueChip>[
          for (final String each in ids)
            ValueChip(
              _name(each),
              note: each,
              wrong: _fileOf(each) == null,
              onOpen: switch (_fileOf(each)) { final String at => () => file.editor.actions.open(kind, at), null => null },
              onRemove: () => _remove(each),
            ),
        ],
        add: ids.length >= max
            ? null
            : FilePicker(
                id: id,
                kind: kind,
                value: null,
                label: 'Add $noun',
                placeholder: 'Add $noun',
                adds: true,
                where: (LibraryEntry entry) => !taken.contains(entry.id),
                whereKey: taken.join('\n'),
                onChanged: _add,
              ),
      ),
    );
  }
}
