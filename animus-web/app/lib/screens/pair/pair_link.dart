import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/page/pair_text.dart';
import '../../parts/mono.dart';
import '../../services/server/pairing.dart';

/// A command for the game or the console, with a button that copies it.
class CommandLine extends StatelessWidget {
  const CommandLine(this.command, {super.key});

  final String command;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4), minHeight: Length.px(30), padding: Insets.only(left: Length.px(8), top: Length.px(4), right: Length.px(2), bottom: Length.px(4)), corners: BoxCorners.all(Length.px(4)), minWidth: Length.zero);
  static const BoxStyle _words = BoxStyle(grow: 1, minWidth: Length.zero, wordBreaking: WordBreaking.anywhere);
  static const BoxStyle _copy = BoxStyle(shrink: 0, whiteSpace: WhiteSpace.nowrap);

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(styles: <BoxStyle>[
      _line,
      BoxStyle(background: c.inset)
    ], children: <Widget>[
      StyledBox.text(command, tag: BoxTag.code, styles: <BoxStyle>[monoOf(c), _words]),
      StyledBox(styles: const <BoxStyle>[_copy], children: <Widget>[CopyButton(command, said: 'Copied $command', name: 'Copy $command')]),
    ]);
  }
}

/// Copies [text] and answers with [said].
class CopyButton extends StatelessWidget {
  const CopyButton(this.text, {required this.said, required this.name, super.key});

  final String text, said;

  /// What a screen reader calls it.
  final String name;

  @override
  Widget build(BuildContext context) => Button.ghost(label: 'Copy', semanticLabel: name, size: ButtonSize.sm, onPressed: () => unawaited(EditorScope.of(context).actions.copyText(text, said)));
}

/// The field that a pairing link is pasted into, under the [command] that
/// makes one. [onCode] gets the code out of the link as soon as it is there.
class PairLinkForm extends StatefulWidget {
  const PairLinkForm({required this.command, required this.onCode, super.key});

  final String command;
  final ValueChanged<String> onCode;

  static const String fieldId = 'pair-link';

  @override
  State<PairLinkForm> createState() => _PairLinkFormState();
}

class _PairLinkFormState extends State<PairLinkForm> {
  String _text = '';
  String? _fault;

  void _type(String next) {
    final String code = extractPairingCode(next);
    bool found = false;
    if (code.isNotEmpty) {
      try {
        decodePairingCode(code, EditorScope.of(context).hub.schemas);
        found = true;
      } on PairingCodeError {
        // The field says so.
      }
    }
    setState(() {
      _text = next;
      _fault = code.isEmpty || found ? null : notALink.title;
    });
    if (found) widget.onCode(code);
  }

  @override
  Widget build(BuildContext context) => WorkProperties(children: <Widget>[
        WorkProperty(label: 'Run on the server', control: CommandLine(widget.command)),
        WorkProperty(
          label: 'Pairing link',
          controlId: PairLinkForm.fieldId,
          problem: _fault,
          control: WorkText(id: PairLinkForm.fieldId, value: _text, placeholder: '.../#/pair/ANM1...', code: true, onChanged: _type),
        ),
      ]);
}
