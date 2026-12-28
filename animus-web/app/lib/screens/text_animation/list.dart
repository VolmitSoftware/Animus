import '../../frame/editor_scope.dart';
import '../../frame/library/list_spec.dart';
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../state/library.dart';

/// The list of text animations.
const ListSpec textAnimationList = ListSpec(kind: DocumentKind.textAnimation, label: 'Text animations', note: _note);

String _note(Editor editor, LibraryEntry entry) => switch (entry.summary.count('frames')) {
      final int count => countOf(count, 'frame'),
      null => '',
    };
