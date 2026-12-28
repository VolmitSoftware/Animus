import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of packs.
const ListSpec packList = ListSpec(kind: DocumentKind.pack, label: 'Packs', note: _note);

String _note(Editor editor, LibraryEntry entry) => entry.summary.version ?? '';
