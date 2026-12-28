import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../gui/gui_json.dart';
import 'npc_paths.dart';

/// The NPCs of a workspace by their `id` field, which quests, mounts and
/// goals name in place of the file.
final class NpcIds {
  NpcIds._(this._files);

  static List<LibraryEntry>? _seen;
  static NpcIds _last = NpcIds._(const <String, String>{});

  /// Those of [store], read or not: a server lists them before they load.
  static NpcIds of(EditorStore store) {
    final List<LibraryEntry> entries = store.library(DocumentKind.npc);
    if (identical(entries, _seen)) return _last;
    _seen = entries;
    final Map<String, String> files = <String, String>{};
    for (final LibraryEntry entry in entries) {
      final AnimusDocument? read = store.document(DocumentKind.npc, entry.id);
      files.putIfAbsent(asString(asMap(read?.json)['id']) ?? npcLocalIdOf(entry.id), () => entry.id);
    }
    return _last = NpcIds._(files);
  }

  final Map<String, String> _files;

  late final Set<String> ids = _files.keys.toSet();

  /// The file of the NPC [id], or null when it is not here.
  String? fileOf(String id) => _files[id];

  /// The id that the file [file] goes by.
  String idOf(String file) => _files.entries.where((MapEntry<String, String> each) => each.value == file).firstOrNull?.key ?? npcLocalIdOf(file);
}
