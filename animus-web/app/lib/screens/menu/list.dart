import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of menus.
const ListSpec menuList = ListSpec(kind: DocumentKind.menu, label: 'Menus', note: _note);

/// Empty for a file of the server that was not read yet.
String _note(Editor editor, LibraryEntry entry) => switch (editor.store.document(entry.kind, entry.id)?.json) {
      final JsonMap json => countOf(asList(json['components']).length, 'component'),
      _ => '',
    };
