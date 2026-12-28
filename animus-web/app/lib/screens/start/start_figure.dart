import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/toasts.dart' show characterBarId;
import '../../model/document_summary.dart';
import '../../parts/face.dart';
import '../../state/workspace_repository.dart';
import '../preview/figure_view.dart';

/// A character that Start shows large, and what opens it.
final class StartCharacter {
  const StartCharacter({required this.key, required this.name, required this.place, required this.look, required this.open, this.npcId, this.workspaceId, this.files});

  /// The row it belongs to.
  final String key;
  final String name, place;
  final DocumentSummary look;

  final String? npcId;

  /// Where it is: a workspace of this browser, or files that are not stored.
  final String? workspaceId;
  final WorkspaceSnapshot? files;
  final VoidCallback open;

  @override
  bool operator ==(Object other) => other is StartCharacter && other.key == key && other.name == name && other.place == place && other.npcId == npcId && other.workspaceId == workspaceId && identical(other.files, files);

  @override
  int get hashCode => Object.hash(key, name, place, npcId, workspaceId);
}

/// The character of the row under the pointer, with its name and a button.
class StartFigure extends StatelessWidget {
  const StartFigure(this.character, {super.key});

  final StartCharacter character;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _stage = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.stretch, justify: BoxAlign.center, grow: 1, minHeight: Length.zero);
  static const BoxStyle _face = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, grow: 1);
  static const BoxStyle _under = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, justify: BoxAlign.center, wrap: true, columnGap: Length.px(12), rowGap: Length.px(4), padding: Insets.all(Length.px(WorkSize.inset)), minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(fontSize: Length.px(14), weight: 600, minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);
  static const BoxStyle _place = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);

  @override
  Widget build(BuildContext context) {
    final StartCharacter shown = character;
    final String? workspaceId = shown.workspaceId ?? shown.files?.id, npcId = shown.npcId;
    return StyledBox(semantics: const BoxSemantics(role: BoxRole.region, label: 'Character'), styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      StyledBox(styles: const <BoxStyle>[
        _stage
      ], children: <Widget>[
        WorkFade(
          show: shown.key,
          fills: true,
          child: workspaceId == null || npcId == null
              ? StyledBox(styles: const <BoxStyle>[
                  _face
                ], children: <Widget>[
                  Face(skin: shown.look.skin, body: shown.look.type, uuid: shown.look.uuid, size: 96, label: shown.name),
                ])
              : FigureView(npcId: npcId, workspaceId: workspaceId, files: shown.files, onOpen: shown.open),
        ),
      ]),
      StyledBox(id: characterBarId, styles: const <BoxStyle>[
        _under
      ], children: <Widget>[
        StyledBox.text(shown.name, tag: BoxTag.h2, styles: const <BoxStyle>[_name, BoxStyle(margin: Insets.all(Length.zero))]),
        if (shown.place.isNotEmpty) StyledBox.text(shown.place, tag: BoxTag.span, styles: <BoxStyle>[_place, BoxStyle(color: WorkColors.of(context).muted)]),
        Button.outline(id: 'start-open-character', label: 'Open', semanticLabel: 'Open ${shown.name}', size: ButtonSize.sm, onPressed: shown.open),
      ]),
    ]);
  }
}
