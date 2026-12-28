import 'package:arcane_ui/workbench.dart';

/// Asks before what Undo cannot take back: work on the server, or deleting a
/// workspace. Everything else is done at once and answered with
/// `Toasts.undoable`.
final class Questions extends WorkQuestions {
  /// True when the person wants it. [main] names the act.
  Future<bool> sure(String title, {String? text, required String main, bool destructive = false}) async =>
      await ask(WorkQuestion(title, text: text, main: main, destructive: destructive)) == WorkAnswer.main;
}
