import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/state/editor_store.dart';

/// Edits that write a file's whole text, as the Code view does.
extension EditSource on EditorStore {
  Future<void> editSource(DocumentKind kind, String id, String source) => commit(documents: <DocumentChange>[DocumentChange(kind, id, source)]);
}
