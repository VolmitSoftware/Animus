import '../../logic/page/file_names.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';
import '../../state/library.dart';
import '../../state/editor_store.dart';
import 'file_editor.dart';

/// The row of [file] in the lists.
LibraryEntry? fileEntry(FileContext file) => file.store.libraryEntry(file.kind, file.id);

/// What the header calls [file], with every key typed so far.
/// A skin without a label goes by who wears it, as in the lists.
String fileName(FileContext file) {
  final String? own = summarizeDocument(file.kind, file.id, file.document.json).name;
  if (file.kind == DocumentKind.skin && !readableName(own)) return file.editor.actions.nameOf(file.kind, file.id);
  return displayName(file.kind, file.id, own);
}

/// The part of the id that a file without a name field is renamed by.
String ownPart(FileContext file) {
  final String folder = folderOfId(file.id);
  return folder.isEmpty ? file.id : file.id.substring(folder.length + 1);
}
