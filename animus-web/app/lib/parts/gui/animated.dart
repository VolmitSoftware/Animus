import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/text_animation.dart' show animationCompletionIds;
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';

/// Builds with the names that expressions of a menu or a hologram can use:
/// the usual ones and the text animations of the workspace.
class AnimatedNames extends StatelessWidget {
  const AnimatedNames(this.file, this.builder, {super.key});

  final FileContext file;
  final Widget Function(ExpressionNames names) builder;

  @override
  Widget build(BuildContext context) => Watch<String>(
        read: (Editor editor) => <String>[for (final LibraryEntry each in editor.store.library(DocumentKind.textAnimation)) each.id].join('\n'),
        also: file,
        builder: (BuildContext context, Editor editor, String ids) => builder(ExpressionNames(animations: animationCompletionIds(file.id, ids.isEmpty ? const <String>[] : ids.split('\n')))),
      );
}
