import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../model/document_kind.dart';

/// The picture that stands for a kind of file.
IconData kindIcon(DocumentKind kind, {bool conversation = false}) => switch (kind) {
      DocumentKind.npc => ArcaneIcon.user,
      DocumentKind.group => ArcaneIcon.users,
      DocumentKind.skin => ArcaneIcon.shirt,
      DocumentKind.behavior => conversation ? ArcaneIcon.messagesSquare : ArcaneIcon.workflow,
      DocumentKind.serverBehaviors => ArcaneIcon.server,
      DocumentKind.quest => ArcaneIcon.scrollText,
      DocumentKind.shop => ArcaneIcon.store,
      DocumentKind.inventory => ArcaneIcon.grid3x3,
      DocumentKind.menu => ArcaneIcon.panelTop,
      DocumentKind.hologram => ArcaneIcon.layers,
      DocumentKind.textAnimation => ArcaneIcon.textCursor,
      DocumentKind.presets => ArcaneIcon.swatchBook,
      DocumentKind.route => ArcaneIcon.route,
      DocumentKind.recording => ArcaneIcon.footprints,
      DocumentKind.rig => ArcaneIcon.bone,
      DocumentKind.animation => ArcaneIcon.clapperboard,
      DocumentKind.pack => ArcaneIcon.package,
    };

/// [kindIcon] in the muted ink that it has beside a name.
class FileIcon extends StatelessWidget {
  const FileIcon(this.kind, {this.conversation = false, this.size = IconSize.sm, super.key});

  final DocumentKind kind;
  final bool conversation;
  final IconSize size;

  /// Beside a name that is cut the picture keeps its size.
  static const BoxStyle _whole = BoxStyle(display: BoxDisplay.flex, shrink: 0);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[_whole], children: <Widget>[
        Icon.catalogue(kindIcon(kind, conversation: conversation), size: size, tint: WorkColors.of(context).muted),
      ]);
}
