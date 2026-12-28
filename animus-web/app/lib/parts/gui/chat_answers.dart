import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart';
import '../../logic/motion/speech.dart';
import '../game_colors.dart';
import '../game_text.dart';

/// The answers to a question in the line that the game writes. A press gives
/// one.
class ChatAnswers extends StatelessWidget {
  const ChatAnswers(this.options, {required this.onAnswer, this.firstId, this.stacked = false, super.key});

  /// As in the arguments of `choices`: `id`, `text`, `color`, `style`, `hover`.
  final List<Object?> options;

  /// Hears which one, counted from 0.
  final ValueChanged<int> onAnswer;

  /// Of the first button.
  final String? firstId;

  /// One below the other, for a finger.
  final bool stacked;

  static const BoxStyle _row = BoxStyle(
    display: BoxDisplay.flex,
    wrap: true,
    columnGap: Length.px(6),
    rowGap: Length.px(6),
    padding: Insets.only(left: Length.px(18), right: Length.px(12), top: Length.px(4), bottom: Length.px(6)),
  );
  static const BoxStyle _column = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    rowGap: Length.px(8),
    padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(6)),
  );
  static const BoxStyle _press = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    minHeight: Length.px(28),
    maxWidth: Length.full,
    padding: Insets.symmetric(horizontal: Length.px(4)),
    background: GameColors.backdrop,
    corners: BoxCorners.all(Length.px(4)),
    cursor: BoxCursor.pointer,
    textAlign: TextAlign.start,
    on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44)))],
  );

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    final List<AnswerPart> parts = <AnswerPart>[
      for (final AnswerPart part in answerParts(options))
        if (part.answer != null) part,
    ];
    return StyledBox(
      semantics: const BoxSemantics(role: BoxRole.group, label: 'Answers'),
      styles: <BoxStyle>[stacked ? _column : _row],
      children: <Widget>[
        for (final (int at, AnswerPart part) in parts.indexed)
          StyledBox(
            id: at == 0 ? firstId : null,
            tag: BoxTag.button,
            onTap: () => onAnswer(at),
            semantics: BoxSemantics(label: _label(options[at])),
            title: guiPlainText(part.hover ?? ''),
            styles: <BoxStyle>[
              _press,
              BoxStyle(
                on: <BoxOn>[
                  BoxOn(BoxWhen.hovered, BoxStyle(outline: BoxLine(1, c.muted))),
                  BoxOn(BoxWhen.focused, BoxStyle(outline: BoxLine(2, c.ring), outlineGap: 1)),
                ],
              ),
            ],
            children: <Widget>[GameText(part.text, sample: false)],
          ),
      ],
    );
  }

  static String _label(Object? option) {
    final String plain = guiPlainText(asString(asMap(option)['text']) ?? '').trim();
    return plain.isEmpty ? 'Empty answer' : plain;
  }
}
