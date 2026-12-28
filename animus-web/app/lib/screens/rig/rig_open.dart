import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart' show asMap, asString;
import '../../logic/rig_edit.dart';
import '../../model/animus_document.dart' show AnimusDocument;
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import 'rig_settings.dart';
import 'rig_work.dart';

/// The rig and the animation that one address shows: a rig at its rest pose,
/// or an animation with the rig that it moves.
final class RigOpen {
  RigOpen(this.file);

  final FileContext file;

  Editor get editor => file.editor;
  EditorStore get store => file.store;

  /// Empty for an animation that names none.
  late final String rigId = file.kind == DocumentKind.rig ? file.id : asString(asMap(file.document.json)['rig']) ?? '';

  late final AnimusDocument? rigDocument = file.kind == DocumentKind.rig ? file.document : store.shown(DocumentKind.rig, rigId);

  /// The rig as a file of its own, which the rows of a bone write to while an
  /// animation is open.
  late final FileContext? rig = switch (rigDocument) {
    null => null,
    _ when file.kind == DocumentKind.rig => file,
    final AnimusDocument document => FileContext(
        editor: editor,
        document: document,
        report: editor.reports.of(document),
        settings: rigSettings,
        advanced: file.advanced,
        phone: file.phone,
      ),
  };

  /// Null at the rest pose.
  FileContext? get animation => file.kind == DocumentKind.animation ? file : null;

  JsonMap get rigJson => asMap(rigDocument?.json);
  JsonMap? get animationJson => animation == null ? null : asMap(animation!.document.json);

  RigWork get work => RigWork.of(editor, rigId);

  /// The animations of the rig, by id.
  late final List<AnimusDocument> animations = animationsOf(editor, rigId);

  String get name => nameOfRig(editor, rigId);

  /// Files of the rig that the server has and this browser has not read yet.
  List<DocumentRef> get missing => <DocumentRef>[
        if (rigDocument == null && store.libraryEntry(DocumentKind.rig, rigId) != null) DocumentRef(DocumentKind.rig, rigId),
        for (final LibraryEntry each in store.library(DocumentKind.animation))
          if (!each.loaded && each.id.startsWith('$rigId/')) DocumentRef(DocumentKind.animation, each.id),
      ];
}

String nameOfRig(Editor editor, String rigId) => rigId.isEmpty ? 'The rig' : editor.actions.nameOf(DocumentKind.rig, rigId);

List<AnimusDocument> animationsOf(Editor editor, String rigId) => <AnimusDocument>[
      for (final AnimusDocument each in editor.store.workspace?.documents ?? const <AnimusDocument>[])
        if (each.kind == DocumentKind.animation && asMap(each.json)['rig'] == rigId) each,
    ]..sort((AnimusDocument a, AnimusDocument b) => a.id.compareTo(b.id));

/// The name of an animation as the header and the lists have it: "Walk".
String nameOfAnimation(Editor editor, String id) => editor.actions.nameOf(DocumentKind.animation, id);

/// A part of the page that follows a rig, its animation and what is picked.
class RigWatch extends StatelessWidget {
  const RigWatch(this.file, {required this.builder, super.key});

  final FileContext file;
  final Widget Function(BuildContext context, RigOpen open, RigPicks picks) builder;

  @override
  Widget build(BuildContext context) => Watch<Object>(
        read: (Editor editor) {
          final RigOpen open = RigOpen(file.latest);
          open.work.show(open);
          return (
            identityHashCode(open.rigDocument),
            identityHashCode(open.file.document),
            identityHashCode(open.rig?.report),
            open.animations.map((AnimusDocument each) => each.id).join('\n'),
            open.work.picks,
          );
        },
        also: file,
        builder: (BuildContext context, Editor editor, Object _) {
          final RigOpen open = RigOpen(file.latest);
          return builder(context, open, open.work.picks);
        },
      );
}
