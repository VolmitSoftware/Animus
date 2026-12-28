import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of holograms.
const ListSpec hologramList = ListSpec(kind: DocumentKind.hologram, label: 'Holograms', note: _note, tip: _tip);

String _note(Editor editor, LibraryEntry entry) => switch (entry.summary.count('lines')) {
      final int count => countOf(count, 'line'),
      null => '',
    };

/// "16 lines, world": how tall it is and where it hangs.
String _tip(Editor editor, LibraryEntry entry) => <String>[_note(editor, entry), entry.summary.world ?? ''].where((String each) => each.isNotEmpty).join(', ');
