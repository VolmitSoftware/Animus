import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';

/// The list of rigs.
const ListSpec rigList = ListSpec(kind: DocumentKind.rig, label: 'Rigs', note: _note);

/// The list of animations. The id of each starts with that of its rig.
const ListSpec animationList = ListSpec(kind: DocumentKind.animation, label: 'Animations', note: _length);

String _note(Editor editor, LibraryEntry entry) => countOf(
      editor.store.library(DocumentKind.animation).where((LibraryEntry each) => each.id.startsWith('${entry.id}/')).length,
      'animation',
    );

String _length(Editor editor, LibraryEntry entry) => switch (entry.summary.seconds) {
      final double seconds => '${seconds.toStringAsFixed(1)} s',
      null => '',
    };
