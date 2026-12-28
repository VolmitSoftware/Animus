import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of chest guis.
const ListSpec chestGuiList = ListSpec(kind: DocumentKind.inventory, label: 'Chest GUIs', note: _note);

String _note(Editor editor, LibraryEntry entry) => switch (entry.summary.count('rows')) {
      final int count => countOf(count, 'row'),
      null => '',
    };
